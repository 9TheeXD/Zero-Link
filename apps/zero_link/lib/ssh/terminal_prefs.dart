import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart' show TerminalCursorType, TerminalStyle;

import '../shortcuts.dart';
import '../theme.dart' show BlackScheme;
import 'key_pages.dart';
import 'themes.dart';

enum Bell { off, flash, sound, vibrate }

/// The app's own theme, light, dark or black with the app.
const likeApp = 'app';
const ownFont = 'own';

/// Bundled fonts. Thai comes from the first one in all of them.
const terminalFonts = [
  'Zero Link Mono',
  'JetBrains Mono',
  'Fira Code',
  'Cascadia Mono',
  'Space Mono',
];

/// How a terminal looks. Whatever the file holds wrongly is as if it were not set.
class TermLook {
  const TermLook(this._set);

  final Map<String, dynamic> _set;

  String get theme => _text('theme', likeApp);
  String get font => _text('font', terminalFonts.first);
  double get size => _number('size', 14, 8, 32);
  // Two marks above a Thai letter and one below fit this.
  double get height => _number('height', 1.38, 1, 2);
  double get spacing => _number('spacing', 0, -1, 4);
  double get padding => _number('padding', 10, 0, 32);
  int get scrollback => _number('scrollback', 10000, 100, 100000).round();
  bool get blink => _set['blink'] == true;
  Bell get bell => Bell.values.asNameMap()[_set['bell']] ?? Bell.off;
  TerminalCursorType get cursor =>
      TerminalCursorType.values.asNameMap()[_set['cursor']] ??
      TerminalCursorType.block;

  String _text(String key, String or) =>
      _set[key] is String ? _set[key] as String : or;

  double _number(String key, double or, double low, double high) =>
      switch (_set[key]) {
        final num value when value.isFinite =>
          value.clamp(low, high).toDouble(),
        _ => or,
      };
}

TerminalStyle terminalStyle(TermLook look, {double? size}) => _Spaced(
  spacing: look.spacing,
  fontFamily: terminalPrefs.fontFamily(look.font),
  fontFamilyFallback: [
    terminalFonts.first,
    ...const TerminalStyle().fontFamilyFallback,
  ],
  height: look.height,
  fontSize: size ?? look.size,
);

/// The view measures its cells with this style, so they grow with the spacing.
class _Spaced extends TerminalStyle {
  const _Spaced({
    required this.spacing,
    super.fontFamily,
    super.fontFamilyFallback,
    super.height,
    super.fontSize,
  });

  final double spacing;

  @override
  TextStyle toTextStyle({
    Color? color,
    Color? backgroundColor,
    Color? decorationColor,
    bool bold = false,
    bool italic = false,
    bool underline = false,
    bool doubleUnderline = false,
    TextDecorationStyle decorationStyle = TextDecorationStyle.solid,
    bool strikethrough = false,
    bool overline = false,
  }) => super
      .toTextStyle(
        color: color,
        backgroundColor: backgroundColor,
        decorationColor: decorationColor,
        bold: bold,
        italic: italic,
        underline: underline,
        doubleUnderline: doubleUnderline,
        decorationStyle: decorationStyle,
        strikethrough: strikethrough,
        overline: overline,
      )
      .copyWith(letterSpacing: spacing);

  @override
  bool operator ==(Object other) =>
      other is _Spaced && other.spacing == spacing && super == other;

  @override
  int get hashCode => Object.hash(spacing, super.hashCode);
}

final terminalPrefs = TerminalPrefs();

/// How the user wants terminals to look and work, on this device.
class TerminalPrefs extends ChangeNotifier {
  static const _file = 'terminal.json';

  String? _dir;
  Map<String, dynamic> _all = {};
  String? _ownFamily;

  /// Keys this version does not know are kept for the one that wrote them.
  void load(String dir) {
    _dir = dir;
    _all = {};
    _ownFamily = null;
    final file = File('$dir/$_file');
    try {
      if (file.existsSync()) {
        _all = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      }
    } catch (_) {
      try {
        file.renameSync('${file.path}.broken');
      } on FileSystemException {
        // The next change writes over it.
      }
    }
    _loadOwnFont();
    notifyListeners();
  }

  void _set(String key, Object? value, {bool save = true}) {
    value == null ? _all.remove(key) : _all[key] = value;
    notifyListeners();
    if (save) _save();
  }

  void _save() {
    try {
      File('$_dir/$_file.new')
        ..writeAsStringSync(jsonEncode(_all), flush: true)
        ..renameSync('$_dir/$_file');
    } on FileSystemException {
      // Worst case it is chosen again next time.
    }
  }

  Map<String, dynamic> _map(Object? value) =>
      value is Map<String, dynamic> ? value : const {};

  // Looks

  Map<String, dynamic> get _hosts => _map(_all['hosts']);

  bool hasOwnLook(String host) => _map(_hosts[host]).isNotEmpty;

  /// Of the app, or of one [host], which takes over what it does not set itself.
  TermLook look([String? host]) =>
      TermLook({..._map(_all['look']), ..._map(_hosts[host])});

