import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../cards.dart';
import '../l10n/l10n.dart';
import '../theme.dart';
import 'files.dart';
import 'folders.dart';
import 'session_state.dart';
import 'ssh.dart';

/// How much of a text is shown.
const _textLimit = 1000000;

/// A server's file up to the first is fetched without asking, one over the second never.
const _askOver = 5000000, _fetchLimit = 100000000;

(IconData, Color) _look(FileType type) => switch (type) {
  FileType.folder => (Icons.folder, TileColors.blue),
  FileType.link => (Icons.shortcut, TileColors.slate),
  FileType.image => (Icons.image_outlined, TileColors.teal),
  FileType.video => (Icons.movie_outlined, TileColors.pink),
  FileType.audio => (Icons.music_note, TileColors.violet),
  FileType.document => (Icons.description_outlined, TileColors.orange),
  FileType.code => (Icons.code, TileColors.blue),
  FileType.text => (Icons.notes, TileColors.slate),
  FileType.archive => (Icons.folder_zip_outlined, TileColors.orange),
  FileType.program => (Icons.terminal, TileColors.violet),
  FileType.other => (Icons.insert_drive_file_outlined, TileColors.slate),
};

String typeName(L10n l10n, FileType type) => switch (type) {
  FileType.folder => l10n.folder,
  FileType.link => l10n.fileLink,
  FileType.image => l10n.fileImage,
  FileType.video => l10n.fileVideo,
  FileType.audio => l10n.fileAudio,
  FileType.document => l10n.fileDocument,
  FileType.code => l10n.fileCode,
  FileType.text => l10n.fileText,
  FileType.archive => l10n.fileArchive,
  FileType.program => l10n.fileProgram,
  FileType.other => l10n.fileOther,
};

String fileDate(L10n l10n, DateTime time) =>
    DateFormat.yMMMd(l10n.localeName).add_Hm().format(time);

/// Folders are solid, so they stand out from the files.
class FileIcon extends StatelessWidget {
  const FileIcon(this.type, {super.key, required this.size});

  final FileType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _look(type);
    if (type != FileType.folder) return IconTile(icon, color, size: size);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Icon(
      icon,
      size: size,
      color: dark ? Color.lerp(color, Colors.white, 0.45) : color,
    );
  }
}

/// A picture on the disk, never decoded larger than [side] or when it claims to be huge.
class SmallPicture extends ImageProvider<SmallPicture> {
  const SmallPicture(this.path, this.modified, this.side);

  static const _pixelLimit = 150000000;

  final String path;

  /// Another one when the file has changed.
  final DateTime? modified;
  final int side;

  @override
  Future<SmallPicture> obtainKey(ImageConfiguration configuration) async =>
      this;

  @override
  ImageStreamCompleter loadImage(
    SmallPicture key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async => decode(
    await ui.ImmutableBuffer.fromFilePath(path),
    getTargetSize: (width, height) {
      if (width * height > _pixelLimit) throw const FormatException('pixels');
      final scale = min(1, side / max(width, height));
      return ui.TargetImageSize(
        width: max(1, (width * scale).round()),
        height: max(1, (height * scale).round()),
      );
    },
  );

  @override
  bool operator ==(Object other) =>
      other is SmallPicture &&
      other.path == path &&
      other.modified == modified &&
      other.side == side;
  @override
  int get hashCode => Object.hash(path, modified, side);
}

/// Shows [entry] and lets the user go through the other files of [view].
Future<void> previewFile(
  BuildContext context,
  FileView view,
  FileEntry entry, {
  required String copyLabel,
  required IconData copyIcon,
  required ValueChanged<List<FileEntry>>? onCopy,
}) => showDialog<void>(
  context: context,
  builder: (context) {
    final page = FilePreview(
      view: view,
      entry: entry,
      copyLabel: copyLabel,
      copyIcon: copyIcon,
      onCopy: onCopy,
    );
    final window = MediaQuery.sizeOf(context);
    if (window.width < 700) {
      return Dialog.fullscreen(child: SafeArea(child: page));
    }
    return Dialog(
      insetPadding: const EdgeInsets.all(32),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: min(1100, window.width),
        height: window.height,
        child: page,
      ),
    );
  },
);

