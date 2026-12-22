import 'package:file_selector/file_selector.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../cards.dart';
import '../l10n/l10n.dart';
import '../theme.dart';
import '../widgets.dart';
import 'files.dart';
import 'hosts_page.dart';
import 'session_state.dart';
import 'ssh.dart';
import 'transfers.dart';

String formatSize(int bytes) {
  const units = ['B', 'kB', 'MB', 'GB', 'TB'];
  var size = bytes.toDouble();
  var unit = 0;
  // 999.95 would round up to 1000.
  while (size >= 999.95 && unit < units.length - 1) {
    size /= 1000;
    unit++;
  }
  return '${size.toStringAsFixed(unit == 0 || size >= 100 ? 0 : 1)} ${units[unit]}';
}

/// This device beside a server on wide windows, the server alone on narrow ones.
class FilesPage extends StatefulWidget {
  const FilesPage({
    super.key,
    required this.desk,
    required this.places,
    required this.onSearch,
  });

  final FilesDesk desk;

  /// What can be opened: linked devices that allow it, then saved hosts.
  final List<SshPlace> places;
  final Future<SshPlace?> Function() onSearch;

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  FilesDesk get _desk => widget.desk;

  /// The copies under the two panes, in one line only.
  bool _folded = false;

  @override
  void initState() {
    super.initState();
    if (_desk.here.folder == null) _desk.here.open();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 700;
      return ListenableBuilder(
        listenable: _desk,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: FocusTraversalGroup(child: _here(context)),
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: FocusTraversalGroup(
                            child: _there(context, wide: true),
                          ),
                        ),
                      ],
                    )
                  : _there(context, wide: false),
            ),
            if (_desk.transfers.isNotEmpty)
              wide && !_folded
                  ? ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: box.maxHeight * 0.4,
                      ),
                      child: Material(
                        color: Theme.of(context).colorScheme.surfaceContainer,
                        child: TransferList(
                          _desk,
                          onFold: () => setState(() => _folded = true),
                        ),
                      ),
                    )
                  : _bar(
                      context,
                      wide
                          ? () => setState(() => _folded = false)
                          : () => _pushList(context),
                    ),
          ],
        ),
      );
    },
  );

  Widget _here(BuildContext context) {
    final l10n = L10n.of(context);
    return FilePane(
      view: _desk.here,
      tile: const IconTile(Icons.computer, TileColors.slate, size: 32),
      title: l10n.thisDevice,
      copyLabel: l10n.upload,
      copyIcon: Icons.upload,
      onCopy: _desk.there?.folder == null
          ? null
          : (entries) =>
                _desk.upload([for (final e in entries) (e.path, e.name)]),
    );
  }

  Widget _there(BuildContext context, {required bool wide}) {
    final l10n = L10n.of(context);
    final server = _desk.server;
    if (server == null) return _choose(context);
    return ListenableBuilder(
      listenable: Listenable.merge([server, _desk.there]),
      builder: (context, _) {
        final state = server.state;
        if (state is SshAskTrust ||
            state is SshAskLogin ||
            _desk.there!.folder == null && state is! SshConnected) {
          return SessionQuestion(session: server, onClose: _desk.leave);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SessionStrip(session: server, onClose: _desk.leave),
            Expanded(
              child: FilePane(
                key: ObjectKey(server),
                view: _desk.there!,
                tile: placeTile(server.place, size: 32),
                title: server.title,
                copyLabel: l10n.download,
                copyIcon: Icons.download,
                onCopy: (entries) async {
                  final here = _desk.here;
                  if (here.folder == null) await here.open();
                  if (here.folder case final folder?) {
                    _desk.download(entries, folder);
                  }
                },
                actions: [
                  if (!wide)
                    IconButton(
                      onPressed: _desk.there!.folder == null ? null : _pick,
                      tooltip: l10n.upload,
                      icon: const Icon(Icons.upload),
                    ),
                  IconButton(
                    onPressed: _desk.leave,
                    tooltip: l10n.closeSession(server.title),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _pick() async {
    final files = await openFiles();
    if (_desk.there?.folder == null) return;
    _desk.upload([for (final file in files) (file.path, file.name)]);
  }

  Widget _choose(BuildContext context) {
    final l10n = L10n.of(context);
    return PageBody(
      children: [
        Text(l10n.filesEmpty, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.tonalIcon(
            onPressed: () async {
              final place = await widget.onSearch();
              if (place != null) _desk.connect(place);
            },
            icon: const Icon(Icons.search),
            label: Text(l10n.search),
          ),
        ),
        if (widget.places.isNotEmpty)
          CardGrid(
            title: l10n.filesWhere,
            children: [
              for (final place in widget.places)
                EntityCard(
                  tile: placeTile(place),
                  title: place.name,
                  line: placeLine(l10n, widget.desk.ssh, place),
                  onTap: () => _desk.connect(place),
                ),
            ],
          ),
      ],
    );
  }

  void _pushList(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: _desk,
            builder: (context, _) => TransferList(_desk),
          ),
        ),
      ),
    ),
  );

  /// The copies in one line that opens the list.
  Widget _bar(BuildContext context, VoidCallback onOpen) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: InkWell(
        onTap: onOpen,
        child: ListenableBuilder(
          listenable: Listenable.merge(_desk.transfers),
          builder: (context, _) {
            final left = _desk.transfers.where((t) => t.unfinished).toList();
            final total = left.fold(0, (sum, t) => sum + t.total);
            final done = left.fold(0, (sum, t) => sum + t.done);
            final asks = left.any(
              (t) => t.state == CopyState.exists || t.state == CopyState.failed,
            );
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          left.isEmpty
                              ? l10n.transfersDone
                              : asks
                              ? l10n.transfersAsk
                              : l10n.transfersLeft(left.length),
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      const Icon(Icons.expand_less),
                    ],
                  ),
                ),
                if (total > 0) LinearProgressIndicator(value: done / total),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// How to reach a place, in one line.
String placeLine(L10n l10n, SshBackend ssh, SshPlace place) => switch (place) {
  SshHost() => switch (ssh.userOf(place)) {
    null => place.addresses.first.host,
    final user => '$user@${place.addresses.first.host}',
  },
  SshTarget(:final name) => name,
  SshDevice() => l10n.linkedDevice,
};

class FilePane extends StatelessWidget {
  const FilePane({
    super.key,
    required this.view,
    required this.tile,
    required this.title,
    required this.copyLabel,
    required this.copyIcon,
    required this.onCopy,
    this.actions = const [],
  });

  final FileView view;
  final Widget tile;
  final String title;
  final String copyLabel;
  final IconData copyIcon;

  /// Null while there is nowhere to copy to.
  final ValueChanged<List<FileEntry>>? onCopy;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: view,
    builder: (context, _) {
      final up = view.folder == null ? null : view.side.parent(view.folder!);
      return Material(
        color: Theme.of(context).colorScheme.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _head(context),
            if (view.selected.isEmpty) _path(context, up) else _chosen(context),
            SizedBox(
              height: 2,
              child: view.loading ? const LinearProgressIndicator() : null,
            ),
            if (view.error case final error?)
              StripBox(
                text: explainSshFailure(L10n.of(context), fileFailure(error)),
                actions: [
                  TextButton(
                    onPressed: view.open,
                    child: Text(L10n.of(context).tryAgain),
                  ),
                  if (view.entries != null)
                    IconButton(
                      onPressed: view.clearError,
                      tooltip: L10n.of(context).close,
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
            Expanded(child: _list(context)),
          ],
        ),
      );
    },
  );

  Widget _head(BuildContext context) {
    final l10n = L10n.of(context);
    final folder = view.folder;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
      child: Row(
        children: [
          tile,
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            onPressed: folder == null ? null : () => _newFolder(context),
            tooltip: l10n.newFolder,
            icon: const Icon(Icons.create_new_folder_outlined),
          ),
          IconButton(
            onPressed: view.open,
            tooltip: l10n.refresh,
            icon: const Icon(Icons.refresh),
          ),
          ...actions,
        ],
      ),
    );
  }

  Widget _path(BuildContext context, String? up) {
    final l10n = L10n.of(context);
    final folder = view.folder;
    final shown = folder == null ? '' : view.side.show(folder);
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 12),
      child: Row(
        children: [
          IconButton(
            onPressed: up == null ? null : () => view.open(up),
            tooltip: l10n.folderUp,
            icon: const Icon(Icons.arrow_upward),
          ),
          Expanded(
            child: Tooltip(
              message: l10n.goToFolder,
              child: InkWell(
                onTap: folder == null ? null : () => _goTo(context, shown),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: AlignmentDirectional.centerStart,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  // The end of a long path says more than its start.
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Text(
                      shown,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(fontFamily: 'Zero Link Mono'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chosen(BuildContext context) {
    final l10n = L10n.of(context);
    final chosen = view.chosen;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Row(
        children: [
          IconButton(
            onPressed: () => view.select({}),
            tooltip: l10n.clearSelection,
            icon: const Icon(Icons.close),
          ),
          Expanded(
            child: Text(
              l10n.selectedCount(chosen.length),
              style: Theme.of(context).textTheme.labelLarge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            onPressed: onCopy == null
                ? null
                : () {
                    onCopy!(chosen);
                    view.select({});
                  },
            tooltip: copyLabel,
            icon: Icon(copyIcon),
          ),
          if (chosen.length == 1)
            IconButton(
              onPressed: () => _rename(context, chosen.single),
              tooltip: l10n.rename,
              icon: const Icon(Icons.edit_outlined),
            ),
          IconButton(
            onPressed: () => _delete(context, chosen),
            tooltip: l10n.delete,
            icon: const Icon(Icons.delete_outline),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _list(BuildContext context) {
    final l10n = L10n.of(context);
    final entries = view.entries;
    if (entries == null) return const SizedBox.shrink();
    final shown = view.shown;
    final hidden = entries.where((e) => e.name.startsWith('.')).length;
    return ListView.builder(
      key: PageStorageKey(view.folder),
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: shown.length + 1,
      itemBuilder: (context, i) {
        if (i < shown.length) return _row(context, shown[i]);
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (entries.isEmpty) Text(l10n.folderEmpty),
              if (hidden > 0)
                TextButton(
                  onPressed: view.toggleHidden,
                  child: Text(
                    view.showHidden ? l10n.hideHidden : l10n.showHidden(hidden),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _row(BuildContext context, FileEntry entry) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = view.selected.contains(entry.path);
    final opens = entry.kind == FileKind.folder || entry.kind == FileKind.link;
    void toggle() => view.select(
      selected
          ? ({...view.selected}..remove(entry.path))
          : {...view.selected, entry.path},
    );
    final details = [
      if (entry.kind == FileKind.link) l10n.fileLink,
      if (entry.kind == FileKind.file) formatSize(entry.size),
      if (entry.modified case final time?)
        DateFormat.yMMMd(l10n.localeName).add_Hm().format(time),
    ].join(' · ');
    return Material(
      color: selected ? colors.surfaceContainerHighest : colors.surface,
      child: InkWell(
        onTap: opens ? () => view.open(entry.path) : toggle,
        onLongPress: toggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 16, 2),
          child: Row(
            children: [
              Checkbox(
                value: selected,
                onChanged: (_) => toggle(),
                semanticLabel: entry.name,
              ),
              Icon(
                switch (entry.kind) {
                  FileKind.folder => Icons.folder,
                  FileKind.link => Icons.shortcut,
                  _ => Icons.insert_drive_file_outlined,
                },
                size: 22,
                color: entry.kind == FileKind.folder
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name,
                      style: theme.textTheme.bodyMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _newFolder(BuildContext context) async {
    final l10n = L10n.of(context);
    final name = await _askText(
      context,
      l10n.newFolder,
      l10n.name,
      isName: true,
    );
    if (name == null) return;
    view.change(
      () => view.side.createFolder(view.side.join(view.folder!, name)),
    );
  }

  Future<void> _rename(BuildContext context, FileEntry entry) async {
    final l10n = L10n.of(context);
    final name = await _askText(
      context,
      l10n.rename,
      l10n.name,
      text: entry.name,
      isName: true,
    );
    if (name == null || name == entry.name) return;
    view.change(
      () => view.side.rename(entry.path, view.side.join(view.folder!, name)),
    );
  }

  Future<void> _goTo(BuildContext context, String shown) async {
    final l10n = L10n.of(context);
    final path = await _askText(
      context,
      l10n.goToFolder,
      l10n.folder,
      text: shown,
    );
    if (path != null) view.open(view.side.read(path));
  }

  Future<void> _delete(BuildContext context, List<FileEntry> chosen) async {
    final l10n = L10n.of(context);
    final sure = await confirmDelete(
      context,
      chosen.length == 1
          ? l10n.deleteTitle(chosen.single.name)
          : l10n.deleteCount(chosen.length),
      chosen.any((e) => e.kind == FileKind.folder)
          ? l10n.deleteFolders(title)
          : l10n.deleteFiles(title),
    );
    if (!sure) return;
    view.change(() async {
      for (final entry in chosen) {
        await view.side.remove(entry);
      }
    });
  }
}

Future<String?> _askText(
  BuildContext context,
  String title,
  String label, {
  String text = '',
  bool isName = false,
}) => showDialog<String>(
  context: context,
  builder: (_) => _AskText(title, label, text, isName: isName),
);

class _AskText extends StatefulWidget {
  const _AskText(this.title, this.label, this.text, {required this.isName});

  final String title, label, text;
  final bool isName;

  @override
  State<_AskText> createState() => _AskTextState();
}

class _AskTextState extends State<_AskText> {
  late final _field = TextEditingController(text: widget.text);
  bool _wrong = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _done() {
    final text = _field.text.trim();
    final wrong =
        text.isEmpty ||
        widget.isName &&
            (text == '.' || text == '..' || text.contains(RegExp(r'[/\x00]')));
    wrong ? setState(() => _wrong = true) : Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: TextField(
          controller: _field,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _done(),
          decoration: InputDecoration(
            labelText: widget.label,
            errorText: _wrong ? l10n.nameInvalid : null,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _done, child: Text(l10n.ok)),
      ],
    );
  }
}

class TransferList extends StatelessWidget {
  const TransferList(this.desk, {super.key, this.onFold});

  final FilesDesk desk;
  final VoidCallback? onFold;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final copies = desk.transfers.reversed.toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16, right: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.transfers,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              TextButton(
                onPressed: copies.any((t) => !t.unfinished)
                    ? desk.clearDone
                    : null,
                child: Text(l10n.clearDone),
              ),
              if (onFold != null)
                IconButton(
                  onPressed: onFold,
                  tooltip: l10n.hideTransfers,
                  icon: const Icon(Icons.expand_more),
                ),
            ],
          ),
        ),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 8),
            itemCount: copies.length,
            itemBuilder: (context, i) => _TransferRow(
              key: ObjectKey(copies[i]),
              desk: desk,
              copy: copies[i],
            ),
          ),
        ),
      ],
    );
  }
}

class _TransferRow extends StatelessWidget {
  const _TransferRow({super.key, required this.desk, required this.copy});

  final FilesDesk desk;
  final Transfer copy;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([copy, copy.server]),
    builder: (context, _) {
      final l10n = L10n.of(context);
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final failed = copy.state == CopyState.failed;
      final waits =
          copy.state == CopyState.running && copy.server.state is! SshConnected;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        child: Row(
          children: [
            Icon(
              copy.upload ? Icons.upload : Icons.download,
              size: 22,
              color: colors.onSurfaceVariant,
              semanticLabel: copy.upload ? l10n.upload : l10n.download,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    copy.name,
                    style: theme.textTheme.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _status(l10n, waits: waits),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: failed ? colors.error : null,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (copy.unfinished && copy.total > 0) ...[
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: copy.done / copy.total,
                      semanticsLabel: copy.name,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            ..._actions(context, l10n, waits: waits),
            IconButton(
              onPressed: () => desk.cancel(copy),
              tooltip: copy.unfinished && !copy.leftover
                  ? l10n.cancelCopy(copy.name)
                  : l10n.removeFromList(copy.name),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      );
    },
  );

  String _status(L10n l10n, {required bool waits}) {
    final of = l10n.bytesOf(formatSize(copy.done), formatSize(copy.total));
    return switch (copy.state) {
      CopyState.waiting => l10n.copyWaiting,
      CopyState.running when waits => sessionStatus(l10n, copy.server.state),
      CopyState.running => copy.total == 0 ? l10n.copyStarting : of,
      CopyState.paused => l10n.copyPaused(of),
      CopyState.exists => l10n.copyExists,
      CopyState.failed when copy.leftover => l10n.copyLeftover,
      CopyState.failed => explainSshFailure(l10n, fileFailure(copy.error!)),
      CopyState.done when copy.skipped.isEmpty => l10n.copyDone(
        formatSize(copy.total),
      ),
      CopyState.done => l10n.copySkipped(copy.skipped.length),
    };
  }

  List<Widget> _actions(
    BuildContext context,
    L10n l10n, {
    required bool waits,
  }) => switch (copy.state) {
    CopyState.running when waits && copy.server != desk.server => [
      TextButton(
        onPressed: () {
          desk.show(copy.server);
          Navigator.of(context).popUntil((route) => route.isFirst);
        },
        child: Text(l10n.open),
      ),
    ],
    CopyState.waiting || CopyState.running => [
      IconButton(
        onPressed: () => desk.pause(copy),
        tooltip: l10n.pauseCopy(copy.name),
        icon: const Icon(Icons.pause),
      ),
    ],
    CopyState.paused => [
      IconButton(
        onPressed: () => desk.resume(copy),
        tooltip: l10n.resumeCopy(copy.name),
        icon: const Icon(Icons.play_arrow),
      ),
    ],
    CopyState.failed when !copy.leftover => [
      TextButton(
        onPressed: () => desk.resume(copy),
        child: Text(l10n.tryAgain),
      ),
    ],
    CopyState.exists => [
      TextButton(
        onPressed: () => desk.resume(copy, overwrite: true),
        child: Text(l10n.replace),
      ),
    ],
    CopyState.done when copy.skipped.isNotEmpty => [
      TextButton(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l10n.skippedTitle),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(l10n.skippedWhy),
                    const SizedBox(height: 12),
                    SelectableText(copy.skipped.join('\n')),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.close),
              ),
            ],
          ),
        ),
        child: Text(l10n.show),
      ),
    ],
    _ => const [],
  };
}
