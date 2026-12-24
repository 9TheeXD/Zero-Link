import 'package:flutter/services.dart';

import 'l10n/l10n.dart';

/// The icon next to the clock of a computer. While it is there, closing the window only hides it.
class Tray {
  static const _channel = MethodChannel('zero_link/tray');

  (String, String)? _told;

  /// Some Linux desktops have no place for the icon, and there closing the window ends the app.
  bool shown = false;

  set onChange(VoidCallback changed) =>
      _channel.setMethodCallHandler((call) async {
        shown = call.arguments == true;
        changed();
      });

  /// Puts the window in front, also from the tray.
  void open() => _channel.invokeMethod<void>('open').ignore();

  /// The runner puts the icon up once it knows what its menu says.
  void update(L10n l10n) {
    final told = (l10n.open, l10n.quit);
    if (_told == told) return;
    _told = told;
    _channel.invokeMethod<void>('show', [told.$1, told.$2]).ignore();
  }
}