class FilePreview extends StatefulWidget {
  const FilePreview({
    super.key,
    required this.view,
    required this.entry,
    required this.copyLabel,
    required this.copyIcon,
    required this.onCopy,
  });

  final FileView view;
  final FileEntry entry;
  final String copyLabel;
  final IconData copyIcon;
  final ValueChanged<List<FileEntry>>? onCopy;

  @override
  State<FilePreview> createState() => _FilePreviewState();
}

sealed class _Shown {}

class _Loading extends _Shown {
  _Loading([this.done]);
  final double? done;
}

class _Ask extends _Shown {}

class _Failed extends _Shown {
  _Failed(this.error);
  final Object error;
}

class _Nothing extends _Shown {
  _Nothing({this.tooBig = false});
  final bool tooBig;
}

class _Picture extends _Shown {
  _Picture(this.file);
  final File file;
}

class _Lines extends _Shown {
  _Lines(this.lines, {required this.cut});
  final List<String> lines;
  final bool cut;
}

class _FilePreviewState extends State<FilePreview> {
  /// Files only, as they were when this opened.
  late final _files = [
    for (final entry in widget.view.shown)
      if (entry.kind == FileKind.file || entry == widget.entry) entry,
  ];
  late var _at = _files.indexOf(widget.entry);
  _Shown _shown = _Loading();

  /// Counts what was opened, so that what comes late is dropped.
  int _turn = 0;
  Future<void> Function()? _stop;

