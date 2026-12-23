import 'package:flutter/foundation.dart';
import 'package:xterm2/xterm.dart' show TerminalKey;

/// One press: a named key such as `pageup`, or a character, with what is held meanwhile.
typedef Stroke = ({bool control, bool alt, bool shift, String key});

/// Keys an on-screen keyboard lacks, as they are written in the settings and shown.
const namedKeys = {
  'esc': (TerminalKey.escape, 'Esc'),
  'tab': (TerminalKey.tab, 'Tab'),
  'enter': (TerminalKey.enter, 'Enter'),
  'space': (TerminalKey.space, 'Space'),
  'backspace': (TerminalKey.backspace, 'Backspace'),
  'insert': (TerminalKey.insert, 'Ins'),
  'delete': (TerminalKey.delete, 'Del'),
  'left': (TerminalKey.arrowLeft, '←'),
  'down': (TerminalKey.arrowDown, '↓'),
  'up': (TerminalKey.arrowUp, '↑'),
  'right': (TerminalKey.arrowRight, '→'),
  'home': (TerminalKey.home, 'Home'),
  'end': (TerminalKey.end, 'End'),
  'pageup': (TerminalKey.pageUp, 'PgUp'),
  'pagedown': (TerminalKey.pageDown, 'PgDn'),
  'f1': (TerminalKey.f1, 'F1'),
  'f2': (TerminalKey.f2, 'F2'),
  'f3': (TerminalKey.f3, 'F3'),
  'f4': (TerminalKey.f4, 'F4'),
  'f5': (TerminalKey.f5, 'F5'),
  'f6': (TerminalKey.f6, 'F6'),
  'f7': (TerminalKey.f7, 'F7'),
  'f8': (TerminalKey.f8, 'F8'),
  'f9': (TerminalKey.f9, 'F9'),
  'f10': (TerminalKey.f10, 'F10'),
  'f11': (TerminalKey.f11, 'F11'),
  'f12': (TerminalKey.f12, 'F12'),
};

/// Alone, they are held for the next key.
const heldKeys = {'ctrl': 'Ctrl', 'alt': 'Alt', 'shift': 'Shift'};

/// Reads `ctrl+b c`: presses with a space between them. Null for anything else.
List<Stroke>? parseStrokes(String text) {
  final strokes = <Stroke>[];
  for (var word in text.split(' ')) {
    final held = <String>{};
    for (var found = true; found;) {
      found = false;
      for (final name in heldKeys.keys) {
        if (word.startsWith('$name+') && word.length > name.length + 1) {
          held.add(name);
          word = word.substring(name.length + 1);
          found = true;
        }
      }
    }
    final known =
        namedKeys.containsKey(word) ||
        word.runes.length == 1 && word.codeUnitAt(0) > 0x20 ||
        held.isEmpty && heldKeys.containsKey(word);
    if (!known) return null;
    strokes.add((
      control: held.contains('ctrl'),
      alt: held.contains('alt'),
      shift: held.contains('shift'),
      key: word,
    ));
  }
  return strokes;
}

String writeStrokes(List<Stroke> strokes) => [
  for (final s in strokes)
    '${s.control ? 'ctrl+' : ''}${s.alt ? 'alt+' : ''}${s.shift ? 'shift+' : ''}${s.key}',
].join(' ');

String strokeLabel(Stroke s) {
  final held = s.control || s.alt || s.shift;
  return [
    if (s.control) 'Ctrl',
    if (s.alt) 'Alt',
    if (s.shift) 'Shift',
    namedKeys[s.key]?.$2 ??
        heldKeys[s.key] ??
        (held ? s.key.toUpperCase() : s.key),
  ].join('+');
}

enum PadAction {
  paste,
  copy,
  selectText,
  keyboard,
  nextPage,
  previousPage,
  larger,
  smaller,
  savedCommands,
}

enum PadDo { keys, text, run, saved, app }

/// A key the user can put on a page.
@immutable
class PadKey {
  const PadKey(this.kind, this.value, {this.label});

  final PadDo kind;

  /// Strokes, text, a command, the id of a saved command, or the name of a [PadAction].
  final String value;

  /// Null shows what it does.
  final String? label;

  /// Null for what this version does not know.
  static PadKey? read(Object? json) {
    if (json is! Map) return null;
    for (final kind in PadDo.values) {
      final value = json[kind.name];
      if (value is! String || value.isEmpty) continue;
      if (kind == PadDo.keys && parseStrokes(value) == null) continue;
      final action = PadAction.values.asNameMap()[value];
      if (kind == PadDo.app && action == null) continue;
      final label = json['label'];
      return PadKey(kind, value, label: label is String ? label : null);
    }
    return null;
  }

  Map<String, Object> toJson() => {kind.name: value, 'label': ?label};
}

/// A page of keys: a bar above the keyboard, a group in the panel that takes its place, or both.
@immutable
class KeyPage {
  const KeyPage({
    required this.name,
    required this.keys,
    this.grid = false,
    this.inPanel = true,
    this.columns = 6,
    this.height = 48,
  });

  final String name;
  final List<PadKey> keys;

  /// Only in the panel. It had pages of its own once, which were called grids.
  final bool grid;

  /// Also in the panel, when it is a bar.
  final bool inPanel;

