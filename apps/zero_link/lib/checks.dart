import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import 'android.dart';
import 'app_state.dart';
import 'guard.dart';
import 'l10n/l10n.dart';
import 'outside.dart';
import 'screen/iphone.dart' show sharesScreen;
import 'screen/controllers.dart' show controllerDriverPage;
import 'src/rust/api/camera.dart' show cameraOutlets;
import 'src/rust/api/checks.dart';
import 'src/rust/api/guard.dart';
import 'src/rust/api/link.dart' show OutsideState;
import 'src/rust/api/screen.dart'
    show ExtraDisplay, hasControllerDriver, ownExtraDisplays;

/// One thing that a feature needs from the system.
class DeviceCheck {
  const DeviceCheck({
    required this.title,
    required this.what,
    required this.look,
    this.hint,
    this.fix,
  });

  /// Of a feature that is in this app but needs [missing], which its owner installs from the
  /// official [page]. [why] says in one line why this app does not bring it.
  DeviceCheck.ownerInstalls(
    L10n l10n, {
    required this.title,
    required this.what,
    required String missing,
    required String why,
    required Uri page,
    required this.look,
  }) : hint = '${l10n.checkNeeds(missing)}\n$why',
       fix = (l10n.checkPage, () => _openPage(l10n, page));

  final String title;

  /// One line: what it is for.
  final String what;

  /// Whether it is there. Null when the system does not say.
  final Future<bool?> Function() look;

  /// What its owner can do while it is not there.
  final String? hint;

  /// What its button says and does: it puts the thing there, or opens the page of the system where its
  /// owner can. Null when this app can do neither.
  final (String, Future<void> Function())? fix;
}

/// Everything that this device's system has to bring. A feature adds what it needs here.
List<DeviceCheck> deviceChecks(
  AppState state,
  L10n l10n,
  BuildContext context,
) => [
  if (state.firewall case final firewall?)
    DeviceCheck(
      title: l10n.checkFirewall,
      what: l10n.checkFirewallWhat,
      look: firewall.isAllowed,
      fix: (l10n.firewallAllow, state.allowFirewall),
    ),
  if (state.outside)
    DeviceCheck(
      title: l10n.outsideTitle,
      what: l10n.checkOutsideWhat,
      look: () async => switch (state.outsideState) {
        _ when state.outsideFirewallDiffers => false,
        OutsideState.open => true,
        OutsideState.looking || OutsideState.onlyIpv6 => null,
        _ => false,
      },
      hint: state.outsideFirewallDiffers
          ? l10n.outsideFirewall
          : outsideLine(l10n, state.outsideState),
      fix: state.outsideFirewallDiffers
          ? (l10n.outsideFirewallFix, state.fixOutsideFirewall)
          : null,
    ),
  if (state.extraDisplay case final driver?) ...[
    DeviceCheck(
      title: l10n.extraDisplay,
      what: l10n.checkExtraWhat,
      look: () async =>
          (await ownExtraDisplays(add: false)).extra !=
          ExtraDisplay.notInstalled,
      fix: (l10n.checkInstall, driver.install),
    ),
    DeviceCheck(
      title: l10n.guardTitle,
      what: l10n.guardWhat,
      look: () async => (await guardState()).installed,
      fix: (l10n.guardOn, () => turnOnGuard(state, l10n)),
    ),
  ],
  ...switch (defaultTargetPlatform) {
    TargetPlatform.windows => [
      DeviceCheck.ownerInstalls(
        l10n,
        title: l10n.controllerCheck,
        what: l10n.controllerDriverWhat,
        missing: 'ViGEmBus',
        why: l10n.controllerDriverWhy,
        page: controllerDriverPage!,
        look: hasControllerDriver,
      ),
      DeviceCheck.ownerInstalls(
        l10n,
        title: l10n.checkHevc,
        what: l10n.checkHevcWhat,
        missing: 'HEVC Video Extensions',
        why: l10n.checkHevcWhy,
        page: Uri.parse('https://apps.microsoft.com/detail/9NMZLZ57R3T7'),
        look: hasHevcExtension,
      ),
      DeviceCheck(
        title: l10n.checkPhoneCamera,
        what: l10n.checkPhoneCameraWindows,
        look: () async => (await cameraOutlets()).camera,
      ),
      DeviceCheck.ownerInstalls(
        l10n,
        title: l10n.checkCable,
        what: l10n.checkCableWhat,
        missing: 'VB-CABLE',
        why: l10n.checkCableWhy,
        page: Uri.parse('https://vb-audio.com/Cable/'),
        look: () async => (await cameraOutlets()).microphone,
      ),
    ],
    TargetPlatform.linux => _linux(l10n, Platform.environment),
    TargetPlatform.android => _android(l10n, context),
    TargetPlatform.iOS => _ios(state, l10n),
    _ => const [],
  },
];

