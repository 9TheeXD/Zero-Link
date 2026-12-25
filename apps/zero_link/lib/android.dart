import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/l10n.dart';
import 'widgets.dart';

// The three builds for Android differ in these flags, which `build.gradle.kts` reads, too. Tests change
// them. With a constant before it, the compiler leaves out what a build does not have, and
// `tools/android-check.sh` looks whether it did.
const _tests = !bool.fromEnvironment('dart.vm.product');
const hasService = bool.fromEnvironment('CONTROLLABLE') || _tests;
const hasGitHub = !bool.fromEnvironment('PLAY') || _tests;

/// Whether this is the APK with an accessibility service, which other devices control without Shizuku.
/// Google Play Protect stops people from installing such an app from a browser or a file manager.
bool controllable = const bool.fromEnvironment('CONTROLLABLE');

/// Whether this one can read notifications. Play Protect stops people there, too.
bool readsNotices = const bool.fromEnvironment('NOTICES');

/// Whether this is the one from Google Play, which updates it, allows no app to do so itself, and wants
/// no way to other places that have it.
bool fromPlay = const bool.fromEnvironment('PLAY');

/// What is between this app and the rights of Android's shell, which the app Shizuku lends. By the names
/// that `ShellAccess.kt` gives.
enum ShellState { missing, stopped, unasked, ready }

/// [codes] is the one that gets one-time codes, on an Android that does not hide them.
typedef NoticeApp = ({String id, String name, bool on, bool codes});

/// What Android itself has to allow before other devices can use this one.
abstract final class AndroidSharing {
  static const _channel = MethodChannel('zero_link/sharing');

  static Future<bool> canControl() async =>
      await _channel.invokeMethod<bool>('canControl') ?? false;

  /// Whether the switch for control may be locked, as this app is from outside a store.
  static Future<bool> isRestricted() async =>
      !fromPlay && await _channel.invokeMethod<bool>('isRestricted') == true;

  /// A text, a PNG as [Uint8List], or null for neither. Fails with the code `secret` for what a
  /// password manager put there, and `large` for a picture that is too large to send.
  static Future<Object?> readClipboard() =>
      _channel.invokeMethod<Object>('readClipboard');

  /// Text of another device, marked as such, so that it does not go back.
  static Future<void> writeText(String text) =>
      _channel.invokeMethod<void>('writeText', text);

  /// Whether what is copied here goes to Rust, which sends it.
  static Future<void> watchClipboard(bool on) =>
      _channel.invokeMethod<void>('watchClipboard', on);

  /// Whether that hears of copies in every app. Otherwise it does once this one is opened.
  static Future<bool> hearsClipboard() async =>
      await _channel.invokeMethod<bool>('hearsClipboard') ?? false;

  static Future<bool> canReadNotices() async =>
      await _channel.invokeMethod<bool>('canReadNotices') ?? false;
  static Future<void> openNoticeSettings() =>
      _channel.invokeMethod<void>('openNoticeSettings');

  /// Whose notifications may leave this device.
  static Future<List<NoticeApp>> noticeApps() async => [
    for (final app
        in await _channel.invokeListMethod<Map<Object?, Object?>>(
              'noticeApps',
            ) ??
            const [])
      (
        id: app['id']! as String,
        name: app['name']! as String,
        on: app['on']! as bool,
        codes: app['codes']! as bool,
      ),
  ];
  static Future<void> chooseNoticeApp(String id, bool on) =>
      _channel.invokeMethod<void>('chooseNoticeApp', {'id': id, 'on': on});

  /// What another app shared to this one: `files`, `other`, or null for nothing.
  static Future<String?> shared() => _channel.invokeMethod<String>('shared');

  /// Copies of those files. Takes as long as copying does.
  static Future<List<String>> takeShared() async =>
      await _channel.invokeListMethod<String>('takeShared') ?? [];

  /// When there is something new for [shared].
  static set onShared(VoidCallback? shared) => _channel.setMethodCallHandler(
    shared == null ? null : (_) async => shared(),
  );

