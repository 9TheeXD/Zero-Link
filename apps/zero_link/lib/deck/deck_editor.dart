import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../src/rust/api/deck.dart';
import '../src/rust/api/system.dart' show PowerAction;
import '../widgets.dart';
import 'deck.dart';
import 'deck_page.dart' show DeckCell;
import 'runner.dart';

/// Null for one that was deleted.
typedef ButtonEdited = ({DeckButton? button});
typedef PageEdited = ({DeckPage? page});

/// The functions of a script, as they are written.
const _scriptHelp = '''
keys("Ctrl+C")  text("abc")  wait(0.5)
player("play" / "next" / "previous")
volume(30)  volume("+5")  volume("mute")
power("lock" / "sleep" / "restart" / "shutDown")
open("firefox", "--new-window")  page("OBS")
load(): cpu, gpu, memory, heat
media(): playing, title, artist, volume, muted

if media().playing && load().cpu < 50 {
  for i in 0..3 { volume("-5"); wait(1); }
}''';

String _powerName(L10n l10n, String action) => switch (action) {
  'lock' => l10n.powerLock,
  'sleep' => l10n.powerSleep,
  'restart' => l10n.powerRestart,
  _ => l10n.powerOff,
};

String _playerName(L10n l10n, String key) => switch (key) {
  'next' => l10n.nextTrack,
  'previous' => l10n.previousTrack,
  _ => '${l10n.play} / ${l10n.pause}',
};

/// What an act does, in words. With [whole] a script is shown, too, and nothing stays hidden.
String sayAct(L10n l10n, DeckAct act, {bool whole = false}) {
  final value = act.value;
  final said = switch (act.kind) {
    Do.keys => l10n.keyPresses(value),
    Do.text => l10n.keyTypes(value),
    Do.player => _playerName(l10n, value),
    Do.volume => l10n.deckSaysVolume(
      [
        if (value == 'mute') l10n.deckMute else '$value%',
        if (act.extra.isNotEmpty) act.extra,
      ].join(' · '),
    ),
    Do.power => _powerName(l10n, value),
    Do.open => l10n.deckSaysOpen('$value ${act.extra}'.trim()),
    Do.page => l10n.deckSaysPage(value),
    Do.wait => l10n.deckSaysWait(value),
    Do.script => whole ? '${l10n.deckScript}\n$value' : l10n.deckScript,
  };
  return said.replaceAllMapped(
    hiddenCharacters,
    (hidden) => const {'\n', '\t'}.contains(hidden[0]) ? hidden[0]! : '\ufffd',
  );
}

/// Pops with what the button is now, and with nothing when it stays as it was.
class ButtonEditor extends StatefulWidget {
  const ButtonEditor({super.key, this.was, required this.pages});

  final DeckButton? was;

  /// The names to choose from.
  final List<String> pages;

  @override
  State<ButtonEditor> createState() => _ButtonEditorState();
}

class _ButtonEditorState extends State<ButtonEditor> {
  late DeckButton _button = widget.was ?? const DeckButton();
  late final _label = TextEditingController(text: _button.label);
  bool _changed = false;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  void _change(DeckButton button) => setState(() {
    _button = button;
    _changed = true;
  });

  void _save() => Navigator.pop<ButtonEdited>(context, (button: _button));

  Future<void> _leave() async {
    if (_changed) {
      final l10n = L10n.of(context);
      final sure = await confirmDelete(
        context,
        l10n.discardTitle,
        _button.label.isEmpty ? l10n.deckNoName : _button.label,
        action: l10n.discard,
      );
      if (!sure || !mounted) return;
    }
    Navigator.pop(context);
  }

