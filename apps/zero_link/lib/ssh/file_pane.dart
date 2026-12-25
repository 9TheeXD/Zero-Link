import 'dart:math';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../widgets.dart';
import 'file_preview.dart';
import 'files.dart';
import 'session_state.dart';
import 'transfers.dart';

/// What is dragged, and the view it comes from.
typedef _Dragged = ({FileView from, List<FileEntry> entries});

/// A folder of one side: a list or a grid, worked with fingers, a mouse or the keys.
class FilePane extends StatefulWidget {
  const FilePane({
    super.key,
    required this.desk,
    required this.view,
    required this.tile,
    required this.title,
    required this.copyLabel,
    required this.copyIcon,
    required this.onCopy,
    this.actions = const [],
  });

  final FilesDesk desk;
  final FileView view;
  final Widget tile;
  final String title;
  final String copyLabel;
  final IconData copyIcon;

  /// Null while there is nowhere to copy to.
  final ValueChanged<List<FileEntry>>? onCopy;
  final List<Widget> actions;

  @override
  State<FilePane> createState() => _FilePaneState();
}

class _FilePaneState extends State<FilePane> {
  FileView get view => widget.view;
  FilesDesk get desk => widget.desk;

  final _focus = FocusNode();
  final _scroll = ScrollController();

  /// Of the last press: a mouse chooses with a click, a finger opens.
  var _pointer = PointerDeviceKind.touch;
  Duration _pressed = Duration.zero;
  (String, Duration)? _clicked;

  /// How the entries lie on screen, to bring one into sight.
  int _columns = 1;
  double _rowHeight = 1;

  EdgeDraggingAutoScroller? _edges;
  Offset? _dragAt;