  /// In the panel, on the width of a phone.
  final int columns;

  /// Of each key.
  final double height;

  static const minHeight = 48.0, maxHeight = 88.0;
  static const minColumns = 3, maxColumns = 12;

  static KeyPage? read(Object? json) {
    if (json is! Map || json['keys'] is! List) return null;
    final columns = json['columns'], height = json['height'];
    return KeyPage(
      name: json['name'] is String ? json['name'] as String : '',
      grid: json['grid'] == true,
      inPanel: json['panel'] != false,
      columns: columns is num
          ? columns.clamp(minColumns, maxColumns).round()
          : 6,
      height: height is num
          ? height.clamp(minHeight, maxHeight).toDouble()
          : minHeight,
      keys: [for (final key in json['keys'] as List) ?PadKey.read(key)],
    );
  }

  Map<String, Object> toJson() => {
    'name': name,
    'grid': grid,
    'panel': inPanel,
    'columns': columns,
    'height': height,
    'keys': [for (final key in keys) key.toJson()],
  };

  KeyPage copy({
    String? name,
    List<PadKey>? keys,
    bool? grid,
    bool? inPanel,
    int? columns,
    double? height,
  }) => KeyPage(
    name: name ?? this.name,
    keys: keys ?? this.keys,
    grid: grid ?? this.grid,
    inPanel: inPanel ?? this.inPanel,
    columns: columns ?? this.columns,
    height: height ?? this.height,
  );
}

enum ReadyPage { basic, control, symbols, functionKeys, tmux, vim, git, docker }

List<PadKey> _strokes(String text) => [
  for (final key in text.split(' ')) PadKey(PadDo.keys, key),
];

List<PadKey> _labelled(PadDo kind, Map<String, String> keys) => [
  for (final MapEntry(key: label, :value) in keys.entries)
    PadKey(kind, value, label: label),
];

/// What a ready-made page holds. The labels are the words of each program, so they stay English.
KeyPage readyPage(ReadyPage page, String name) => switch (page) {
  ReadyPage.basic => KeyPage(
    name: name,
    keys: _strokes(
      r'esc tab ctrl alt left down up right | / - ~ home end pageup pagedown',
    ),
  ),
  ReadyPage.control => KeyPage(
    name: name,
    grid: true,
    columns: 4,
    keys: _strokes(
      'ctrl+c ctrl+d ctrl+z ctrl+l ctrl+r ctrl+a ctrl+e ctrl+w ctrl+u ctrl+k alt+b alt+f',
    ),
  ),
  ReadyPage.symbols => KeyPage(
    name: name,
    keys: _strokes(
      r'''| / - ~ _ \ & ; : " ' * $ < > ( ) [ ] { } = ` # ! ? @ % ^ +''',
    ),
  ),
  ReadyPage.functionKeys => KeyPage(
    name: name,
    keys: _strokes('f1 f2 f3 f4 f5 f6 f7 f8 f9 f10 f11 f12 insert delete'),
  ),
  ReadyPage.tmux => KeyPage(
    name: name,
    grid: true,
    columns: 3,
    keys: _labelled(PadDo.keys, const {
      'New window': 'ctrl+b c',
      'Next window': 'ctrl+b n',
      'Last window': 'ctrl+b p',
      'Split right': 'ctrl+b %',
      'Split down': 'ctrl+b "',
      'Next pane': 'ctrl+b o',
      'Zoom pane': 'ctrl+b z',
      'Scroll': 'ctrl+b [',
      'Detach': 'ctrl+b d',
    }),
  ),
  ReadyPage.vim => KeyPage(
    name: name,
    grid: true,
    columns: 4,
    keys: _labelled(PadDo.keys, const {
      'Esc': 'esc',
      ':w': 'esc : w enter',
      ':wq': 'esc : w q enter',
      ':q!': 'esc : q ! enter',
      'Undo': 'esc u',
      'Redo': 'esc ctrl+r',
      'dd': 'esc d d',
      'yy': 'esc y y',
      'Paste': 'esc p',
      'Search': 'esc /',
      'Top': 'esc g g',
      'Bottom': 'esc G',
    }),
  ),
  ReadyPage.git => KeyPage(
    name: name,
    grid: true,
    columns: 3,
    keys: [
      ..._labelled(PadDo.run, const {
        'status': 'git status',
        'diff': 'git diff',
        'log': 'git log --oneline -20',
        'pull': 'git pull',
        'push': 'git push',
        'branch': 'git branch',
      }),
      ..._labelled(PadDo.text, const {
        'add': 'git add ',
        'commit': 'git commit -m "',
        'switch': 'git switch ',
      }),
    ],
  ),
  ReadyPage.docker => KeyPage(
    name: name,
    grid: true,
    columns: 3,
    keys: [
      ..._labelled(PadDo.run, const {
        'ps': 'docker ps',
        'ps -a': 'docker ps -a',
        'images': 'docker images',
        'up': 'docker compose up -d',
        'compose ps': 'docker compose ps',
        'logs': 'docker compose logs --tail 100 -f',
      }),
      ..._labelled(PadDo.text, const {
        'exec': 'docker exec -it ',
        'restart': 'docker restart ',
        'stop': 'docker stop ',
      }),
    ],
  ),
};
