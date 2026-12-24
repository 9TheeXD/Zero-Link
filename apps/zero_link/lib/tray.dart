import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';

import 'l10n/l10n.dart';

/// The icon next to the clock of a computer. While it is there, closing the window only hides it.
class Tray {
  static const _channel = MethodChannel('zero_link/tray');

  List<String>? _told;

  /// Some Linux desktops have no place for the icon, and there closing the window ends the app.
  bool shown = false;

  late VoidCallback onChange;
  late VoidCallback onStopSharing;

  /// Puts the window in front, also from the tray.
  void open() => _channel.invokeMethod<void>('open').ignore();

  Tray() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'stopSharing') return onStopSharing();
      shown = call.arguments == true;
      onChange();
    });
  }

  /// The runner puts the icon up once it knows what its menu says. [viewers] has a line for each
  /// device that sees this screen; the icon says them, and its menu ends that at once.
  void update(L10n l10n, [List<String> viewers = const []]) {
    final told = [
      l10n.open,
      l10n.quit,
      if (viewers.isNotEmpty) ...[l10n.stopSharing, ...viewers],
    ];
    if (listEquals(_told, told)) return;
    _told = told;
    _channel.invokeMethod<void>('show', told).ignore();
  }
}