List<DeviceCheck> _linux(L10n l10n, Map<String, String> environment) {
  final desktop = environment['XDG_CURRENT_DESKTOP'] ?? '';
  final (portal, keyring) = partsOf(desktop);
  DeviceCheck packaged(
    String title,
    String what,
    LinuxNeed need,
    List<String> packages,
    String page,
  ) => DeviceCheck.ownerInstalls(
    l10n,
    title: title,
    what: what,
    missing: packages.join(', '),
    why: l10n.checkSystemBrings,
    page: Uri.parse(page),
    look: () => linuxHas(need: need),
  );

  return [
    if (environment['WAYLAND_DISPLAY'] == null)
      DeviceCheck(
        title: l10n.checkScreen,
        what: l10n.checkScreenWayland,
        look: () async => false,
      )
    else
      packaged(l10n.checkScreen, l10n.checkScreenWhat, LinuxNeed.screen, [
        'gst-plugin-pipewire',
        'xdg-desktop-portal',
        portal,
      ], 'https://flatpak.github.io/xdg-desktop-portal/'),
    DeviceCheck(
      title: l10n.checkControl,
      what: l10n.checkInputWhat,
      look: () => linuxHas(need: LinuxNeed.input),
      fix: (l10n.firewallAllow, () => _asRoot(['sh', '-c', allowInput])),
    ),
    packaged(
      l10n.checkCodecs,
      l10n.checkCodecsWhat,
      LinuxNeed.codecs,
      const ['gst-plugins-bad', 'gst-plugin-va', 'gst-libav'],
      'https://gstreamer.freedesktop.org/documentation/installing/on-linux.html',
    ),
    packaged(
      l10n.checkSecrets,
      l10n.checkSecretsWhat,
      LinuxNeed.secrets,
      [keyring],
      keyring == 'kwallet'
          ? 'https://invent.kde.org/frameworks/kwallet'
          : 'https://gitlab.gnome.org/GNOME/gnome-keyring',
    ),
    packaged(l10n.mediaTitle, l10n.mediaWhat, LinuxNeed.volumes, const [
      'libpulse',
    ], 'https://www.freedesktop.org/wiki/Software/PulseAudio/'),
    packaged(
      l10n.checkIphone,
      l10n.checkIphoneWhat,
      LinuxNeed.bluetooth,
      const ['bluez'],
      'https://www.bluez.org/',
    ),
    packaged(l10n.deckOpen, l10n.checkDeckWhat, LinuxNeed.open, const [
      'xdg-utils',
    ], 'https://www.freedesktop.org/wiki/Software/xdg-utils/'),
    DeviceCheck.ownerInstalls(
      l10n,
      title: l10n.checkPhoneCamera,
      what: l10n.checkPhoneCameraWhat,
      missing: 'gst-plugin-pipewire, wireplumber',
      why: l10n.checkSystemBrings,
      page: Uri.parse('https://pipewire.org/'),
      look: () async => (await cameraOutlets()).camera,
    ),
    DeviceCheck.ownerInstalls(
      l10n,
      title: l10n.checkLoopback,
      what: l10n.checkLoopbackWhat,
      missing: 'v4l2loopback',
      why: l10n.checkLoopbackWhy,
      page: Uri.parse('https://github.com/v4l2loopback/v4l2loopback'),
      look: () async => (await cameraOutlets()).loopback,
    ),
  ];
}