  static Future<ShellState> shellState() async => ShellState.values.byName(
    await _channel.invokeMethod<String>('shellState') ?? 'missing',
  );

  /// Gets or opens Shizuku, or lets it ask whether this app may use it.
  static Future<void> setUpShell() => _channel.invokeMethod<void>('setUpShell');

  /// The page of Android's settings for this [action].
  static Future<void> openSettings(String action) =>
      _channel.invokeMethod<void>('openSettings', action);
  static Future<void> openAppInfo() =>
      _channel.invokeMethod<void>('openAppInfo');
}

/// Opens Android's page for the accessibility service once its owner agreed here.
Future<void> agreeToControl(BuildContext context) async {
  final l10n = L10n.of(context);
  final agreed = await confirmDelete(
    context,
    l10n.controlConsentTitle,
    l10n.controlConsentBody,
    action: l10n.consentAgree,
  );
  if (agreed) {
    await AndroidSharing.openSettings(
      'android.settings.ACCESSIBILITY_SETTINGS',
    );
  }
}

/// How to get and start Shizuku, where there is no switch for control beside it.
Future<void> showShellSteps(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    scrollable: true,
    content: const ControlSetup(),
    actions: [
      TextButton(
        autofocus: true,
        onPressed: () => Navigator.of(context).pop(),
        child: Text(MaterialLocalizations.of(context).closeButtonLabel),
      ),
    ],
  ),
);

/// The same for reading notifications, as Google Play demands.
Future<void> agreeToNotices(BuildContext context) async {
  final l10n = L10n.of(context);
  final agreed = await confirmDelete(
    context,
    l10n.noticesConsentTitle,
    l10n.noticesConsentBody,
    action: l10n.consentAgree,
  );
  if (agreed) await AndroidSharing.openNoticeSettings();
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
  ShellState _shell = ShellState.missing;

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
    final shell = await AndroidSharing.shellState();
    if (!mounted) return;
    setState(() {
      _done = done;
      _restricted = restricted;
      _shell = shell;
    });
  }

  /// The first one is ticked once Shizuku is here.
  Widget _step(BuildContext context, int at, String what) {
    final ThemeData(:textTheme, :colorScheme) = Theme.of(context);
    final done = at == 0 && _shell == ShellState.stopped;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: done
                ? Icon(
                    Icons.check_circle,
                    size: 20,
                    color: colorScheme.primary,
                    semanticLabel: MaterialLocalizations.of(context)
                        .okButtonLabel,
                  )
                : Text('${at + 1}.', style: textTheme.titleSmall),
          ),
          Expanded(child: Text(what, style: textTheme.bodyMedium)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return const SizedBox.shrink();
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.controlSetupTitle, style: text.titleSmall),
          const SizedBox(height: 4),
          if (hasService && controllable) ...[
            Text(l10n.controlSetupWhat, style: text.bodyMedium),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: () => agreeToControl(context),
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
          ] else ...[
            Text(l10n.shellWhat, style: text.bodyMedium),
            const SizedBox(height: 8),
            if (_shell == ShellState.unasked)
              Text(l10n.shellRuns, style: text.bodyMedium)
            else ...[
              for (final (at, step) in [
                l10n.shellStepGet,
                l10n.shellStepDeveloper,
                l10n.shellStepWireless,
                l10n.shellStepPair,
                l10n.shellStepStart,
                l10n.shellStepAllow,
              ].indexed)
                _step(context, at, step),
              for (final note in [
                l10n.shellAgain,
                l10n.shellByComputer,
                l10n.shellMakers,
              ])
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(note, style: text.bodySmall),
                ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: AndroidSharing.setUpShell,
                  child: Text(switch (_shell) {
                    ShellState.missing => l10n.shellGet,
                    ShellState.stopped => l10n.shellOpen,
                    _ => l10n.shellAsk,
                  }),
                ),
                if (_shell != ShellState.unasked)
                  OutlinedButton(
                    onPressed: () => AndroidSharing.openSettings(
                      'android.settings.APPLICATION_DEVELOPMENT_SETTINGS',
                    ),
                    child: Text(l10n.shellDeveloper),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