  FileEntry get _entry => _files[_at];

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _turn = -1;
    _stop?.call();
    super.dispose();
  }

  void _go(int by) {
    final next = _at + by;
    if (next < 0 || next >= _files.length) return;
    _at = next;
    widget.view.point(_entry.path);
    _open();
  }

  Future<void> _open({bool asked = false}) async {
    final turn = ++_turn;
    final entry = _entry;
    _stop?.call();
    _stop = null;
    void show(_Shown shown) {
      if (mounted && turn == _turn) setState(() => _shown = shown);
    }

    show(_Loading());
    final picture = entry.type == FileType.image;
    final readable = switch (entry.type) {
      FileType.image || FileType.code || FileType.text => true,
      // Such as README and .profile. What is no text is found out below.
      FileType.other => entry.kind == FileKind.file,
      _ => false,
    };
    if (!readable) return show(_Nothing());
    try {
      var file = widget.view.side.local(entry);
      if (file != null) {
        await Folders.fetch(file.path);
      } else {
        if (entry.size > _fetchLimit) return show(_Nothing(tooBig: true));
        if (entry.size > _askOver && !asked) return show(_Ask());
        file = await _fetch(
          entry,
          asked ? _fetchLimit : _askOver,
          (done) => show(_Loading(done)),
        );
        if (turn != _turn) return;
        if (file == null) return show(_Nothing(tooBig: true));
      }
      if (picture) return show(_Picture(file));
      final bytes = BytesBuilder(copy: false);
      await file.openRead(0, _textLimit).forEach(bytes.add);
      final read = bytes.takeBytes();
      show(
        read.contains(0)
            ? _Nothing()
            : _Lines(
                _split(utf8.decode(read, allowMalformed: true)),
                cut: await file.length() > read.length,
              ),
      );
    } catch (e) {
      show(_Failed(e));
    }
  }

  /// Lines short enough to lay out: some files are one line of a megabyte.
  static List<String> _split(String text) => [
    for (final line in const LineSplitter().convert(text))
      if (line.length <= 2000)
        line
      else
        for (var i = 0; i < line.length; i += 2000)
          line.substring(i, min(i + 2000, line.length)),
  ];

  /// Null when there is more than [limit], whatever the list of the folder said.
  Future<File?> _fetch(
    FileEntry entry,
    int limit,
    ValueChanged<double?> onStep,
  ) async {
    final folder = await (await getTemporaryDirectory()).createTemp(
      'zero_link_preview',
    );
    final ended = Completer<bool>();
    ended.future.ignore();
    StreamSubscription<SshProgress>? steps;
    Future<void> stop() async {
      if (!ended.isCompleted) ended.complete(false);
      try {
        await steps?.cancel();
      } catch (_) {
        // The connection is gone, and the copy with it.
      }
      try {
        await folder.delete(recursive: true);
      } on FileSystemException {
        // Gone already, or Windows still reads it: the system empties this place.
      }
    }

    if (_turn < 0 || _entry != entry) {
      await stop();
      return null;
    }
    _stop = stop;
    steps = (widget.view.side as SshFiles)
        .download(entry.path, folder.path)
        .run(overwrite: false)
        .listen(
          (step) {
            if (max(step.done, step.total) > limit) {
              stop();
            } else {
              onStep(step.total == 0 ? null : step.done / step.total);
            }
          },
          onError: (Object e, StackTrace s) {
            if (!ended.isCompleted) ended.completeError(e, s);
          },
          onDone: () {
            if (!ended.isCompleted) ended.complete(true);
          },
          cancelOnError: true,
        );
    if (!await ended.future) return null;
    // Whatever name the server gave it, it is the one file in our folder.
    final found = await folder.list(followLinks: false).toList();
    return switch (found) {
      [final File file] => file,
      _ => throw FileSystemException('', folder.path),
    };
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _go(-1);
      case LogicalKeyboardKey.arrowRight:
        _go(1);
      // Not from a button, which it would press.
      case LogicalKeyboardKey.space
          when node.hasPrimaryFocus && event is KeyDownEvent:
        Navigator.pop(context);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
            child: Row(
              children: [
                FileIcon(_entry.type, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _entry.name,
                        style: text.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        [
                          typeName(l10n, _entry.type),
                          if (_entry.kind == FileKind.file)
                            formatSize(_entry.size),
                          if (_entry.modified case final time?)
                            fileDate(l10n, time),
                        ].join(' · '),
                        style: text.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: widget.onCopy == null
                      ? null
                      : () {
                          widget.onCopy!([_entry]);
                          Navigator.pop(context);
                        },
                  tooltip: widget.copyLabel,
                  icon: Icon(widget.copyIcon),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: l10n.close,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: Theme.of(context).colorScheme.surface,
              child: _body(context),
            ),
          ),
          if (_files.length > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: _at == 0 ? null : () => _go(-1),
                  tooltip: l10n.filePrevious,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('${_at + 1} / ${_files.length}', style: text.bodySmall),
                IconButton(
                  onPressed: _at == _files.length - 1 ? null : () => _go(1),
                  tooltip: l10n.fileNext,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    return switch (_shown) {
      _Loading(:final done) => _say(l10n.previewLoading, [
        SizedBox(width: 240, child: LinearProgressIndicator(value: done)),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
      ]),
      _Ask() => _say(l10n.previewAsk(formatSize(_entry.size)), [
        FilledButton(
          autofocus: true,
          onPressed: () => _open(asked: true),
          child: Text(l10n.previewLoad),
        ),
      ]),
      _Failed(:final error) => _say(
        explainSshFailure(l10n, fileFailure(error)),
        [TextButton(onPressed: _open, child: Text(l10n.tryAgain))],
      ),
      _Nothing(:final tooBig) => _say(
        tooBig ? l10n.previewTooBig : l10n.previewNone,
      ),
      _Picture(:final file) => InteractiveViewer(
        key: ValueKey(file.path),
        maxScale: 8,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Image(
            image: SmallPicture(file.path, _entry.modified, 2560),
            semanticLabel: _entry.name,
            frameBuilder: (context, child, frame, now) => now || frame != null
                ? child
                : const Center(child: CircularProgressIndicator()),
            errorBuilder: (_, _, _) => _say(l10n.previewBroken),
          ),
        ),
      ),
      _Lines(:final lines, :final cut) => SelectionArea(
        child: ListView.builder(
          key: ObjectKey(lines),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemCount: lines.length + (cut ? 1 : 0),
          itemBuilder: (context, i) => i < lines.length
              ? Text(
                  lines[i],
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: 'Zero Link Mono',
                    fontSize: 13,
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    l10n.previewCut(formatSize(_textLimit)),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
        ),
      ),
    };
  }

  Widget _say(String text, [List<Widget> below = const []]) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          FileIcon(_entry.type, size: 72),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          ...below,
        ],
      ),
    ),
  );
}
