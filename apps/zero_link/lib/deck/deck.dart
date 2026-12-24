import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../screen/remote_screen.dart' show Keys;
import '../src/rust/api/system.dart' show PowerAction;
import '../theme.dart';

/// What a button can do. The names are those in the file, and the functions of a script.
enum Do { keys, text, player, volume, power, open, page, wait, script }

enum Refusal { notOne, tooBig, unknownAct, wrongAct, samePage }

/// Why a file is not taken as a deck. [what] is the part of it.
class DeckRefused implements Exception {
  const DeckRefused(this.why, [this.what = '']);

  final Refusal why;
  final String what;

  @override
  String toString() => '${why.name} $what';
}

/// As many bytes as the computer takes, and scripts as Rust does.
const _maxText = 4096, _maxScript = 16 << 10;
const _maxName = 100;

const _named = {
  'Ctrl': 0xe0,
  'Shift': 0xe1,
  'Alt': 0xe2,
  'Win': 0xe3,
  'Enter': 0x28,
  'Esc': 0x29,
  'Backspace': 0x2a,
  'Tab': 0x2b,
  'Space': 0x2c,
  'Insert': 0x49,
  'Delete': 0x4c,
  'Home': 0x4a,
  'End': 0x4d,
  'PageUp': 0x4b,
  'PageDown': 0x4e,
  'Left': 0x50,
  'Down': 0x51,
  'Up': 0x52,
  'Right': 0x4f,
  'CapsLock': 0x39,
  'PrintScreen': 0x46,
  'ScrollLock': 0x47,
  'Pause': 0x48,
  'Menu': 0x65,
};
const heldNames = ['Ctrl', 'Shift', 'Alt', 'Win'];

