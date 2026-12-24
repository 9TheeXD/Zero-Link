import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'android.dart';
import 'app_state.dart';
import 'l10n/l10n.dart';
import 'src/rust/api/checks.dart';
import 'src/rust/api/screen.dart' show ExtraDisplay, ownExtraDisplays;

/// One thing that a feature needs from the system.
class DeviceCheck {
  const DeviceCheck({
    required this.title,
    required this.what,
    required this.look,
    this.fix,
  });

  final String title;

  /// One line: what it is for.
  final String what;

  /// Whether it is there. Null when the system does not say.
  final Future<bool?> Function() look;

  /// What its button says and does: it puts the thing there, or opens the page of the system where its
  /// owner can. Null when this app can do neither.
  final (String, Future<void> Function())? fix;
}

/// Everything that this device's system has to bring. A feature adds what it needs here.
List<DeviceCheck> deviceChecks(AppState state, L10n l10n) => [
  if (state.firewall case final firewall?)
    DeviceCheck(
      title: l10n.checkFirewall,
      what: l10n.checkFirewallWhat,
      look: firewall.isAllowed,
      fix: (l10n.firewallAllow, state.allowFirewall),
    ),
  if (state.extraDisplay case final driver?)
    DeviceCheck(
      title: l10n.extraDisplay,
      what: l10n.checkExtraWhat,
      look: () async =>
          (await ownExtraDisplays()).extra != ExtraDisplay.notInstalled,
      fix: (l10n.checkInstall, driver.install),
    ),
  ...switch (defaultTargetPlatform) {
    TargetPlatform.linux => _linux(l10n, Platform.environment),
    TargetPlatform.android => _android(l10n),
    TargetPlatform.iOS => _ios(state, l10n),
    _ => const [],
  },
];

List<DeviceCheck> _linux(L10n l10n, Map<String, String> environment) {
  /// Installs [packages] of Arch, or names them elsewhere.
  DeviceCheck packaged(
    String title,
    String what,
    LinuxNeed need,
    List<String> packages, [
    Future<void> Function()? after,
  ]) {
    final arch = File('/usr/bin/pacman').existsSync();
    return DeviceCheck(
      title: title,
      what: arch ? what : l10n.checkPackages(what, packages.join(', ')),
      look: () => linuxHas(need: need),
      fix: !arch
          ? null
          : (
              l10n.checkInstall,
              () async {
                await _asRoot([
                  'pacman',
                  '-S',
                  '--needed',
                  '--noconfirm',
                  ...packages,
                ]);
                await after?.call();
              },
            ),
    );
  }

  return [
    if (environment['WAYLAND_DISPLAY'] == null)
      DeviceCheck(
        title: l10n.checkScreen,
        what: l10n.checkScreenWayland,
        look: () async => false,
      )
    else
      packaged(
        l10n.checkScreen,
        l10n.checkScreenWhat,
        LinuxNeed.screen,
        [
          'gst-plugin-pipewire',
          'xdg-desktop-portal',
          portalFor(environment['XDG_CURRENT_DESKTOP'] ?? ''),
        ],
        // It looks for what can do the work only when it starts.
        () => Process.run('systemctl', [
          '--user',
          'try-restart',
          'xdg-desktop-portal.service',
        ]),
      ),
    DeviceCheck(
      title: l10n.checkControl,
      what: l10n.checkInputWhat,
      look: () => linuxHas(need: LinuxNeed.input),
      fix: (l10n.firewallAllow, () => _asRoot(['sh', '-c', allowInput])),
    ),
    packaged(l10n.checkCodecs, l10n.checkCodecsWhat, LinuxNeed.codecs, const [
      'gst-plugins-bad',
      'gst-plugin-va',
      'gst-libav',
    ]),
    packaged(
      l10n.checkSecrets,
      l10n.checkSecretsWhat,
      LinuxNeed.secrets,
      const ['gnome-keyring'],
    ),
  ];
}

/// The package that shares the screen of [desktop].
String portalFor(String desktop) => switch (desktop.toLowerCase()) {
  final d when d.contains('kde') => 'xdg-desktop-portal-kde',
  final d when d.contains('gnome') => 'xdg-desktop-portal-gnome',
  final d when d.contains('hyprland') => 'xdg-desktop-portal-hyprland',
  _ => 'xdg-desktop-portal-wlr',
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

const _system = MethodChannel('zero_link/checks');

/// What the runner of a phone looks up and opens under this [name].
DeviceCheck _phone(L10n l10n, String title, String what, String name) =>
    DeviceCheck(
      title: title,
      what: what,
      look: () => _system.invokeMethod<bool>('has', name),
      fix: (l10n.checkOpen, () => _system.invokeMethod<void>('fix', name)),
    );

List<DeviceCheck> _android(L10n l10n) => [
  _phone(l10n, l10n.checkNotices, l10n.checkNoticesWhat, 'notifications'),
  _phone(l10n, l10n.checkBattery, l10n.checkBatteryWhat, 'battery'),
  if (controllable)
    DeviceCheck(
      title: l10n.checkControl,
      what: l10n.checkServiceWhat,
      look: AndroidSharing.canControl,
      fix: (l10n.checkOpen, AndroidSharing.openControlSettings),
    ),
  _phone(l10n, l10n.checkSound, l10n.checkSoundWhat, 'sound'),
  _phone(l10n, l10n.checkCamera, l10n.checkCameraWhat, 'camera'),
];

List<DeviceCheck> _ios(AppState state, L10n l10n) => [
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
];