  Future<void> _editAct([int? at]) async {
    final act = await showDialog<DeckAct>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ActDialog(
        was: at == null ? null : _button.acts[at],
        pages: widget.pages,
      ),
    );
    if (act == null || !mounted) return;
    final acts = [..._button.acts];
    at == null ? acts.add(act) : acts[at] = act;
    _change(_button.copy(acts: acts));
  }

  Future<void> _pickIcon() async {
    final icon = await showDialog<String>(
      context: context,
      builder: (context) => FormKeys(
        child: AlertDialog(
          title: Text(L10n.of(context).deckIcon),
          scrollable: true,
          content: Wrap(
            children: [
              for (final MapEntry(key: name, value: icon) in deckIcons.entries)
                IconButton(
                  onPressed: () => Navigator.pop(context, name),
                  tooltip: name,
                  isSelected: name == _button.icon,
                  icon: Icon(icon),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(L10n.of(context).cancel),
            ),
          ],
        ),
      ),
    );
    if (icon != null && mounted) _change(_button.copy(icon: icon));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final acts = _button.acts;
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (left, _) {
        if (!left) _leave();
      },
      child: FormKeys(
        onEscape: _leave,
        onSubmit: _save,
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              widget.was == null ? l10n.deckNewButton : l10n.deckEditButton,
            ),
            actions: [
              if (widget.was != null)
                IconButton(
                  onPressed: () =>
                      Navigator.pop<ButtonEdited>(context, (button: null)),
                  tooltip: l10n.delete,
                  icon: const Icon(Icons.delete_outline),
                ),
            ],
          ),
          body: SafeArea(
            child: PanelBody(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: SizedBox(
                      width: 120,
                      height: 46 + MediaQuery.textScalerOf(context).scale(40),
                      child: DeckCell(_button, onTap: _pickIcon),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _label,
                    maxLength: 100,
                    decoration: InputDecoration(
                      labelText: l10n.deckLabel,
                      counterText: '',
                    ),
                    onChanged: (label) =>
                        _change(_button.copy(label: label.trim())),
                  ),
                  const SizedBox(height: 14),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: _pickIcon,
                      icon: Icon(deckIcons[_button.icon]),
                      label: Text(l10n.deckIcon),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(l10n.deckColor, style: text.bodyMedium),
                  Wrap(
                    children: [
                      for (final MapEntry(key: name, value: color)
                          in deckColors.entries)
                        IconButton(
                          onPressed: () => _change(_button.copy(color: name)),
                          tooltip: l10n.deckColorName(name),
                          isSelected: name == _button.color,
                          iconSize: 30,
                          color: color,
                          selectedIcon: Icon(Icons.check_circle, color: color),
                          icon: const Icon(Icons.circle),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(l10n.deckDoes, style: text.titleMedium),
                  const SizedBox(height: 8),
                  ReorderableListView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    onReorderItem: (from, to) => _change(
                      _button.copy(
                        acts: [...acts]
                          ..removeAt(from)
                          ..insert(to, acts[from]),
                      ),
                    ),
                    children: [
                      for (final (i, act) in acts.indexed)
                        _actRow(l10n, i, act),
                    ],
                  ),
                  if (acts.length < DeckButton.maxActs)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton.tonalIcon(
                        onPressed: _editAct,
                        icon: const Icon(Icons.add),
                        label: Text(l10n.deckAddAct),
                      ),
                    ),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: _save, child: Text(l10n.save)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actRow(L10n l10n, int at, DeckAct act) {
    final said = sayAct(l10n, act);
    return ListTile(
      key: ValueKey(at),
      contentPadding: EdgeInsets.zero,
      title: Text(said, maxLines: 2, overflow: TextOverflow.ellipsis),
      onTap: () => _editAct(at),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: () =>
                _change(_button.copy(acts: [..._button.acts]..removeAt(at))),
            tooltip: l10n.removeNamed(said),
            icon: const Icon(Icons.close),
          ),
          ReorderableDragStartListener(
            index: at,
            child: Semantics(
              label: l10n.moveNamed(said),
              child: const SizedBox.square(
                dimension: 48,
                child: Icon(Icons.drag_handle),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActDialog extends StatefulWidget {
  const _ActDialog({this.was, required this.pages});

  final DeckAct? was;
  final List<String> pages;

  @override
  State<_ActDialog> createState() => _ActDialogState();
}

class _ActDialogState extends State<_ActDialog> {
  late Do _kind = widget.was?.kind ?? Do.keys;

  /// One for each kind, so that nothing is lost while looking at another one.
  late final _values = {
    for (final kind in Do.values)
      kind: TextEditingController(
        text: kind == widget.was?.kind ? widget.was!.value : _first(kind),
      ),
  };
  late final _extra = TextEditingController(text: widget.was?.extra);
  final _held = <String>{};
  String? _key;
  late String _volume;
  String? _error;

  String _first(Do kind) => switch (kind) {
    Do.player => 'play',
    Do.volume => '5',
    Do.power => 'lock',
    Do.page => widget.pages.first,
    Do.wait => '1',
    _ => '',
  };

  @override
  void initState() {
    super.initState();
    if (widget.was case DeckAct(kind: Do.keys, :final value)) {
      final usages = readKeys(value)!;
      final names = [
        for (final MapEntry(key: name, value: usage) in keyUsages.entries)
          if (usages.contains(usage)) name,
      ];
      _held.addAll(names.where(heldNames.contains));
      // A file can have more than one, which stay together here.
      _key = names.where((name) => !_held.contains(name)).join('+');
      if (_key!.isEmpty) _key = null;
    }
    final volume = _values[Do.volume]!;
    _volume = switch (widget.was) {
      DeckAct(kind: Do.volume, :final value) =>
        value == 'mute'
            ? value
            : value.startsWith(RegExp('[+-]'))
            ? value[0]
            : '',
      _ => '+',
    };
    volume.text = _volume == 'mute'
        ? '5'
        : volume.text.replaceFirst(RegExp('[+-]'), '');
  }

  @override
  void dispose() {
    for (final field in [..._values.values, _extra]) {
      field.dispose();
    }
    super.dispose();
  }

  void _save() {
    final l10n = L10n.of(context);
    final typed = _values[_kind]!.text;
    final value = switch (_kind) {
      Do.keys => [
        for (final name in heldNames)
          if (_held.contains(name)) name,
        ?_key,
      ].join('+'),
      Do.volume => _volume == 'mute' ? 'mute' : '$_volume${typed.trim()}',
      Do.text || Do.script => typed,
      _ => typed.trim(),
    };
    String? error;
    DeckAct? act;
    try {
      act = DeckAct.read({
        'do': _kind.name,
        'value': value,
        if (_kind == Do.open || _kind == Do.volume) 'with': _extra.text.trim(),
      });
    } on DeckRefused {
      error = switch (_kind) {
        Do.keys => l10n.deckKeyMissing,
        Do.volume => l10n.deckPercentWrong,
        Do.wait => l10n.deckSecondsWrong,
        _ => l10n.deckMissing,
      };
    }
    if (_kind == Do.volume && (int.tryParse(typed) ?? 0) > 100) {
      error = l10n.deckPercentWrong;
    }
    if (act != null && _kind == Do.script) {
      if (checkScript(script: value) case final failure?) {
        error = scriptError(l10n, failure);
      }
    }
    if (error == null) {
      Navigator.pop(context, act);
    } else {
      setState(() => _error = error);
    }
  }

  Widget _field(
    String label, {
    TextEditingController? of,
    String? help,
    int? lines = 1,
    bool code = false,
    bool number = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: TextField(
      controller: of ?? _values[_kind],
      autocorrect: false,
      enableSuggestions: false,
      smartDashesType: SmartDashesType.disabled,
      smartQuotesType: SmartQuotesType.disabled,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : lines == 1
          ? null
          : TextInputType.multiline,
      minLines: lines == 1 ? null : lines,
      maxLines: lines == 1 ? 1 : 12,
      onSubmitted: lines == 1 ? (_) => _save() : null,
      style: code
          ? Theme.of(context).textTheme.bodyMedium
                ?.copyWith(fontFamily: 'Zero Link Mono')
          : null,
      decoration: InputDecoration(
        labelText: label,
        helperText: help,
        helperMaxLines: 5,
        alignLabelWithHint: true,
      ),
    ),
  );

  Widget _choice(String label, Map<String, String> options) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Choice(
      key: ValueKey(_kind),
      label: label,
      value: options.containsKey(_values[_kind]!.text)
          ? _values[_kind]!.text
          : null,
      options: options,
      onChanged: (value) => _values[_kind]!.text = value ?? '',
    ),
  );

  List<Widget> _fields(L10n l10n) {
    final small = Theme.of(context).textTheme.bodySmall;
    return switch (_kind) {
      Do.keys => [
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final name in heldNames)
              FilterChip(
                label: Text(name),
                selected: _held.contains(name),
                onSelected: (on) =>
                    setState(() => on ? _held.add(name) : _held.remove(name)),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Choice<String?>(
          label: l10n.deckKey,
          value: _key,
          options: {
            null: l10n.deckKeyNone,
            if (_key case final key? when !keyUsages.containsKey(key)) key: key,
            for (final name in keyUsages.keys)
              if (!heldNames.contains(name)) name: name,
          },
          onChanged: (key) => _key = key,
        ),
      ],
      Do.text => [_field(l10n.deckText, lines: 3)],
      Do.player => [
        _choice(l10n.deckChoose, {
          for (final key in ['play', 'next', 'previous'])
            key: _playerName(l10n, key),
        }),
      ],
      Do.volume => [
        const SizedBox(height: 14),
        Choice(
          label: l10n.deckChoose,
          value: _volume,
          options: {
            '+': l10n.deckLouder,
            '-': l10n.deckQuieter,
            '': l10n.deckVolumeTo,
            'mute': l10n.deckMute,
          },
          onChanged: (volume) => setState(() => _volume = volume ?? '+'),
        ),
        if (_volume != 'mute') _field(l10n.deckPercent, number: true),
        _field(l10n.deckOfProgram, of: _extra, help: l10n.deckOfProgramHow),
      ],
      Do.power => [
        _choice(l10n.deckChoose, {
          for (final action in PowerAction.values)
            action.name: _powerName(l10n, action.name),
        }),
      ],
      Do.open => [
        _field(l10n.deckOpenWhat, help: l10n.deckOpenHow),
        _field(l10n.deckArguments, of: _extra),
      ],
      Do.page => [
        _choice(l10n.deckPage, {for (final page in widget.pages) page: page}),
      ],
      Do.wait => [_field(l10n.deckSeconds, number: true)],
      Do.script => [
        _field(l10n.deckScript, lines: 6, code: true),
        const SizedBox(height: 10),
        Text('${l10n.deckScriptHow} ${l10n.deckScriptFor}', style: small),
        const SizedBox(height: 8),
        SelectableText(
          _scriptHelp,
          style: small?.copyWith(fontFamily: 'Zero Link Mono'),
        ),
      ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return FormKeys(
      onSubmit: _save,
      child: AlertDialog(
        title: Text(l10n.deckAct),
        scrollable: true,
        insetPadding: const EdgeInsets.all(16),
        content: SizedBox(
          width: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Choice(
                label: l10n.deckKindTitle,
                value: _kind,
                options: {
                  for (final kind in Do.values) kind: l10n.deckKind(kind.name),
                },
                onChanged: (kind) => setState(() {
                  _kind = kind ?? _kind;
                  final was = widget.was;
                  _extra.text = _kind == was?.kind ? was!.extra : '';
                  _error = null;
                }),
              ),
              ..._fields(l10n),
              if (_error case final error?) ErrorLine(error),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(onPressed: _save, child: Text(l10n.done)),
        ],
      ),
    );
  }
}

class PageDialog extends StatefulWidget {
  const PageDialog({
    super.key,
    required this.page,
    required this.isNew,
    required this.others,
    required this.tells,
    required this.seen,
  });

  final DeckPage page;
  final bool isNew;

  /// The names of the other pages.
  final Set<String> others;

  /// The computer says which program is in front.
  final bool tells;
  final List<String> seen;

  @override
  State<PageDialog> createState() => _PageDialogState();
}

class _PageDialogState extends State<PageDialog> {
  late final _name = TextEditingController(text: widget.page.name);
  late final _program = TextEditingController(text: widget.page.program);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _program.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty || widget.others.contains(name)) {
      setState(() => _error = L10n.of(context).deckPageNameWrong);
      return;
    }
    final page = widget.page.copy(name: name, program: _program.text.trim());
    Navigator.pop<PageEdited>(context, (page: page));
  }

  Future<void> _delete() async {
    final l10n = L10n.of(context);
    final sure = await confirmDelete(
      context,
      l10n.deleteTitle(widget.page.name),
      l10n.deckDeletePageBody,
    );
    if (sure && mounted) Navigator.pop<PageEdited>(context, (page: null));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return FormKeys(
      onSubmit: _save,
      child: AlertDialog(
        title: Text(widget.isNew ? l10n.addPage : l10n.deckPage),
        scrollable: true,
        insetPadding: const EdgeInsets.all(16),
        content: SizedBox(
          width: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              TextField(
                controller: _name,
                maxLength: 100,
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: l10n.deckPageName,
                  errorText: _error,
                  errorMaxLines: 3,
                  counterText: '',
                ),
              ),
              if (widget.tells || widget.page.program.isNotEmpty) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: _program,
                  maxLength: 200,
                  autocorrect: false,
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    labelText: l10n.deckProgram,
                    helperText: l10n.deckProgramHow,
                    helperMaxLines: 5,
                    counterText: '',
                  ),
                ),
                if (widget.seen.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(l10n.deckSeen),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final program in widget.seen)
                        ActionChip(
                          label: Text(program),
                          onPressed: () => _program.text = program,
                        ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
        actions: [
          if (!widget.isNew && widget.others.isNotEmpty)
            TextButton(
              onPressed: _delete,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: Text(l10n.delete),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(onPressed: _save, child: Text(l10n.save)),
        ],
      ),
    );
  }
}

class GridDialog extends StatefulWidget {
  const GridDialog({super.key, required this.deck, required this.onChanged});

  final MacroDeck deck;
  final ValueChanged<MacroDeck> onChanged;

  @override
  State<GridDialog> createState() => _GridDialogState();
}

class _GridDialogState extends State<GridDialog> {
  late MacroDeck _deck = widget.deck;

  void _change(MacroDeck deck, bool save) {
    setState(() => _deck = deck);
    if (save) widget.onChanged(deck);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return FormKeys(
      onSubmit: () => Navigator.pop(context),
      child: AlertDialog(
        title: Text(l10n.deckGrid),
        scrollable: true,
        content: Column(
          children: [
            SettingSlider(
              label: l10n.deckColumns,
              value: _deck.columns.toDouble(),
              min: MacroDeck.minColumns.toDouble(),
              max: MacroDeck.maxColumns.toDouble(),
              divisions: MacroDeck.maxColumns - MacroDeck.minColumns,
              onChanged: (value, save) =>
                  _change(_deck.copy(columns: value.round()), save),
            ),
            SettingSlider(
              label: l10n.deckRows,
              value: _deck.rows.toDouble(),
              min: 1,
              max: MacroDeck.maxRows.toDouble(),
              divisions: MacroDeck.maxRows - 1,
              onChanged: (value, save) =>
                  _change(_deck.copy(rows: value.round()), save),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.done),
          ),
        ],
      ),
    );
  }
}