/// USB HID usages by the names that people see and write.
final Map<String, int> keyUsages = {
  for (final key in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'.split(''))
    key: Keys.of(key)!,
  for (var n = 1; n <= 24; n++) 'F$n': n <= 12 ? 0x39 + n : 0x5b + n,
  ..._named,
  for (final key in "-=[]\\;'`,./".split('')) key: Keys.of(key)!,
  for (var n = 0; n <= 9; n++) 'Num$n': n == 0 ? 0x62 : 0x58 + n,
};

final _usagesInLowercase = {
  for (final MapEntry(:key, :value) in keyUsages.entries)
    key.toLowerCase(): value,
};

/// Reads `Ctrl+Shift+F5`. Null for anything else.
List<int>? readKeys(String text) {
  final usages = [
    for (final key in text.split('+'))
      _usagesInLowercase[key.trim().toLowerCase()],
  ];
  return usages.length > 8 || usages.contains(null)
      ? null
      : usages.nonNulls.toList();
}

/// One thing that a button does.
@immutable
class DeckAct {
  const DeckAct(this.kind, this.value, [this.extra = '']);

  final Do kind;

  /// Keys, a text, `play`, `+5`, `30`, `mute`, the name of a [PowerAction] or a page, a program or
  /// address, seconds, or a script.
  final String value;

  /// The arguments of a program, or the program that a volume is of.
  final String extra;

  /// Throws [DeckRefused]. Files and scripts are not to be trusted.
  factory DeckAct.read(Object? json) {
    if (json is! Map) throw const DeckRefused(Refusal.notOne);
    final kind = Do.values.asNameMap()[json['do']];
    if (kind == null) {
      final what = '${json['do']}';
      throw DeckRefused(
        Refusal.unknownAct,
        what.substring(0, min(what.length, _maxName)),
      );
    }
    final (value, extra) = (json['value'], json['with'] ?? '');
    if (value is! String || extra is! String) {
      throw DeckRefused(Refusal.wrongAct, kind.name);
    }
    bool fits(String text, int most) => utf8.encode(text).length <= most;
    final good =
        switch (kind) {
          Do.keys => value.length < 200 && readKeys(value) != null,
          Do.text => fits(value, _maxText),
          Do.player => const {'play', 'next', 'previous'}.contains(value),
          Do.volume => RegExp(r'^([+-]?\d{1,3}|mute)$').hasMatch(value),
          Do.power => PowerAction.values.asNameMap().containsKey(value),
          Do.open => fits(value, _maxText),
          Do.page => value.length <= _maxName,
          Do.wait => switch (double.tryParse(value)) {
            final seconds? => seconds >= 0 && seconds <= 600,
            null => false,
          },
          Do.script => fits(value, _maxScript),
        } &&
        value.trim().isNotEmpty &&
        fits(extra, _maxText);
    if (!good) throw DeckRefused(Refusal.wrongAct, kind.name);
    return DeckAct(kind, value, extra);
  }

  Map<String, Object> toJson() => {
    'do': kind.name,
    'value': value,
    if (extra.isNotEmpty) 'with': extra,
  };

  static const _byFunction = {
    'keys': Permission.control,
    'text': Permission.control,
    'player': Permission.media,
    'volume': Permission.media,
    'media': Permission.media,
    'power': Permission.system,
    'load': Permission.system,
    // Whoever opens any program there can do what a terminal can.
    'open': Permission.terminal,
  };
  static final _calls = RegExp('\\b(${_byFunction.keys.join('|')})\\s*\\(');
  static final _notCode = RegExp(
    r'"(?:\\.|[^"\\])*"|`[^`]*`|//.*|/\*[\s\S]*?\*/',
  );

  /// What the computer has to allow for it. It checks that itself on every use.
  Set<Permission> get needs => kind == Do.script
      ? {
          for (final call in _calls.allMatches(value.replaceAll(_notCode, ' ')))
            _byFunction[call[1]]!,
        }
      : {?_byFunction[kind.name]};
}

/// The icons to choose from. Each has to be named here, as only those are built into the app.
const deckIcons = {
  'play': Icons.play_arrow,
  'pause': Icons.pause,
  'next': Icons.skip_next,
  'previous': Icons.skip_previous,
  'louder': Icons.volume_up,
  'quieter': Icons.volume_down,
  'mute': Icons.volume_off,
  'mic': Icons.mic,
  'micOff': Icons.mic_off,
  'camera': Icons.videocam,
  'cameraOff': Icons.videocam_off,
  'record': Icons.fiber_manual_record,
  'live': Icons.sensors,
  'music': Icons.music_note,
  'headphones': Icons.headphones,
  'movie': Icons.movie,
  'photo': Icons.image,
  'screenshot': Icons.screenshot_monitor,
  'game': Icons.sports_esports,
  'lock': Icons.lock_outline,
  'sleep': Icons.bedtime_outlined,
  'power': Icons.power_settings_new,
  'restart': Icons.restart_alt,
  'computer': Icons.computer,
  'keyboard': Icons.keyboard_outlined,
  'mouse': Icons.mouse,
  'terminal': Icons.terminal,
  'code': Icons.code,
  'bug': Icons.bug_report_outlined,
  'build': Icons.build_outlined,
  'web': Icons.public,
  'link': Icons.link,
  'mail': Icons.mail_outline,
  'chat': Icons.chat_bubble_outline,
  'call': Icons.call,
  'people': Icons.groups_outlined,
  'calendar': Icons.calendar_today,
  'clock': Icons.schedule,
  'folder': Icons.folder_outlined,
  'file': Icons.description_outlined,
  'copy': Icons.copy,
  'paste': Icons.content_paste,
  'cut': Icons.content_cut,
  'undo': Icons.undo,
  'redo': Icons.redo,
  'save': Icons.save_outlined,
  'search': Icons.search,
  'print': Icons.print_outlined,
  'delete': Icons.delete_outline,
  'edit': Icons.edit_outlined,
  'brush': Icons.brush_outlined,
  'zoomIn': Icons.zoom_in,
  'zoomOut': Icons.zoom_out,
  'fullscreen': Icons.fullscreen,
  'window': Icons.web_asset,
  'left': Icons.arrow_back,
  'right': Icons.arrow_forward,
  'up': Icons.arrow_upward,
  'down': Icons.arrow_downward,
  'home': Icons.home_outlined,
  'star': Icons.star_outline,
  'heart': Icons.favorite_outline,
  'light': Icons.lightbulb_outline,
  'bolt': Icons.bolt,
};

const deckColors = {
  'blue': TileColors.blue,
  'teal': TileColors.teal,
  'orange': TileColors.orange,
  'pink': TileColors.pink,
  'violet': TileColors.violet,
  'grey': TileColors.slate,
};

/// Without what would hide or turn round the text beside it.
String _plain(Object? text, int most) {
  if (text is! String) throw const DeckRefused(Refusal.notOne);
  final plain = text.replaceAll(hiddenCharacters, '').trim();
  if (plain.length > most) throw const DeckRefused(Refusal.tooBig);
  return plain;
}

final hiddenCharacters = RegExp(
  '[\u0000-\u001f\u007f-\u009f\u200e\u200f\u202a-\u202e\u2066-\u2069]',
);

List<T> _list<T>(Object? json, int most, T Function(Object?) read) {
  if (json is! List) throw const DeckRefused(Refusal.notOne);
  if (json.length > most) throw const DeckRefused(Refusal.tooBig);
  return [for (final one in json) read(one)];
}

@immutable
class DeckButton {
  const DeckButton({
    this.label = '',
    this.icon = 'bolt',
    this.color = 'blue',
    this.acts = const [],
  });

  final String label, icon, color;

  /// One after the other.
  final List<DeckAct> acts;

  static const maxActs = 50;

  factory DeckButton.read(Object? json) {
    if (json is! Map) throw const DeckRefused(Refusal.notOne);
    final (icon, color) = (json['icon'], json['color']);
    return DeckButton(
      label: _plain(json['label'], _maxName),
      // A later version may have more of them.
      icon: deckIcons.containsKey(icon) ? icon as String : 'bolt',
      color: deckColors.containsKey(color) ? color as String : 'blue',
      acts: _list(json['acts'], maxActs, DeckAct.read),
    );
  }

  Map<String, Object> toJson() => {
    'label': label,
    'icon': icon,
    'color': color,
    'acts': acts,
  };

  DeckButton copy({
    String? label,
    String? icon,
    String? color,
    List<DeckAct>? acts,
  }) => DeckButton(
    label: label ?? this.label,
    icon: icon ?? this.icon,
    color: color ?? this.color,
    acts: acts ?? this.acts,
  );

  Set<Permission> get needs => {for (final act in acts) ...act.needs};

  /// Takes a while, so it can be stopped, and does not start again meanwhile.
  bool get isLong =>
      acts.any((act) => act.kind == Do.wait || act.kind == Do.script);
}

@immutable
class DeckPage {
  const DeckPage({
    required this.name,
    this.program = '',
    this.buttons = const [],
  });

  /// Buttons find it by this, so no other page has it.
  final String name;

  /// Comes up while this program is in front. Empty for none.
  final String program;
  final List<DeckButton> buttons;

  static const maxButtons = 100;

  factory DeckPage.read(Object? json) {
    if (json is! Map) throw const DeckRefused(Refusal.notOne);
    final name = _plain(json['name'], _maxName);
    if (name.isEmpty) throw const DeckRefused(Refusal.notOne);
    return DeckPage(
      name: name,
      program: _plain(json['program'] ?? '', 200),
      buttons: _list(json['buttons'], maxButtons, DeckButton.read),
    );
  }

  Map<String, Object> toJson() => {
    'name': name,
    if (program.isNotEmpty) 'program': program,
    'buttons': buttons,
  };

  DeckPage copy({String? name, String? program, List<DeckButton>? buttons}) =>
      DeckPage(
        name: name ?? this.name,
        program: program ?? this.program,
        buttons: buttons ?? this.buttons,
      );

  bool isFor(String program) => _file(this.program) == _file(program);

  static String _file(String program) {
    final name = program.trim().toLowerCase();
    return name.endsWith('.exe') ? name.substring(0, name.length - 4) : name;
  }
}

@immutable
class MacroDeck {
  const MacroDeck({this.columns = 3, this.rows = 4, required this.pages});

  /// Of the grid that fits on the screen. More buttons are scrolled to.
  final int columns, rows;
  final List<DeckPage> pages;

  static const minColumns = 2, maxColumns = 8, maxRows = 8;
  static const maxPages = 50, maxBytes = 1 << 20;
  static const _format = 'zero-link-deck';

  /// Throws [DeckRefused] unless all of it is right.
  factory MacroDeck.read(String text) {
    if (text.length > maxBytes) throw const DeckRefused(Refusal.tooBig);
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const DeckRefused(Refusal.notOne);
    }
    if (json is! Map || json['format'] != _format) {
      throw const DeckRefused(Refusal.notOne);
    }
    final (columns, rows) = (json['columns'], json['rows']);
    if (columns is! int || rows is! int) {
      throw const DeckRefused(Refusal.notOne);
    }
    final pages = _list(json['pages'], maxPages, DeckPage.read);
    if (pages.isEmpty) throw const DeckRefused(Refusal.notOne);
    final names = <String>{};
    for (final page in pages) {
      if (!names.add(page.name)) {
        throw DeckRefused(Refusal.samePage, page.name);
      }
    }
    return MacroDeck(
      columns: columns.clamp(minColumns, maxColumns),
      rows: rows.clamp(1, maxRows),
      pages: pages,
    );
  }

  String write() => const JsonEncoder.withIndent(' ').convert({
    'format': _format,
    'columns': columns,
    'rows': rows,
    'pages': pages,
  });

  MacroDeck copy({int? columns, int? rows, List<DeckPage>? pages}) => MacroDeck(
    columns: columns ?? this.columns,
    rows: rows ?? this.rows,
    pages: pages ?? this.pages,
  );

  /// Buttons that go to the page [at] follow its new name.
  MacroDeck withPage(int at, DeckPage page) {
    final was = pages[at].name;
    final next = [...pages]..[at] = page;
    if (was == page.name) return copy(pages: next);
    DeckAct follow(DeckAct act) => act.kind == Do.page && act.value == was
        ? DeckAct(Do.page, page.name)
        : act;
    return copy(
      pages: [
        for (final page in next)
          page.copy(
            buttons: [
              for (final button in page.buttons)
                button.copy(acts: [...button.acts.map(follow)]),
            ],
          ),
      ],
    );
  }

  /// A name like [name] that no page has yet.
  String freeName(String name) {
    final taken = {for (final page in pages) page.name};
    var free = name;
    for (var n = 2; taken.contains(free); n++) {
      free = '$name $n';
    }
    return free;
  }

  /// The pages of [other] after these, with other names where they are taken.
  MacroDeck adding(MacroDeck other) {
    var added = other;
    for (final (at, page) in other.pages.indexed) {
      if (pages.any((p) => p.name == page.name)) {
        final all = copy(pages: [...pages, ...added.pages]);
        final name = all.freeName(page.name);
        added = added.withPage(at, added.pages[at].copy(name: name));
      }
    }
    if (pages.length + added.pages.length > maxPages) {
      throw const DeckRefused(Refusal.tooBig);
    }
    return copy(pages: [...pages, ...added.pages]);
  }
}

final deckStore = DeckStore();

/// The deck of this device.
class DeckStore extends ChangeNotifier {
  static const _file = 'deck.json';

  String? _dir;

  /// Null until the user changes something of what the app starts with.
  MacroDeck? deck;

  void load(String dir) {
    _dir = dir;
    deck = null;
    final file = File('$dir/$_file');
    try {
      if (file.existsSync()) deck = MacroDeck.read(file.readAsStringSync());
    } catch (_) {
      // Perhaps of a later version, so it is kept.
      try {
        file.renameSync('${file.path}.broken');
      } on FileSystemException {
        // The next change writes over it.
      }
    }
    notifyListeners();
  }

  /// Throws, and changes nothing, when it cannot be saved or would be refused the next time.
  void save(MacroDeck next) {
    final text = next.write();
    final saved = MacroDeck.read(text);
    File('$_dir/$_file.new')
      ..writeAsStringSync(text, flush: true)
      ..renameSync('$_dir/$_file');
    deck = saved;
    notifyListeners();
  }
}
