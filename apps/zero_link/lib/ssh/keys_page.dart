import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../palette.dart';
import '../widgets.dart';
import 'key_bar.dart';
import 'key_pages.dart';
import 'ssh.dart';
import 'terminal_prefs.dart';

/// The pages of keys below a terminal, on devices without a keyboard.
class KeysPage extends StatelessWidget {
  const KeysPage({super.key, required this.ssh});

  final SshBackend ssh;

  void _open(BuildContext context, int at) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _PageEditor(ssh: ssh, at: at),
    ),
  );

  Future<void> _add(BuildContext context) async {
    final l10n = L10n.of(context);
    KeyPage? picked;
    PaletteItem item(
      IconData icon,
      String title,
      String detail,
      KeyPage page,
    ) => (
      icon: Icon(icon),
      title: title,
      detail: detail,
      run: () => picked = page,
    );
    await showPalette(context, [
      item(
        Icons.add,
        l10n.emptyPage,
        '',
        KeyPage(name: l10n.newPage, keys: const []),
      ),
      for (final ready in ReadyPage.values)
        () {
          final page = readyPage(ready, readyPageName(l10n, ready));
          return item(
            page.grid ? Icons.grid_view : Icons.linear_scale,
            page.name,
            l10n.keyCount(page.keys.length),
            page,
          );
        }(),
    ], hint: l10n.addPage);
    if (picked == null || !context.mounted) return;
    final pages = [...keyPages(l10n), picked!];
    terminalPrefs.setPages(pages);
    if (picked!.keys.isEmpty) _open(context, pages.length - 1);
  }

  Future<void> _reset(BuildContext context) async {
    final l10n = L10n.of(context);
    final sure = await confirmDelete(
      context,
      l10n.resetKeysTitle,
      l10n.resetKeysBody,
      action: l10n.reset,
    );
    if (sure) terminalPrefs.setPages(null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return FormKeys(
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.editKeys)),
        body: _Narrow(
          child: ListenableBuilder(
            listenable: terminalPrefs,
            builder: (context, _) {
              final pages = keyPages(l10n);
              return ReorderableListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                buildDefaultDragHandles: false,
                onReorderItem: (from, to) => terminalPrefs.setPages(
                  [...pages]
                    ..removeAt(from)
                    ..insert(to, pages[from]),
                ),
                header: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.editKeysHow,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () => _add(context),
                            icon: const Icon(Icons.add),
                            label: Text(l10n.addPage),
                          ),
                          if (terminalPrefs.pages != null)
                            TextButton(
                              onPressed: () => _reset(context),
                              child: Text(l10n.reset),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                children: [
                  for (final (i, page) in pages.indexed)
                    _Row(
                      key: ValueKey(i),
                      at: i,
                      leading: Icon(
                        page.grid ? Icons.grid_view : Icons.linear_scale,
                      ),
                      title: page.name.isEmpty
                          ? l10n.pageNumber(i + 1)
                          : page.name,
                      line:
                          '${_whereName(l10n, _whereOf(page))} · '
                          '${l10n.keyCount(page.keys.length)}',
                      onTap: () => _open(context, i),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

enum _Where { bar, both, panel }

_Where _whereOf(KeyPage page) => page.grid
    ? _Where.panel
    : page.inPanel
    ? _Where.both
    : _Where.bar;

String _whereName(L10n l10n, _Where where) => switch (where) {
  _Where.bar => l10n.pageBar,
  _Where.both => l10n.pageBoth,
  _Where.panel => l10n.pageGrid,
};

class _Narrow extends StatelessWidget {
  const _Narrow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: child,
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.at,
    required this.leading,
    required this.title,
    required this.line,
    required this.onTap,
    this.onDelete,
  });

  final int at;
  final Widget leading;
  final String title, line;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 14),
          leading: leading,
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(line, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: onTap,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onDelete != null)
                IconButton(
                  onPressed: onDelete,
                  tooltip: l10n.removeNamed(title),
                  icon: const Icon(Icons.close),
                ),
              ReorderableDragStartListener(
                index: at,
                child: Semantics(
                  label: l10n.moveNamed(title),
                  child: const SizedBox.square(
                    dimension: 48,
                    child: Icon(Icons.drag_handle),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Every change is kept at once.
class _PageEditor extends StatefulWidget {
  const _PageEditor({required this.ssh, required this.at});

  final SshBackend ssh;
  final int at;

  @override
  State<_PageEditor> createState() => _PageEditorState();
}

class _PageEditorState extends State<_PageEditor> {
  TextEditingController? _name;

  @override
  void dispose() {
    _name?.dispose();
    super.dispose();
  }

  void _change(KeyPage page, {bool save = true}) => terminalPrefs.setPages(
    [...keyPages(L10n.of(context))]..[widget.at] = page,
    save: save,
  );

  Future<void> _edit(KeyPage page, [int? at]) async {
    final key = await showDialog<PadKey>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _KeyDialog(ssh: widget.ssh, was: at == null ? null : page.keys[at]),
    );
    if (key == null) return;
    final keys = [...page.keys];
    at == null ? keys.add(key) : keys[at] = key;
    _change(page.copy(keys: keys));
  }

  void _delete() {
    final pages = [...keyPages(L10n.of(context))]..removeAt(widget.at);
    Navigator.of(context).pop();
    terminalPrefs.setPages(pages);
  }

  String _does(L10n l10n, PadKey key) => switch (key.kind) {
    PadDo.keys =>
      heldKeys.containsKey(key.value)
          ? l10n.keyHeld
          : l10n.keyPresses(
              parseStrokes(key.value)!.map(strokeLabel).join(', '),
            ),
    PadDo.text => l10n.keyTypes(key.value),
    PadDo.run => l10n.keyRuns(key.value),
    PadDo.saved => l10n.keySaved,
    PadDo.app => l10n.keyApp,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([terminalPrefs, widget.ssh]),
      builder: (context, _) {
        final pages = keyPages(l10n);
        if (widget.at >= pages.length) return const SizedBox.shrink();
        final page = pages[widget.at];
        _name ??= TextEditingController(text: page.name);
        return FormKeys(
          child: Scaffold(
            appBar: AppBar(
              title: Text(page.name),
              actions: [
                if (pages.length > 1)
                  IconButton(
                    onPressed: _delete,
                    tooltip: l10n.deletePage,
                    icon: const Icon(Icons.delete_outline),
                  ),
                const SizedBox(width: 8),
              ],
            ),
            body: _Narrow(
              child: ReorderableListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                buildDefaultDragHandles: false,
                onReorderItem: (from, to) => _change(
                  page.copy(
                    keys: [...page.keys]
                      ..removeAt(from)
                      ..insert(to, page.keys[from]),
                  ),
                ),
                header: _header(l10n, page),
                children: [
                  for (final (i, key) in page.keys.indexed)
                    () {
                      final (label, icon) = padFace(l10n, widget.ssh, key);
                      return _Row(
                        key: ValueKey(i),
                        at: i,
                        leading: SizedBox(
                          width: 56,
                          child: icon == null
                              ? Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall,
                                )
                              : Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Icon(icon),
                                ),
                        ),
                        title: label,
                        line: _does(l10n, key),
                        onTap: () => _edit(page, i),
                        onDelete: () => _change(
                          page.copy(keys: [...page.keys]..removeAt(i)),
                        ),
                      );
                    }(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _header(L10n l10n, KeyPage page) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 6),
      TextField(
        controller: _name,
        decoration: InputDecoration(labelText: l10n.name),
        onChanged: (name) => _change(page.copy(name: name.trim())),
      ),
      const SizedBox(height: 14),
      SegmentedButton(
        showSelectedIcon: false,
        segments: [
          for (final where in _Where.values)
            ButtonSegment(value: where, label: Text(_whereName(l10n, where))),
        ],
        selected: {_whereOf(page)},
        onSelectionChanged: (where) => _change(
          page.copy(
            grid: where.single == _Where.panel,
            inPanel: where.single != _Where.bar,
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(switch (_whereOf(page)) {
        _Where.bar => l10n.pageBarHow,
        _Where.both => l10n.pageBothHow,
        _Where.panel => l10n.pageGridHow,
      }, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 10),
      if (page.grid || page.inPanel)
        SettingSlider(
          label: l10n.keysPerRow,
          value: page.columns.toDouble(),
          min: KeyPage.minColumns.toDouble(),
          max: KeyPage.maxColumns.toDouble(),
          divisions: KeyPage.maxColumns - KeyPage.minColumns,
          onChanged: (value, save) =>
              _change(page.copy(columns: value.round()), save: save),
        ),
      SettingSlider(
        label: l10n.keyHeight,
        value: page.height,
        min: KeyPage.minHeight,
        max: KeyPage.maxHeight,
        divisions: 10,
        onChanged: (value, save) =>
            _change(page.copy(height: value), save: save),
      ),
      const SizedBox(height: 6),
      FilledButton.tonalIcon(
        onPressed: () => _edit(page),
        icon: const Icon(Icons.add),
        label: Text(l10n.addKey),
      ),
      const SizedBox(height: 14),
    ],
  );
}

class _KeyDialog extends StatefulWidget {
  const _KeyDialog({required this.ssh, this.was});

  final SshBackend ssh;
  final PadKey? was;

  @override
  State<_KeyDialog> createState() => _KeyDialogState();
}

class _KeyDialogState extends State<_KeyDialog> {
  late PadDo _kind = widget.was?.kind ?? PadDo.keys;
  late final _label = TextEditingController(text: widget.was?.label);
  late final _text = TextEditingController(
    text: switch (widget.was) {
      PadKey(kind: PadDo.text || PadDo.run, :final value) => value,
      _ => null,
    },
  );
  late List<Stroke> _strokes = switch (widget.was) {
    PadKey(kind: PadDo.keys, :final value) => parseStrokes(value)!,
    _ => const [],
  };
  late String? _saved = widget.was?.kind == PadDo.saved
      ? widget.was!.value
      : null;
  late PadAction _action = widget.was?.kind == PadDo.app
      ? PadAction.values.byName(widget.was!.value)
      : PadAction.paste;
  final _held = <String>{};
  final _save = FocusNode();

  @override
  void dispose() {
    _save.dispose();
    _label.dispose();
    _text.dispose();
    super.dispose();
  }

  String get _value => switch (_kind) {
    PadDo.keys => writeStrokes(_strokes),
    PadDo.text => _text.text,
    PadDo.run => _text.text.trim(),
    PadDo.saved => _saved ?? '',
    PadDo.app => _action.name,
  };

  Future<void> _pick() async {
    final l10n = L10n.of(context);
    String? picked;
    PaletteItem item(String key, String title, [String detail = '']) => (
      icon: const Icon(Icons.keyboard_alt_outlined),
      title: title,
      detail: detail,
      run: () => picked = key,
    );
    await showPalette(
      context,
      [
        for (final MapEntry(:key, :value) in namedKeys.entries)
          item(key, value.$2, switch (key) {
            'left' => l10n.keyLeft,
            'down' => l10n.keyDown,
            'up' => l10n.keyUp,
            'right' => l10n.keyRight,
            _ => '',
          }),
        if (_held.isEmpty && _strokes.isEmpty)
          for (final MapEntry(:key, :value) in heldKeys.entries)
            item(key, value, l10n.keyHeld),
      ],
      hint: l10n.keySearch,
      fallback: (text) => text.runes.length == 1 && parseStrokes(text) != null
          ? item(text, text)
          : null,
    );
    if (picked case final key?) {
      setState(() {
        final old = _strokes.where((s) => !heldKeys.containsKey(s.key));
        _strokes = [
          ...old,
          (
            control: _held.contains('ctrl'),
            alt: _held.contains('alt'),
            shift: _held.contains('shift'),
            key: key,
          ),
        ];
        _held.clear();
      });
      // The next Enter saves, instead of asking for one more key.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _save.requestFocus();
      });
    }
  }

  void _done() {
    if (_value.isEmpty) return;
    final label = _label.text.trim();
    Navigator.pop(
      context,
      PadKey(_kind, _value, label: label.isEmpty ? null : label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return FormKeys(
      onSubmit: _done,
      child: AlertDialog(
        title: Text(widget.was == null ? l10n.addKey : l10n.editKey),
        scrollable: true,
        content: SizedBox(
          width: 440,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              DropdownButtonFormField(
                isExpanded: true,
                initialValue: _kind,
                decoration: InputDecoration(labelText: l10n.keyDoes),
                items: [
                  for (final kind in PadDo.values)
                    if (kind != PadDo.saved ||
                        _kind == PadDo.saved ||
                        widget.ssh.snippets.isNotEmpty)
                      DropdownMenuItem(
                        value: kind,
                        child: Text(switch (kind) {
                          PadDo.keys => l10n.doKeys,
                          PadDo.text => l10n.doText,
                          PadDo.run => l10n.doRun,
                          PadDo.saved => l10n.doSaved,
                          PadDo.app => l10n.doApp,
                        }),
                      ),
                ],
                onChanged: (kind) => setState(() => _kind = kind!),
              ),
              const SizedBox(height: 14),
              ..._fields(l10n),
              const SizedBox(height: 14),
              TextField(
                controller: _label,
                onSubmitted: (_) => _done(),
                decoration: InputDecoration(labelText: l10n.keyLabel),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          ListenableBuilder(
            listenable: _text,
            builder: (context, _) => FilledButton(
              focusNode: _save,
              onPressed: _value.isEmpty ? null : _done,
              child: Text(l10n.save),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _fields(L10n l10n) {
    final text = Theme.of(context).textTheme;
    switch (_kind) {
      case PadDo.keys:
        return [
          if (_strokes.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              children: [
                for (final (i, stroke) in _strokes.indexed)
                  InputChip(
                    label: Text(strokeLabel(stroke)),
                    deleteButtonTooltipMessage: l10n.removeNamed(
                      strokeLabel(stroke),
                    ),
                    onDeleted: () =>
                        setState(() => _strokes = [..._strokes]..removeAt(i)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final MapEntry(:key, :value) in heldKeys.entries)
                FilterChip(
                  label: Text(value),
                  selected: _held.contains(key),
                  onSelected: (on) =>
                      setState(() => on ? _held.add(key) : _held.remove(key)),
                ),
              FilledButton.tonal(
                onPressed: _pick,
                child: Text(
                  _strokes.isEmpty ? l10n.chooseKey : l10n.chooseNextKey,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(l10n.chooseKeyHow, style: text.bodySmall),
        ];
      case PadDo.text || PadDo.run:
        return [
          TextField(
            controller: _text,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            style: text.bodyMedium?.copyWith(fontFamily: terminalFonts.first),
            decoration: InputDecoration(
              labelText: _kind == PadDo.text ? l10n.doText : l10n.snippetText,
            ),
          ),
          const SizedBox(height: 8),
          Text(l10n.keyNotSecret, style: text.bodySmall),
        ];
      case PadDo.saved:
        return [
          DropdownButtonFormField(
            initialValue: widget.ssh.snippets.any((s) => s.id == _saved)
                ? _saved
                : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.doSaved),
            items: [
              for (final snippet in widget.ssh.snippets)
                DropdownMenuItem(value: snippet.id, child: Text(snippet.name)),
            ],
            onChanged: (id) => setState(() => _saved = id),
          ),
        ];
      case PadDo.app:
        return [
          DropdownButtonFormField(
            isExpanded: true,
            initialValue: _action,
            decoration: InputDecoration(labelText: l10n.doApp),
            items: [
              for (final action in PadAction.values)
                DropdownMenuItem(
                  value: action,
                  child: Text(padActionName(l10n, action)),
                ),
            ],
            onChanged: (action) => setState(() => _action = action!),
          ),
        ];
    }
  }
}
