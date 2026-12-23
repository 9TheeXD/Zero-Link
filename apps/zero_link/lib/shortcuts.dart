import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the app does on a key of its own. The first ones belong to the window, the others to the
/// terminal that has the keyboard.
enum AppKey {
  palette,
  newTab,
  closeTab,
  nextTab,
  previousTab,
  split,
  savedCommands,
  copy,
  paste,
  selectAll,
  larger,
  smaller,
  acceptSuggestion,
  nextSuggestion;

  bool get inTerminal => index >= copy.index;
}

bool get isApple =>
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// They do nothing alone.
final modifierKeys = {
  LogicalKeyboardKey.controlLeft,
  LogicalKeyboardKey.controlRight,
  LogicalKeyboardKey.shiftLeft,
  LogicalKeyboardKey.shiftRight,
  LogicalKeyboardKey.altLeft,
  LogicalKeyboardKey.altRight,
  LogicalKeyboardKey.metaLeft,
  LogicalKeyboardKey.metaRight,
  LogicalKeyboardKey.capsLock,
  LogicalKeyboardKey.fn,
};

/// A key with what is held.
@immutable
class KeyCombo {
  const KeyCombo(
    this.key, {
    this.control = false,
    this.alt = false,
    this.shift = false,
    this.meta = false,
  });

  /// The key of [event] with what is held now.
  factory KeyCombo.of(KeyEvent event) {
    final held = HardwareKeyboard.instance;
    return KeyCombo(
      event.logicalKey,
      control: held.isControlPressed,
      alt: held.isAltPressed,
      shift: held.isShiftPressed,
      meta: held.isMetaPressed,
    );
  }

  final LogicalKeyboardKey key;
  final bool control, alt, shift, meta;

  static KeyCombo? read(Object? json) {
    if (json is! Map || json['key'] is! int) return null;
    final key = LogicalKeyboardKey.findKeyByKeyId(json['key'] as int);
    if (key == null) return null;
    final combo = KeyCombo(
      key,
      control: json['control'] == true,
      alt: json['alt'] == true,
      shift: json['shift'] == true,
      meta: json['meta'] == true,
    );
    return combo.isUsable ? combo : null;
  }

  Map<String, Object> toJson() => {
    'key': key.keyId,
    'control': control,
    'alt': alt,
    'shift': shift,
    'meta': meta,
  };

  bool get _isFunctionKey => RegExp(r'^F\d+$').hasMatch(key.keyLabel);

  /// Without something held it would be a key that writes.
  bool get isUsable => control || alt || meta || _isFunctionKey;

  /// Programs in a terminal listen for these.
  bool get isForPrograms =>
      isUsable &&
      !meta &&
      !(control && shift) &&
      !(control && key == LogicalKeyboardKey.tab);

  String get label => [
    if (control) isApple ? '⌃' : 'Ctrl',
    if (alt) isApple ? '⌥' : 'Alt',
    if (shift) isApple ? '⇧' : 'Shift',
    if (meta) isApple ? '⌘' : 'Win',
    key == LogicalKeyboardKey.space ? 'Space' : key.keyLabel,
  ].join(isApple ? '' : ' ');

  @override
  bool operator ==(Object other) =>
      other is KeyCombo &&
      other.key == key &&
      other.control == control &&
      other.alt == alt &&
      other.shift == shift &&
      other.meta == meta;

  @override
  int get hashCode => Object.hash(key, control, alt, shift, meta);
}

Map<AppKey, KeyCombo> get defaultShortcuts {
  KeyCombo app(LogicalKeyboardKey key) => isApple
      ? KeyCombo(key, meta: true)
      : KeyCombo(key, control: true, shift: true);
  return {
    AppKey.palette: app(LogicalKeyboardKey.keyK),
    AppKey.newTab: app(LogicalKeyboardKey.keyT),
    AppKey.closeTab: app(LogicalKeyboardKey.keyW),
    AppKey.nextTab: const KeyCombo(LogicalKeyboardKey.tab, control: true),
    AppKey.previousTab: const KeyCombo(
      LogicalKeyboardKey.tab,
      control: true,
      shift: true,
    ),
    AppKey.split: app(LogicalKeyboardKey.keyD),
    AppKey.savedCommands: app(LogicalKeyboardKey.keyS),
    AppKey.copy: app(LogicalKeyboardKey.keyC),
    AppKey.paste: app(LogicalKeyboardKey.keyV),
    // Not Ctrl+A alone: shells go to the start of the line with it, and screen waits for it.
    AppKey.selectAll: app(LogicalKeyboardKey.keyA),
    AppKey.larger: app(LogicalKeyboardKey.pageUp),
    AppKey.smaller: app(LogicalKeyboardKey.pageDown),
    AppKey.acceptSuggestion: app(LogicalKeyboardKey.space),
    AppKey.nextSuggestion: app(LogicalKeyboardKey.arrowRight),
  };
}
