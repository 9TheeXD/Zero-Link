import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../src/rust/api/hid.dart';
import '../widgets.dart';
import 'remote_screen.dart';

/// Whether this copy of the iOS app still has the part that shows the screen.
Future<bool?> sharesScreen() =>
    const MethodChannel('zero_link/screen').invokeMethod<bool>('shares');

/// Below the switch that shows this screen, when the tool that installed the app left out the part
/// that does it.
class ExtensionMissing extends StatelessWidget {
  const ExtensionMissing({super.key});

  static final _shares = sharesScreen();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _shares,
    builder: (context, shares) => shares.data == false
        ? Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: ErrorLine(L10n.of(context).iosExtensionMissing),
          )
        : const SizedBox.shrink(),
  );
}

/// Pairs this device with an iPhone or iPad, which no app can control in another way.
class BluetoothSetup extends StatefulWidget {
  const BluetoothSetup(this.screen, {super.key});

  final RemoteScreen screen;

  @override
  State<BluetoothSetup> createState() => _BluetoothSetupState();
}

class _BluetoothSetupState extends State<BluetoothSetup> {
  @override
  void initState() {
    super.initState();
    if (widget.screen.bluetooth case null || HidEvent_Failed()) _start();
  }

  // The page behind listens too, and is being built now.
  void _start() => WidgetsBinding.instance.addPostFrameCallback(
    (_) => widget.screen.startBluetooth(),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.screen,
    builder: (context, _) {
      final l10n = L10n.of(context);
      final text = Theme.of(context).textTheme;
      final name = widget.screen.peer.name;
      final now = widget.screen.bluetooth;
      final steps = switch (now) {
        HidEvent_Waiting(name: final own) => [
          l10n.iphonePair(name, own),
          l10n.iphoneZoom,
          l10n.iphonePointer(l10n.iphoneAsMouse),
          l10n.iphoneAgain(own),
        ],
        HidEvent_Connected() => [
          l10n.iphoneZoom,
          l10n.iphonePointer(l10n.iphoneAsMouse),
        ],
        _ => const <String>[],
      };
      final line = switch (now) {
        null => l10n.iphoneStarting,
        HidEvent_Waiting() => l10n.iphoneWaiting(name),
        HidEvent_Asks(code: null) => l10n.iphoneAsksPlain(name),
        HidEvent_Asks() => l10n.iphoneAsks(name),
        HidEvent_Connected(name: final device) => l10n.iphoneConnected(
          device.isEmpty ? name : device,
        ),
        HidEvent_Failed(:final why) => switch (why) {
          HidTrouble.off => l10n.iphoneOff,
          HidTrouble.refused => l10n.iphoneRefused,
          HidTrouble.unsupported => l10n.iphoneUnsupported(name),
          HidTrouble.other => l10n.iphoneFailed,
        },
      };
      return FormKeys(
        // A question is answered with a button: Enter may come from habit.
        child: AlertDialog(
          title: Text(l10n.iphoneControl(name)),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.iphoneWhy, style: text.bodyMedium),
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Text(line, style: text.titleSmall),
                ),
                if (now case HidEvent_Asks(:final code?)) ...[
                  const SizedBox(height: 8),
                  SelectableText(code, style: text.displaySmall),
                ],
                if (now case HidEvent_Failed(:final detail)
                    when detail.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SelectableText(detail, style: text.bodySmall),
                ],
                for (final step in steps) ...[
                  const SizedBox(height: 12),
                  Text(step, style: text.bodyMedium),
                ],
              ],
            ),
          ),
          actions: switch (now) {
            HidEvent_Asks() => [
              TextButton(
                onPressed: () => widget.screen.answerBluetooth(false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => widget.screen.answerBluetooth(true),
                child: Text(l10n.pair),
              ),
            ],
            _ => [
              if (now is HidEvent_Failed)
                TextButton(
                  onPressed: widget.screen.startBluetooth,
                  child: Text(l10n.tryAgain),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.close),
              ),
            ],
          },
        ),
      );
    },
  );
}