  /// Not saved while a slider still moves.
  void setLook(String? host, String key, Object value, {bool save = true}) {
    final now = {
      ..._map(host == null ? _all['look'] : _hosts[host]),
      key: value,
    };
    host == null
        ? _set('look', now, save: save)
        : _set('hosts', {..._hosts, host: now}, save: save);
  }

  void resetLook(String? host) => host == null
      ? _set('look', null)
      : _set('hosts', {..._hosts}..remove(host));

  // Themes

  Map<String, TermColors> get ownThemes => {
    for (final MapEntry(key: id, :value) in _map(_all['themes']).entries)
      id: ?TermColors.read(
        _map(value)['name'] is String ? _map(value)['name'] as String : id,
        _map(value)['colors'],
      ),
  };

  void saveTheme(String id, TermColors theme) => _set('themes', {
    ..._map(_all['themes']),
    id: {'name': theme.name, 'colors': theme.write()},
  });

  void deleteTheme(String id) =>
      _set('themes', {..._map(_all['themes'])}..remove(id));

  String newThemeId() {
    final random = Random();
    return 'own-${[for (var i = 0; i < 4; i++) random.nextInt(1 << 16).toRadixString(16)].join()}';
  }

  /// A theme that is gone, or of a later version, falls back to the app's own.
  TermColors colors(String theme, ColorScheme app) =>
      themes[theme] ??
      ownThemes[theme] ??
      (app.brightness == Brightness.light
          ? zeroLight
          : app.isBlack
          ? zeroBlack
          : zeroDark);

  // The user's own font

  String? get ownFontName {
    final name = _map(_all['font'])['name'];
    return _ownFamily != null && name is String ? name : null;
  }

  String fontFamily(String font) => switch (font) {
    ownFont => _ownFamily ?? terminalFonts.first,
    _ when terminalFonts.contains(font) => font,
    _ => terminalFonts.first,
  };

  static const maxFontBytes = 20 << 20;

  /// Whether [bytes] is a font this app can load.
  static bool isFont(Uint8List bytes) =>
      bytes.length > 1000 &&
      const {'00010000', '4f54544f', '74727565'}.contains(
        [for (final b in bytes.take(4)) b.toRadixString(16).padLeft(2, '0')]
            .join(),
      );

  Future<void> saveOwnFont(String name, Uint8List bytes) async {
    final old = _map(_all['font'])['file'];
    // A family that is loaded can't be replaced, so each gets a name of its own.
    final file = 'font-${newThemeId()}';
    await File('$_dir/$file').writeAsBytes(bytes, flush: true);
    _set('font', {'name': name, 'file': file});
    if (old is String && _isFontFile(old)) {
      File('$_dir/$old').delete().ignore();
    }
    await _loadOwnFont();
  }

  /// The settings must not lead to a file outside the app's folder.
  bool _isFontFile(String file) =>
      RegExp(r'^font-own-[0-9a-f]+$').hasMatch(file);

  Future<void> _loadOwnFont() async {
    final file = _map(_all['font'])['file'];
    if (file is! String || !_isFontFile(file)) return;
    try {
      final bytes = await File('$_dir/$file').readAsBytes();
      if (!isFont(bytes)) return;
      await (FontLoader(
        file,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      _ownFamily = file;
      notifyListeners();
    } catch (_) {
      // The bundled font is used.
    }
  }

  // Pages of keys

  /// Null while the user has not changed them: the names are in the language of the app.
  List<KeyPage>? get pages {
    final saved = _all['pages'];
    if (saved is! List) return null;
    final pages = [for (final page in saved) ?KeyPage.read(page)];
    return pages.isEmpty ? null : pages;
  }

  void setPages(List<KeyPage>? pages, {bool save = true}) => _set(
    'pages',
    pages == null ? null : [for (final page in pages) page.toJson()],
    save: save,
  );

  // The on-screen keyboard

  double? keyboardHeight({required bool wide}) =>
      switch (_map(_all['keyboard'])[wide ? 'wide' : 'tall']) {
        final num height when height > 0 && height < 2000 => height.toDouble(),
        _ => null,
      };

  void setKeyboardHeight(double height, {required bool wide}) {
    if (keyboardHeight(wide: wide) == height) return;
    _set('keyboard', {
      ..._map(_all['keyboard']),
      wide ? 'wide' : 'tall': height,
    });
  }

  // Suggestions

  bool get suggests => _all['suggest'] != false;
  void setSuggests(bool on) => _set('suggest', on);

  // Shortcuts

  /// A null one was taken away.
  Map<AppKey, KeyCombo?> get shortcuts {
    final changed = _map(_all['shortcuts']);
    return {
      for (final MapEntry(key: action, value: combo)
          in defaultShortcuts.entries)
        action: switch (changed[action.name]) {
          null => combo,
          false => null,
          final value => KeyCombo.read(value) ?? combo,
        },
    };
  }

  void setShortcut(AppKey action, KeyCombo? combo) => _set('shortcuts', {
    ..._map(_all['shortcuts']),
    action.name: combo?.toJson() ?? false,
  });

  void resetShortcuts() => _set('shortcuts', null);

  AppKey? actionFor(KeyEvent event) {
    final pressed = KeyCombo.of(event);
    return shortcuts.entries
        .where((entry) => entry.value == pressed)
        .firstOrNull
        ?.key;
  }
}