/// The packages, as Arch names them, that share the screen of [desktop] and keep its secrets.
(String portal, String keyring) partsOf(String desktop) =>
    switch (desktop.toLowerCase()) {
      final d when d.contains('kde') => ('xdg-desktop-portal-kde', 'kwallet'),
      final d when d.contains('gnome') => (
        'xdg-desktop-portal-gnome',
        'gnome-keyring',
      ),
      final d when d.contains('hyprland') => (
        'xdg-desktop-portal-hyprland',
        'gnome-keyring',
      ),
      _ => ('xdg-desktop-portal-wlr', 'gnome-keyring'),
    };

/// The rule that the Arch package brings.
const inputRule =
    'KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", '
    'OPTIONS+="static_node=uinput"';

/// Lets the person at this PC, and so the app, use uinput, now and after a restart.
const allowInput =
    '''
set -e
echo '$inputRule' > /etc/udev/rules.d/70-zero-link-uinput.rules
echo uinput > /etc/modules-load.d/zero-link.conf
modprobe uinput
udevadm control --reload
udevadm trigger --settle /sys/devices/virtual/misc/uinput
''';

/// The desktop asks for the password. Closing that question changes nothing.
Future<void> _asRoot(List<String> command) async {
  final done = await Process.run('pkexec', command);
  if (done.exitCode == 0 || done.exitCode == 126) return;
  // It names the command, for whoever wants to run it in a terminal.
  throw ProcessException('pkexec', command, '${done.stderr}', done.exitCode);
}

Future<void> _openPage(L10n l10n, Uri page) async {
  final opened = await launchUrl(
    page,
    mode: LaunchMode.externalApplication,
  ).catchError((_) => false);
  if (!opened) throw l10n.openFailed;
}

const _system = MethodChannel('zero_link/checks');

/// What the runner of a phone looks up and opens under this [name].
DeviceCheck _phone(
  L10n l10n,
  String title,
  String what,
  String name, {
  String? hint,
}) => DeviceCheck(
  title: title,
  what: what,
  hint: hint,
  look: () => _system.invokeMethod<bool>('has', name),
  fix: (l10n.checkOpen, () => _system.invokeMethod<void>('fix', name)),
);

List<DeviceCheck> _android(L10n l10n, BuildContext context) => [
  _phone(l10n, l10n.checkNotices, l10n.checkNoticesWhat, 'notifications'),
  _phone(
    l10n,
    l10n.checkBattery,
    l10n.checkBatteryWhat,
    'battery',
    hint: l10n.checkBatteryHow,
  ),
  if (hasService && controllable)
    DeviceCheck(
      title: l10n.checkControl,
      what: l10n.checkServiceWhat,
      look: AndroidSharing.canControl,
      fix: (l10n.checkOpen, () => agreeToControl(context)),
    )
  else
    DeviceCheck(
      title: l10n.checkControl,
      what: l10n.shellWhat,
      look: AndroidSharing.canControl,
      fix: (l10n.shellSetUp, () => showShellSteps(context)),
    ),
  if (readsNotices)
    DeviceCheck(
      title: l10n.checkReadNotices,
      what: l10n.checkReadNoticesWhat,
      look: AndroidSharing.canReadNotices,
      fix: (l10n.checkOpen, () => agreeToNotices(context)),
    ),
  _phone(l10n, l10n.checkSound, l10n.checkSoundWhat, 'sound'),
  _phone(l10n, l10n.checkCamera, l10n.checkCameraWhat, 'camera'),
];

List<DeviceCheck> _ios(AppState state, L10n l10n) => [
  DeviceCheck(
    title: l10n.checkScreen,
    what: l10n.checkExtensionWhat,
    look: sharesScreen,
    hint: l10n.iosExtensionMissing,
  ),
  DeviceCheck(
    title: l10n.checkLocal,
    what: l10n.checkLocalWhat,
    // iOS never says, but a link proves it.
    look: () async =>
        state.peers.any((peer) => peer.status == PeerStatus.connected)
        ? true
        : null,
    fix: (l10n.checkOpen, () => _system.invokeMethod<void>('fix', 'network')),
  ),
  _phone(l10n, l10n.checkNotices, l10n.checkNoticesWhat, 'notifications'),
  _phone(l10n, l10n.checkCamera, l10n.checkCameraWhat, 'camera'),
  _phone(l10n, l10n.checkMicrophone, l10n.checkMicrophoneWhat, 'microphone'),
];