  @override
  void dispose() {
    _stopScroll();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _open(FileEntry entry) =>
      entry.kind == FileKind.folder || entry.kind == FileKind.link
      ? view.open(entry.path)
      : _preview(entry);

  Future<void> _preview(FileEntry entry) async {
    await previewFile(
      context,
      view,
      entry,
      copyLabel: widget.copyLabel,
      copyIcon: widget.copyIcon,
      onCopy: widget.onCopy,
    );
    if (mounted) _reveal();
  }

  void _tap(FileEntry entry) {
    final held = HardwareKeyboard.instance;
    final toggle = held.isControlPressed || held.isMetaPressed;
    if (_pointer != PointerDeviceKind.mouse) {
      view.selected.isEmpty &&
              (entry.kind == FileKind.folder || entry.kind == FileKind.link)
          ? view.open(entry.path)
          : view.point(entry.path, toggle: true);
      return;
    }
    final last = _clicked;
    _clicked = (entry.path, _pressed);
    if (toggle || held.isShiftPressed) {
      view.point(entry.path, toggle: toggle, extend: held.isShiftPressed);
    } else if (last?.$1 == entry.path &&
        _pressed - last!.$2 < kDoubleTapTimeout) {
      _clicked = null;
      _open(entry);
    } else {
      view.point(entry.path);
    }
  }

  void _step(int by) {
    view.step(by, extend: HardwareKeyboard.instance.isShiftPressed);
    _reveal();
  }

  void _reveal() {
    final at = view.shown.indexWhere((entry) => entry.path == view.cursor);
    if (at < 0 || !_scroll.hasClients) return;
    final top = at ~/ _columns * _rowHeight;
    final position = _scroll.position;
    final bottom = top + _rowHeight - position.viewportDimension;
    if (top < position.pixels) {
      _scroll.jumpTo(top);
    } else if (bottom > position.pixels) {
      _scroll.jumpTo(min(bottom + 12, max(position.maxScrollExtent, 0)));
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || !node.hasPrimaryFocus || view.folder == null) {
      return KeyEventResult.ignored;
    }
    final held = HardwareKeyboard.instance;
    final command = held.isControlPressed || held.isMetaPressed;
    final again = event is KeyRepeatEvent;
    final chosen = view.chosen;
    final current =
        view.shown.where((e) => e.path == view.cursor).firstOrNull ??
        chosen.firstOrNull;
    final up = view.side.parent(view.folder!);
    // The place of the letter, as a Thai layout has none of them.
    if (command && !held.isAltPressed && !held.isShiftPressed) {
      switch (event.physicalKey) {
        case PhysicalKeyboardKey.keyA:
          view.selectAll();
        case PhysicalKeyboardKey.keyC when widget.onCopy != null:
          desk.take(view, cut: false);
        case PhysicalKeyboardKey.keyX:
          desk.take(view, cut: true);
        case PhysicalKeyboardKey.keyV when !again && desk.canPaste(view):
          desk.paste(view);
        default:
          return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    if (held.isAltPressed) {
      if (event.logicalKey != LogicalKeyboardKey.arrowUp || up == null) {
        return KeyEventResult.ignored;
      }
      if (!again) view.open(up);
      return KeyEventResult.handled;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
        _step(-_columns);
      case LogicalKeyboardKey.arrowDown:
        _step(_columns);
      case LogicalKeyboardKey.arrowLeft when fileLook.grid:
        _step(-1);
      case LogicalKeyboardKey.arrowRight when fileLook.grid:
        _step(1);
      case LogicalKeyboardKey.pageUp || LogicalKeyboardKey.pageDown:
        final rows = _scroll.position.viewportDimension ~/ _rowHeight;
        final by = max(1, rows) * _columns;
        _step(event.logicalKey == LogicalKeyboardKey.pageUp ? -by : by);
      case LogicalKeyboardKey.home:
        _step(-view.shown.length);
      case LogicalKeyboardKey.end:
        // The first press would only find the start.
        if (view.cursor == null) view.step(0);
        _step(view.shown.length);
      // Held down they would go through folder after folder, or ask again and again.
      case _ when again:
        return KeyEventResult.ignored;
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter
          when current != null:
        _open(current);
      case LogicalKeyboardKey.space when current != null:
        _preview(current);
      case LogicalKeyboardKey.backspace when up != null:
        view.open(up);
      case LogicalKeyboardKey.delete when chosen.isNotEmpty:
        _delete(chosen);
      case LogicalKeyboardKey.f2 when chosen.length == 1:
        _rename(chosen.single);
      case LogicalKeyboardKey.f5:
        view.open();
      case LogicalKeyboardKey.escape when desk.clip != null:
        desk.dropClip();
      case LogicalKeyboardKey.escape when chosen.isNotEmpty:
        view.select({});
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([view, fileLook, desk]),
    builder: (context, _) {
      final l10n = L10n.of(context);
      final clip = desk.clip;
      return Material(
        color: Theme.of(context).colorScheme.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The way stays: what is selected can be dropped on a folder of it.
            if (view.selected.isEmpty) _head() else _chosen(),
            _path(),
            SizedBox(
              height: 2,
              child: view.loading ? const LinearProgressIndicator() : null,
            ),
            if (view.error case final error?)
              StripBox(
                text: explainSshFailure(l10n, fileFailure(error)),
                actions: [
                  TextButton(onPressed: view.open, child: Text(l10n.tryAgain)),
                  if (view.entries != null)
                    IconButton(
                      onPressed: view.clearError,
                      tooltip: l10n.close,
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
            if (clip != null && clip.cut == (clip.from == view))
              StripBox(
                text: clip.cut
                    ? l10n.filesMoveHere(clip.entries.length)
                    : l10n.filesCopyHere(clip.entries.length),
                actions: [
                  TextButton(
                    onPressed: desk.canPaste(view)
                        ? () => desk.paste(view)
                        : null,
                    child: Text(l10n.paste),
                  ),
                  IconButton(
                    onPressed: desk.dropClip,
                    tooltip: l10n.cancel,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            Expanded(child: _entries()),
          ],
        ),
      );
    },
  );

  Widget _head() {
    final l10n = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
      child: Row(
        children: [
          widget.tile,
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.title,
              style: Theme.of(context).textTheme.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            onPressed: view.folder == null ? null : _newFolder,
            tooltip: l10n.newFolder,
            icon: const Icon(Icons.create_new_folder_outlined),
          ),
          IconButton(
            onPressed: view.open,
            tooltip: l10n.refresh,
            icon: const Icon(Icons.refresh),
          ),
          ...widget.actions,
        ],
      ),
    );
  }

  Widget _path() {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final folder = view.folder;
    final way = folder == null ? null : crumbs(view.side, folder);
    final up = folder == null ? null : view.side.parent(folder);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            onPressed: up == null ? null : () => view.open(up),
            tooltip: l10n.folderUp,
            icon: const Icon(Icons.arrow_upward),
          ),
          Expanded(
            // The end of a long path says more than its start.
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Row(
                  children: [
                    for (final (i, (path, name))
                        in (way ?? const []).indexed) ...[
                      if (i > 0)
                        Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      _Target(
                        desk: desk,
                        to: view,
                        folder: path,
                        builder: (context, over) => TextButton(
                          onPressed: path == folder
                              ? view.open
                              : () => view.open(path),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(28, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            foregroundColor: path == folder
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.onSurfaceVariant,
                            backgroundColor: over
                                ? theme.colorScheme.secondaryContainer
                                : null,
                          ),
                          child: name.isEmpty
                              ? Icon(
                                  Icons.computer,
                                  semanticLabel: widget.title,
                                )
                              : Text(name),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // On a phone there is nowhere else.
          if (_roots.isEmpty)
            IconButton(
              onPressed: folder == null ? null : _goTo,
              tooltip: l10n.goToFolder,
              icon: const Icon(Icons.edit_location_alt_outlined),
            ),
          const _LookButton(),
        ],
      ),
    );
  }

  Widget _chosen() {
    final l10n = L10n.of(context);
    final chosen = view.chosen;
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.all(4),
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
          if (chosen case [final entry] when entry.kind != FileKind.folder)
            IconButton(
              onPressed: () => _preview(entry),
              tooltip: l10n.filePreview,
              icon: const Icon(Icons.visibility_outlined),
            ),
          IconButton(
            onPressed: widget.onCopy == null ? null : () => _copy(chosen),
            tooltip: widget.copyLabel,
            icon: Icon(widget.copyIcon),
          ),
          IconButton(
            onPressed: () => _delete(chosen),
            tooltip: l10n.delete,
            icon: const Icon(Icons.delete_outline),
          ),
          Builder(
            builder: (context) => IconButton(
              onPressed: () {
                final box = context.findRenderObject()! as RenderBox;
                _menu(box.localToGlobal(box.size.bottomRight(Offset.zero)));
              },
              tooltip: l10n.filesMore,
              icon: const Icon(Icons.more_vert),
            ),
          ),
        ],
      ),
    );
  }

  void _copy(List<FileEntry> entries) {
    widget.onCopy!(entries);
    view.select({});
  }

  /// For what is selected, or for the folder itself.
  Future<void> _menu(Offset at) async {
    final l10n = L10n.of(context);
    final area = Overlay.of(context).context.size!;
    final chosen = view.chosen;
    PopupMenuItem<VoidCallback> item(
      IconData icon,
      String label,
      VoidCallback? action,
    ) => PopupMenuItem(
      value: action,
      enabled: action != null,
      child: Row(
        spacing: 14,
        children: [
          Icon(icon, size: 20),
          Flexible(child: Text(label)),
        ],
      ),
    );
    final all = item(
      Icons.select_all,
      MaterialLocalizations.of(context).selectAllButtonLabel,
      view.selectAll,
    );
    final action = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromLTRB(
        at.dx,
        at.dy,
        area.width - at.dx,
        area.height - at.dy,
      ),
      items: chosen.isEmpty
          ? [
              item(
                Icons.create_new_folder_outlined,
                l10n.newFolder,
                _newFolder,
              ),
              item(
                Icons.content_paste,
                l10n.paste,
                desk.canPaste(view) ? () => desk.paste(view) : null,
              ),
              all,
              item(Icons.refresh, l10n.refresh, view.open),
            ]
          : [
              if (chosen case [final entry])
                entry.kind == FileKind.folder || entry.kind == FileKind.link
                    ? item(
                        Icons.folder_open,
                        l10n.open,
                        () => view.open(entry.path),
                      )
                    : item(
                        Icons.visibility_outlined,
                        l10n.filePreview,
                        () => _preview(entry),
                      ),
              item(
                widget.copyIcon,
                widget.copyLabel,
                widget.onCopy == null ? null : () => _copy(chosen),
              ),
              item(
                Icons.drive_file_move_outlined,
                l10n.filesMove,
                () => desk.take(view, cut: true),
              ),
              if (chosen case [final entry])
                item(Icons.edit_outlined, l10n.rename, () => _rename(entry)),
              item(Icons.delete_outline, l10n.delete, () => _delete(chosen)),
              all,
            ],
    );
    if (mounted) action?.call();
  }

  Widget _entries() {
    if (view.entries == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return _Target(
      desk: desk,
      to: view,
      folder: view.folder!,
      onMove: _scrollAtEdge,
      onEnd: _stopScroll,
      builder: (context, over) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: over ? Border.all(color: colors.primary, width: 2) : null,
        ),
        child: Focus(
          focusNode: _focus,
          onKeyEvent: _onKey,
          onFocusChange: (_) => setState(() {}),
          child: Listener(
            onPointerDown: (event) {
              _pointer = event.kind;
              _pressed = event.timeStamp;
              _focus.requestFocus();
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: () => view.select({}),
              onSecondaryTapUp: (details) {
                view.select({});
                _menu(details.globalPosition);
              },
              child: LayoutBuilder(builder: _scrolled),
            ),
          ),
        ),
      ),
    );
  }

  /// Dragging near the top or the bottom scrolls there, for as long as it stays.
  void _scrollAtEdge(Offset at) {
    if (!_scroll.hasClients) return;
    _dragAt = at;
    final list = _scroll.position.context as ScrollableState;
    if (_edges?.scrollable != list) {
      _edges?.stopAutoScroll();
      _edges = EdgeDraggingAutoScroller(
        list,
        velocityScalar: 20,
        onScrollViewScrolled: () {
          if (_dragAt case final at?) _scrollAtEdge(at);
        },
      );
    }
    _edges!.startAutoScrollIfNecessary(
      Rect.fromCenter(center: at, width: 1, height: 64),
    );
  }

  void _stopScroll() {
    _dragAt = null;
    _edges?.stopAutoScroll();
  }

  Widget _scrolled(BuildContext context, BoxConstraints box) {
    final l10n = L10n.of(context);
    final entries = view.entries!;
    final shown = view.shown;
    final chosen = view.chosen;
    final hidden = entries.where((e) => e.name.startsWith('.')).length;
    final scaler = MediaQuery.textScalerOf(context);
    final level = fileLook.size;
    final Widget items;
    var wide = false;
    if (fileLook.grid) {
      final least = const [86.0, 116.0, 156.0, 204.0, 264.0][level];
      final room = box.maxWidth - 16;
      _columns = max(1, (room + 8) ~/ (least + 8));
      final width = (room - (_columns - 1) * 8) / _columns;
      // A name of two lines, and one below it.
      final height =
          width * 0.72 + scaler.scale(14) * 1.4 * 2 + scaler.scale(13) * 1.5;
      _rowHeight = height + 28;
      items = SliverPadding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _columns,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            mainAxisExtent: height + 20,
          ),
          itemCount: shown.length,
          itemBuilder: (context, i) =>
              _entry(shown[i], chosen, (over) => _card(shown[i], width, over)),
        ),
      );
    } else {
      _columns = 1;
      wide = box.maxWidth >= scaler.scale(500);
      final icon = const [22.0, 30.0, 38.0, 48.0, 60.0][level];
      final mobile = switch (defaultTargetPlatform) {
        TargetPlatform.android || TargetPlatform.iOS => true,
        _ => false,
      };
      _rowHeight = [
        icon + 12,
        wide
            ? scaler.scale(14) * 1.55 + 10
            : scaler.scale(14) * 1.55 + scaler.scale(13) * 1.5 + 10,
        if (mobile) 48.0,
      ].reduce(max);
      items = SliverFixedExtentList.builder(
        itemExtent: _rowHeight,
        itemCount: shown.length,
        itemBuilder: (context, i) => _entry(
          shown[i],
          chosen,
          (over) => _row(shown[i], icon, over, wide: wide),
        ),
      );
    }
    final list = CustomScrollView(
      key: PageStorageKey((view.folder, fileLook.grid)),
      controller: _scroll,
      slivers: [
        items,
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (entries.isEmpty) Text(l10n.folderEmpty),
                if (shown.isEmpty) ?_whyEmpty(l10n),
                if (hidden > 0)
                  TextButton(
                    onPressed: view.toggleHidden,
                    child: Text(
                      view.showHidden
                          ? l10n.hideHidden
                          : l10n.showHidden(hidden),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
    if (!wide) return list;
    return Column(
      children: [
        const _Columns(),
        Expanded(child: list),
      ],
    );
  }

  Map<String, String> get _roots => switch (view.side) {
    LocalFiles(:final roots) => roots,
    _ => const {},
  };

  /// A phone hides from this app what its owner sees in others.
  Widget? _whyEmpty(L10n l10n) => switch (defaultTargetPlatform) {
    TargetPlatform.iOS when view.folder == _roots.keys.firstOrNull => Text(
      l10n.folderEmptyIos(l10n.foldersOther),
    ),
    TargetPlatform.android when _roots.isNotEmpty => Text(
      l10n.folderEmptyAndroid(l10n.upload),
    ),
    _ => null,
  };

  /// What a row and a card share: they are pressed, dragged, and folders take what is dropped.
  Widget _entry(
    FileEntry entry,
    List<FileEntry> chosen,
    Widget Function(bool over) builder,
  ) {
    final selected = view.selected.contains(entry.path);
    final radius = BorderRadius.circular(fileLook.grid ? 12 : 0);
    final colors = Theme.of(context).colorScheme;
    final cursor =
        view.cursor == entry.path &&
        _focus.hasPrimaryFocus &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    Widget pressed(bool over) => Semantics(
      selected: selected,
      child: Material(
        color: over
            ? colors.secondaryContainer
            : selected
            ? colors.surfaceContainerHighest
            : fileLook.grid
            ? colors.surfaceContainerHigh
            : colors.surface,
        borderRadius: radius,
        clipBehavior: fileLook.grid ? Clip.antiAlias : Clip.none,
        child: InkWell(
          canRequestFocus: false,
          onTap: () => _tap(entry),
          onSecondaryTapUp: (details) {
            if (!selected) view.point(entry.path);
            _menu(details.globalPosition);
          },
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: over || cursor
                  ? Border.all(
                      color: over ? colors.primary : colors.onSurface,
                      width: 2,
                    )
                  : null,
            ),
            child: builder(over),
          ),
        ),
      ),
    );
    final Widget child = entry.kind == FileKind.folder
        ? _Target(
            desk: desk,
            to: view,
            folder: entry.path,
            onMove: _scrollAtEdge,
            onEnd: _stopScroll,
            builder: (context, over) => pressed(over),
          )
        : pressed(false);
    final alone = [entry];
    return _MouseDrag(
      key: ValueKey(entry.path),
      data: (from: view, entries: selected ? chosen : alone),
      feedback: _Carried(selected ? chosen : alone),
      onDragStarted: selected ? null : () => view.point(entry.path),
      // A finger that holds chooses, and one that then moves drags all of it.
      child: _FingerDrag(
        data: (from: view, entries: selected ? chosen : [...chosen, entry]),
        feedback: _Carried(selected ? chosen : [...chosen, entry]),
        onDragStarted: selected
            ? null
            : () => view.point(entry.path, toggle: true),
        child: child,
      ),
    );
  }

  Widget _row(FileEntry entry, double icon, bool over, {required bool wide}) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final size = entry.kind == FileKind.file ? formatSize(entry.size) : '';
    final time = switch (entry.modified) {
      final time? => fileDate(l10n, time),
      null => '',
    };
    final name = Text(
      entry.name,
      style: text.bodyMedium?.copyWith(
        fontWeight: entry.kind == FileKind.folder ? FontWeight.w500 : null,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 16),
      child: Row(
        children: [
          ExcludeFocus(
            child: Checkbox(
              value: view.selected.contains(entry.path),
              onChanged: (_) => view.point(entry.path, toggle: true),
              semanticLabel: entry.name,
            ),
          ),
          SizedBox(
            width: icon,
            child: Center(child: _picture(entry, icon)),
          ),
          const SizedBox(width: 12),
          if (wide) ...[
            Expanded(child: name),
            for (final (width, said) in [
              (_Columns.size, size),
              (_Columns.date, time),
            ])
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(width),
                child: Text(
                  said,
                  style: text.bodySmall,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                ),
              ),
          ] else
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  name,
                  Text(
                    [
                      if (entry.kind == FileKind.link) l10n.fileLink,
                      if (size.isNotEmpty) size,
                      if (time.isNotEmpty) time,
                    ].join(' · '),
                    style: text.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _card(FileEntry entry, double width, bool over) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Column(
          children: [
            SizedBox(
              height: width * 0.72,
              width: width,
              child: _picture(entry, width * 0.4, fills: true),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                child: Column(
                  children: [
                    Flexible(
                      child: Text(
                        entry.name,
                        style: theme.textTheme.labelLarge,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      entry.kind == FileKind.file
                          ? formatSize(entry.size)
                          : typeName(l10n, entry.type),
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (view.selected.contains(entry.path))
          PositionedDirectional(
            top: 6,
            start: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.onPrimary,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_circle,
                size: 24,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
      ],
    );
  }

  /// The picture itself when it is on this device. A server's is never fetched for this.
  Widget _picture(FileEntry entry, double size, {bool fills = false}) {
    final icon = Center(child: FileIcon(entry.type, size: size));
    final file = entry.type == FileType.image && (fills || size >= 38)
        ? view.side.local(entry)
        : null;
    // Reading much larger ones for every card would hold up scrolling.
    if (file == null || entry.size > 30000000) return icon;
    final dots = MediaQuery.devicePixelRatioOf(context);
    return Image(
      image: SmallPicture(
        file.path,
        entry.modified,
        // In steps, as every other size is decoded again.
        ((fills ? size * 2.5 : size) * dots / 128).ceil() * 128,
      ),
      fit: BoxFit.cover,
      width: fills ? double.infinity : size,
      height: fills ? double.infinity : size,
      excludeFromSemantics: true,
      frameBuilder: (_, child, frame, now) =>
          now || frame != null ? child : icon,
      errorBuilder: (_, _, _) => icon,
    );
  }

  Future<void> _newFolder() async {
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

  Future<void> _rename(FileEntry entry) async {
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

  Future<void> _goTo() async {
    final l10n = L10n.of(context);
    final path = await _askText(
      context,
      l10n.goToFolder,
      l10n.folder,
      text: view.side.show(view.folder!),
    );
    if (path != null) view.open(view.side.read(path));
  }

  Future<void> _delete(List<FileEntry> chosen) async {
    final l10n = L10n.of(context);
    final sure = await confirmDelete(
      context,
      chosen.length == 1
          ? l10n.deleteTitle(chosen.single.name)
          : l10n.deleteCount(chosen.length),
      chosen.any((e) => e.kind == FileKind.folder)
          ? l10n.deleteFolders(widget.title)
          : l10n.deleteFiles(widget.title),
    );
    if (!sure) return;
    view.change(() async {
      for (final entry in chosen) {
        await view.side.remove(entry);
      }
    });
  }
}

/// Takes files that are dropped on [folder] of [to].
class _Target extends StatelessWidget {
  const _Target({
    required this.desk,
    required this.to,
    required this.folder,
    required this.builder,
    this.onMove,
    this.onEnd,
  });

  final FilesDesk desk;
  final FileView to;
  final String folder;
  final Widget Function(BuildContext context, bool over) builder;

  /// Also called while it can't take what is dragged.
  final ValueChanged<Offset>? onMove;
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) => DragTarget<_Dragged>(
    onWillAcceptWithDetails: (details) =>
        desk.canPut(details.data.from, details.data.entries, to, folder),
    onAcceptWithDetails: (details) {
      onEnd?.call();
      desk.put(details.data.from, details.data.entries, to, folder);
    },
    onMove: (details) => onMove?.call(details.offset),
    onLeave: (_) => onEnd?.call(),
    builder: (context, coming, _) => builder(context, coming.isNotEmpty),
  );
}

/// Only for a mouse: a finger that moves at once scrolls.
class _MouseDrag extends Draggable<_Dragged> {
  const _MouseDrag({
    super.key,
    required super.data,
    required super.feedback,
    required super.child,
    super.onDragStarted,
  }) : super(dragAnchorStrategy: pointerDragAnchorStrategy);

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) => ImmediateMultiDragGestureRecognizer(
    supportedDevices: const {PointerDeviceKind.mouse},
    allowedButtonsFilter: (buttons) => buttons == kPrimaryButton,
  )..onStart = onStart;
}

class _FingerDrag extends LongPressDraggable<_Dragged> {
  const _FingerDrag({
    required super.data,
    required super.feedback,
    required super.child,
    super.onDragStarted,
  }) : super(dragAnchorStrategy: pointerDragAnchorStrategy);

  @override
  DelayedMultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) =>
      DelayedMultiDragGestureRecognizer(
          supportedDevices: {...PointerDeviceKind.values}
            ..remove(PointerDeviceKind.mouse),
        )
        ..onStart = (at) {
          HapticFeedback.selectionClick();
          return onStart(at);
        };
}

/// Beside the pointer while dragging.
class _Carried extends StatelessWidget {
  const _Carried(this.entries);

  final List<FileEntry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Transform.translate(
      offset: const Offset(14, 10),
      child: Material(
        color: theme.colorScheme.inverseSurface,
        borderRadius: BorderRadius.circular(12),
        elevation: 6,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 260),
          padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Icon(
                entries.length > 1
                    ? Icons.file_copy_outlined
                    : entries.first.kind == FileKind.folder
                    ? Icons.folder
                    : Icons.insert_drive_file_outlined,
                size: 20,
                color: theme.colorScheme.onInverseSurface,
              ),
              Flexible(
                child: Text(
                  entries.length > 1
                      ? L10n.of(context).selectedCount(entries.length)
                      : entries.first.name,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onInverseSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _sortName(L10n l10n, FileSort sort) => switch (sort) {
  FileSort.name => l10n.name,
  FileSort.size => l10n.filesSize,
  FileSort.modified => l10n.filesDate,
  FileSort.type => l10n.filesType,
};

Widget _sortArrow(L10n l10n) => Icon(
  fileLook.down ? Icons.arrow_downward : Icons.arrow_upward,
  size: 16,
  semanticLabel: fileLook.down ? l10n.filesDown : l10n.filesUp,
);

/// The names of the columns. Pressing one sorts by it.
class _Columns extends StatelessWidget {
  const _Columns();

  static const size = 84.0, date = 168.0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: fileLook,
    builder: (context, _) => _built(context),
  );

  Widget _built(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    Widget column(FileSort sort, {double? width}) {
      final button = InkWell(
        onTap: () => fileLook.sortBy(sort),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: width == null
                ? MainAxisAlignment.start
                : MainAxisAlignment.end,
            spacing: 4,
            children: [
              Flexible(
                child: Text(
                  _sortName(l10n, sort),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                ),
              ),
              if (fileLook.sort == sort) _sortArrow(l10n),
            ],
          ),
        ),
      );
      return width == null
          ? Expanded(child: button)
          : SizedBox(
              width: MediaQuery.textScalerOf(context).scale(width),
              child: button,
            );
    }

    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 16),
        child: Row(
          children: [
            column(FileSort.name),
            column(FileSort.size, width: size),
            column(FileSort.modified, width: date),
          ],
        ),
      ),
    );
  }
}

/// List or grid, the size of both, and the order.
class _LookButton extends StatelessWidget {
  const _LookButton();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: fileLook,
    builder: (context, _) => _built(context),
  );

  Widget _built(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(
          theme.colorScheme.surfaceContainerHighest,
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      builder: (context, menu, _) => IconButton(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        tooltip: l10n.filesView,
        icon: Icon(fileLook.grid ? Icons.grid_view : Icons.view_list),
      ),
      menuChildren: [
        ListenableBuilder(
          listenable: fileLook,
          builder: (context, _) => SizedBox(
            width: 264,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      SegmentedButton(
                        segments: [
                          ButtonSegment(
                            value: false,
                            icon: const Icon(Icons.view_list),
                            label: Text(l10n.filesList),
                          ),
                          ButtonSegment(
                            value: true,
                            icon: const Icon(Icons.grid_view),
                            label: Text(l10n.filesGrid),
                          ),
                        ],
                        selected: {fileLook.grid},
                        showSelectedIcon: false,
                        onSelectionChanged: (to) =>
                            fileLook.change(grid: to.single),
                      ),
                      SettingSlider(
                        label: l10n.filesItemSize,
                        value: fileLook.size + 1,
                        min: 1,
                        max: FileLook.sizes.toDouble(),
                        divisions: FileLook.sizes - 1,
                        onChanged: (value, save) =>
                            fileLook.change(size: value.round() - 1),
                      ),
                      Text(l10n.filesSortBy, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                for (final sort in FileSort.values)
                  Semantics(
                    selected: fileLook.sort == sort,
                    child: MenuItemButton(
                      closeOnActivate: false,
                      style: MenuItemButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: () => fileLook.sortBy(sort),
                      trailingIcon: fileLook.sort == sort
                          ? _sortArrow(l10n)
                          : null,
                      child: Text(_sortName(l10n, sort)),
                    ),
                  ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      ],
    );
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
  late final _field = TextEditingController.fromValue(
    TextEditingValue(
      text: widget.text,
      // Typing over it keeps the extension.
      selection: TextSelection(
        baseOffset: 0,
        extentOffset: widget.isName && widget.text.lastIndexOf('.') > 0
            ? widget.text.lastIndexOf('.')
            : widget.text.length,
      ),
    ),
  );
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
