import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../cards.dart';
import '../l10n/l10n.dart';
import '../theme.dart';
import 'file_pane.dart';
import 'files.dart';
import 'folders.dart';
import 'hosts_page.dart';
import 'session_state.dart';
import 'ssh.dart';
import 'transfers.dart';

export 'files.dart' show formatSize;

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
    fileLook.load();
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
      desk: _desk,
      view: _desk.here,
      tile: const IconTile(Icons.computer, TileColors.slate, size: 32),
      title: l10n.thisDevice,
      copyLabel: l10n.upload,
      copyIcon: Icons.upload,
      onCopy: _desk.there?.folder == null
          ? null
          : (entries) =>
                _desk.upload([for (final e in entries) (e.path, e.name)]),
      actions: [
        if (defaultTargetPlatform == TargetPlatform.iOS)
          if (_desk.here.side case final LocalFiles side)
            _otherFolders(l10n, side),
      ],
    );
  }

  /// Beside its own folder iOS gives an app those that its owner opens for it.
  Widget _otherFolders(L10n l10n, LocalFiles side) {
    final view = _desk.here;
    void change(Future<String?> Function() what) => view.change(() async {
      final to = await what();
      await side.findFolders();
      if (to != null) await view.open(to);
    });
    return ListenableBuilder(
      listenable: view,
      builder: (context, _) => PopupMenuButton<VoidCallback>(
        enabled: side.roots.isNotEmpty,
        tooltip: l10n.foldersOther,
        icon: const Icon(Icons.folder_copy_outlined),
        onSelected: (act) => act(),
        itemBuilder: (context) {
          final MapEntry(key: own, value: _) = side.roots.entries.first;
          final now = crumbs(side, view.folder ?? own).first.$1;
          return [
            for (final MapEntry(key: path, value: name) in side.roots.entries)
              CheckedPopupMenuItem(
                value: () => view.open(path),
                checked: path == now,
                child: Text(name),
              ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: () => change(Folders.add),
              child: Text(l10n.folderAdd),
            ),
            if (now != own)
              PopupMenuItem(
                value: () => change(() async {
                  await Folders.remove(now);
                  return own;
                }),
                child: Text(l10n.folderForget(side.show(now))),
              ),
          ];
        },
      ),
    );
  }

  Widget _there(BuildContext context, {required bool wide}) {
    final l10n = L10n.of(context);
    final server = _desk.server;
    if (server == null) return _choose(context);
    return ListenableBuilder(
      listenable: Listenable.merge([server, _desk.there, _desk.here]),
      builder: (context, _) {
        final state = server.state;
        final isPhone = switch (_desk.here.side) {
          LocalFiles(:final roots) => roots.isNotEmpty,
          _ => false,
        };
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
                desk: _desk,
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
                  // The pane of a phone does not have all of its files.
                  if (!wide || isPhone)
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
                autofocus: true,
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
