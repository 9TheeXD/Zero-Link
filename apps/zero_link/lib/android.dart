import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/l10n.dart';

/// Whether this is the APK that other devices can control. The usual one leaves that out, as Google
/// Play Protect stops people from installing an app that can do it.
bool controllable = const bool.fromEnvironment(
  'CONTROLLABLE',
); // tests change it

/// What Android itself has to allow before other devices can use this one.
abstract final class AndroidSharing {
  static const _channel = MethodChannel('zero_link/sharing');

  static Future<bool> canControl() async =>
      await _channel.invokeMethod<bool>('canControl') ?? false;

  /// Whether the switch for control may be locked, as this app is from outside a store.
  static Future<bool> isRestricted() async =>
      await _channel.invokeMethod<bool>('isRestricted') ?? false;

  /// Fails with the code `secret` for what a password manager put there.
  static Future<String?> readClipboard() =>
      _channel.invokeMethod<String>('readClipboard');

  /// What another app shared to this one: `files`, `other`, or null for nothing.
  static Future<String?> shared() => _channel.invokeMethod<String>('shared');

  /// Copies of those files. Takes as long as copying does.
  static Future<List<String>> takeShared() async =>
      await _channel.invokeListMethod<String>('takeShared') ?? [];

  /// When there is something new for [shared].
  static set onShared(VoidCallback? shared) => _channel.setMethodCallHandler(
    shared == null ? null : (_) async => shared(),
  );

  static Future<void> openControlSettings() =>
      _channel.invokeMethod<void>('openControlSettings');
  static Future<void> openAppInfo() =>
      _channel.invokeMethod<void>('openAppInfo');
}

/// Below the control switch until Android lets this app tap and type.
class ControlSetup extends StatefulWidget {
  const ControlSetup({super.key});

  @override
  State<ControlSetup> createState() => _ControlSetupState();
}

class _ControlSetupState extends State<ControlSetup> {
  late final _lifecycle = AppLifecycleListener(onResume: _look);
  bool _done = true, _restricted = false;

  @override
  void initState() {
    super.initState();
    _lifecycle;
    _look();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final done = await AndroidSharing.canControl();
    final restricted = await AndroidSharing.isRestricted();
    if (!mounted) return;
    setState(() {
      _done = done;
      _restricted = restricted;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return const SizedBox.shrink();
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    if (!controllable) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Text(l10n.controlNotInThisApp, style: text.bodyMedium),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.controlSetupTitle, style: text.titleSmall),
          const SizedBox(height: 4),
          Text(l10n.controlSetupWhat, style: text.bodyMedium),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: AndroidSharing.openControlSettings,
            child: Text(l10n.controlSetupOpen),
          ),
          if (_restricted) ...[
            const SizedBox(height: 12),
            Text(l10n.controlRestricted, style: text.bodyMedium),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: AndroidSharing.openAppInfo,
              child: Text(l10n.openAppInfo),
            ),
          ],
        ],
      ),
    );
  }
}
