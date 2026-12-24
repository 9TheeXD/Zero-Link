import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show AnyhowException;
import 'package:path_provider/path_provider.dart';

import 'android.dart' show fromPlay, hasGitHub;
import 'background.dart';
import 'camera/cameras.dart';
import 'deck/deck.dart';
import 'extra_display.dart';
import 'firewall.dart';
import 'l10n/l10n.dart';
import 'notices.dart';
import 'screen/input_prefs.dart';
import 'share.dart';
import 'src/rust/api/link.dart' as link;
import 'src/rust/api/screen.dart' show stopViewer, watchViewers;
import 'src/rust/api/share.dart' show callOwner;
import 'src/rust/frb_generated.dart';
import 'ssh/terminal_prefs.dart';
import 'tray.dart';
import 'update_check.dart';

enum PeerStatus { disconnected, connecting, connected }

class Peer {
  Peer(this.fingerprint, this.name);

  final String fingerprint;
  String name;
  link.DeviceOs os = link.DeviceOs.unknown;
  link.DeviceKind kind = link.DeviceKind.unknown;
  PeerStatus status = PeerStatus.disconnected;

  /// Null until the first ping of this connection returns.
  int? rttMicros;

  /// We reached it before, so we may connect to it. Otherwise it connects to us.
  bool dialable = false;

  /// We made the current link. Otherwise it came in through our host.
  bool dialedByUs = false;

  /// What it may do on this device, and what this device may do there.
  link.Grants granted = noGrants, allowed = noGrants;

  /// Its app knows files and clipboard text. Not known while it is not linked.
  bool shares = false;

  /// Which features its app knows, as `PROTOCOL_MINOR`. 0 while it is not linked.
  int minor = 0;

  /// A computer that told how to turn it on.
  bool wakes = false;

  /// How the link goes. Null while there is none.
  link.LinkWay? way;
  String? connectError;
}

const noGrants = link.Grants(
  view: false,
  control: false,
  terminal: false,
  files: false,
  forward: false,
  clipboard: false,
  media: false,
  system: false,
  notices: false,
  camera: false,
);

enum Permission {
  view,
  control,
  terminal,
  files,
  forward,
  clipboard,
  media,
  system,
  notices,
  camera,
}

extension GrantsByPermission on link.Grants {
  bool has(Permission permission) => switch (permission) {
    Permission.view => view,
    Permission.control => control,
    Permission.terminal => terminal,
    Permission.files => files,
    Permission.forward => forward,
    Permission.clipboard => clipboard,
    Permission.media => media,
    Permission.system => system,
    Permission.notices => notices,
    Permission.camera => camera,
  };

  link.Grants set(Permission permission, bool on) => link.Grants(
    view: permission == Permission.view ? on : view,
    control: permission == Permission.control ? on : control,
    terminal: permission == Permission.terminal ? on : terminal,
    files: permission == Permission.files ? on : files,
    forward: permission == Permission.forward ? on : forward,
    clipboard: permission == Permission.clipboard ? on : clipboard,
    media: permission == Permission.media ? on : media,
    system: permission == Permission.system ? on : system,
    notices: permission == Permission.notices ? on : notices,
    camera: permission == Permission.camera ? on : camera,
  );
}

/// A device seen over mDNS. Untrusted: only a hint until TLS proves the fingerprint.
typedef NearbyDevice = ({
  String fingerprint,
  String name,
  link.DeviceOs os,
  link.DeviceKind kind,
  List<String> addresses,
});

/// How a viewed screen arrives here, whichever device it is of.
enum Quality {
  /// The longest side of the picture. Every phone decodes 1920.
  size([1280, 1920, 2560, 3840], 1920),
  fps([30, 60, 90, 120], 60),

  /// In Mbit/s, which the link can bring down.
  picture([5, 15, 40, 80], 15),

  /// The index of a `ViewCodec`.
  codec([0, 1, 2], 0),

  /// In kbit/s.
  sound([64, 128, 256], 128);

  const Quality(this.choices, this.usual);

  final List<int> choices;
  final int usual;
}

enum UpdateStatus { idle, checking, upToDate, failed }

enum FirewallStatus { ok, blocked, asking, allowed, refused }

/// What core-net says when the other device unpaired this one.
const forgottenThere = 'The other device no longer knows this one';

String errorText(Object error) =>
    error is AnyhowException ? error.message : '$error';

/// The one in the QR code, or what its page opens this app with.
bool isPairingLink(String text) {
  final uri = Uri.tryParse(text);
  return uri != null &&
      (uri.scheme == 'zerolink' && uri.host == 'pair' ||
          uri.hasFragment &&
              const {
                'zerolink.yumistack.net/pair/',
                if (hasGitHub)
                  '9theexd.github.io/Zero-Link/pair/', // up to version 0.0.1
              }.contains('${uri.host}${uri.path}'));
}

/// The name of the device that a pairing link claims to be from.
String pairingLinkName(String link) {
  final uri = Uri.parse(link);
  try {
    final values = Uri.splitQueryString(
      uri.hasFragment ? uri.fragment : uri.query,
    );
    return _clean(values['n'] ?? '');
  } catch (_) {
    return '';
  }
}

/// An IP address with a port, which differs from device to device.
bool isAddress(String text) {
  final match = RegExp(r'^(?:\[(.+)\]|([^:]+)):(\d{1,5})$').firstMatch(text);
  if (match == null) return false;
  final port = int.parse(match[3]!);
  final type = match[1] == null
      ? InternetAddressType.IPv4
      : InternetAddressType.IPv6;
  return port > 0 &&
      port <= 65535 &&
      InternetAddress.tryParse(match[1] ?? match[2]!)?.type == type;
}

bool lacksPort(String address) => InternetAddress.tryParse(address) != null;

class AppState extends ChangeNotifier {
  AppState({
    required this.isMobile,
    this.firewall,
    this.permissions = const {},
    this.background,
    this.tray,
    this.extraDisplay,
    this.now = DateTime.now,
  }) {
    background?.onDisconnect = _disconnectAll;
    tray
      ?..onChange = notifyListeners
      ..onStopSharing = stopSharing;
  }

  static const codeLifetime = Duration(minutes: 5);
  static const _service = '_zerolink._udp';
  static const _updates = 'update_check.json';
  static const _settings = 'settings.json';

  /// How long a lost link is looked for while the app is not on the screen.
  static const searchTime = Duration(minutes: 5);

  /// Phones and tablets: mDNS goes through the OS, and only [background] keeps links alive there.
  final bool isMobile;

  /// Null where the system has no firewall we know how to open.
  final Firewall? firewall;

  /// The permissions whose feature is in this build, so a switch never does nothing.
  final Set<Permission> permissions;

  /// Null where links go on by themselves.
  final Background? background;

  /// Null on phones and tablets.
  final Tray? tray;

  /// Null where there cannot be one.
  final ExtraDisplayDriver? extraDisplay;

  final DateTime Function() now;

  late final sharing = Sharing(this);
  late final notices = Notices(this);
  late final cameras = Cameras(this)..addListener(notifyListeners);

  bool ready = false;
  String? startError;
  String deviceName = '';

  link.HostInfo? host;

  /// [digits] is null after too many wrong tries.
  ({String uri, String? digits, DateTime expires})? pairingCode;
  bool pairingCodeFailed = false;

  FirewallStatus firewallStatus = FirewallStatus.ok;

  bool discoveryFailed = false;

  /// `th` or `en`; null follows the system.
  String? language;

  /// `light`, `dark` or `black`; null follows the system.
  String? theme;

  bool stayConnected = true;

  /// Whether paired devices may link to this one over the internet, and how that goes.
  bool outside = false;
  link.OutsideState outsideState = link.OutsideState.off;

  /// Windows Firewall is not as [outside] needs it: its question was answered with no, or not yet.
  bool outsideFirewallDiffers = false;

  /// Whether a viewed screen is heard, too.
  bool sound = true;

  final _quality = <Quality, int>{};
  int quality(Quality of) => _quality[of] ?? of.usual;

  late final input = InputPrefs(
    (key, value) => _writeFile(_settings, key, value),
  );

  UpdateStatus updateStatus = UpdateStatus.idle;
  Release? update;

  /// From 0 to 1 while an update is downloaded or handed to the system, else null.
  double? updateProgress;
  bool updateInstallFailed = false;

  /// The administrator prompt was answered with no.
  bool updateDeclined = false;

  link.DeviceKind get _kind {
    if (!isMobile) return link.DeviceKind.computer;
    final display = PlatformDispatcher.instance.displays.first;
    // The width from which Android itself lays out for a tablet; every iPad is wider.
    return display.size.shortestSide / display.devicePixelRatio >= 600
        ? link.DeviceKind.tablet
        : link.DeviceKind.phone;
  }

  final _peers = <String, Peer>{};
  List<Peer> get peers => List.of(_peers.values);

  /// By mDNS service name, or by fingerprint where Rust does the browsing.
  final _nearby = <String, NearbyDevice>{};
  bool isNearby(Peer peer) =>
      _nearby.values.any((device) => device.fingerprint == peer.fingerprint);

  /// Nearby devices to pair with, including those that forgot this one.
  List<NearbyDevice> get joinable => [
    for (final device in _nearby.values)
      if (_peers[device.fingerprint] case final peer
          when peer == null || peer.connectError == forgottenThere)
        device,
  ];

  String? _dataDir;
  StreamSubscription<link.LinkEvent>? _events;

  Timer? _ticker;
  int _codeViews = 0;
  bool _makingCode = false;

  BonsoirDiscovery? _discovery;
  StreamSubscription<BonsoirDiscoveryEvent>? _discoveryEvents;
  BonsoirBroadcast? _broadcast;
  bool _hidden = false;

  /// Nothing is kept alive while the app is hidden, so all of it starts anew after.
  bool _asleep = false;

  /// Fingerprints of the devices that see this screen.
  List<String> _viewers = [];
  StreamSubscription<List<String>>? _viewing;

  /// The devices that see this screen now, the newest last.
  List<Peer> get viewers => [for (final viewer in _viewers) ?_peers[viewer]];

  /// Lost while the app was hidden, and looked for until [_searchEnd].
  final _lost = <String>{};
  Timer? _search, _searchEnd;

  /// Keys of [_nearby] already auto-connected since they appeared.
  final _tried = <String>{};
  final _disconnectedByUser = <String>{};

  @override
  void dispose() {
    _ticker?.cancel();
    sharing.dispose();
    notices.dispose();
    cameras.dispose();
    _stopSearch();
    _viewing?.cancel();
    _events?.cancel();
    _stopDiscovery();
    _stopAdvertising();
    super.dispose();
  }

  Future<void> start() async {
    startError = null;
    notifyListeners();
    try {
      if (!RustLib.instance.initialized) await RustLib.init();
      if (_events == null) {
        final dir = _dataDir = (await getApplicationSupportDirectory()).path;
        terminalPrefs.load(dir);
        deckStore.load(dir);
        final saved = _readFile(_settings);
        if (saved['language'] case 'th' || 'en') language = saved['language'];
        if (saved['theme'] case 'light' || 'dark' || 'black') {
          theme = saved['theme'];
        }
        stayConnected = saved['background'] != 'off';
        sound = saved['sound'] != 'off';
        outside = saved['outside'] == 'on';
        for (final of in Quality.values) {
          final value = int.tryParse('${saved['view-${of.name}']}');
          if (of.choices.contains(value)) _quality[of] = value!;
        }
        input.load(saved);
        notifyListeners();
        deviceName = _clean('${saved['name'] ?? ''}');
        if (deviceName.isEmpty) deviceName = await _readDeviceName();
        await link.start(dataDir: dir, deviceName: deviceName, kind: _kind);
        _events = link.events().listen(_onLinkEvent);
        unawaited(sharing.start());
        notices; // from now on
        cameras.start();
        _viewing = watchViewers().listen(_onViewers);
      }
      host = await link.startHost();
      for (final peer in await link.peers()) {
        if (!_peers.containsKey(peer.fingerprint)) _update(peer);
      }
      ready = true;
    } catch (e) {
      startError = errorText(e);
    }
    notifyListeners();
    if (!ready) return;

    if (isMobile) {
      unawaited(_startDiscovery());
      unawaited(_advertise());
    }
    // Devices can show up before the paired ones are loaded.
    _autoConnect();
    unawaited(_checkFirewall());
    if (outside) link.setOutside(wanted: true).ignore();
    unawaited(_lookOutsideFirewall());
    if (hasGitHub) unawaited(checkForUpdate());
  }

  Future<void> _checkFirewall() async {
    try {
      if (await firewall?.isAllowed() == false) {
        firewallStatus = FirewallStatus.blocked;
        notifyListeners();
      }
    } on ProcessException {
      // Can't tell, so don't raise an alarm.
    }
  }

  Future<void> allowFirewall() async {
    firewallStatus = FirewallStatus.asking;
    notifyListeners();
    try {
      await firewall!.allow(outside: outside);
      firewallStatus = await firewall!.isAllowed()
          ? FirewallStatus.allowed
          : FirewallStatus.refused;
    } on ProcessException {
      firewallStatus = FirewallStatus.refused;
    }
    notifyListeners();
  }

  void setOutside(bool value) {
    outside = value;
    _writeFile(_settings, 'outside', value ? 'on' : null);
    notifyListeners();
    link.setOutside(wanted: value).ignore();
    fixOutsideFirewall();
  }

  Future<void> _lookOutsideFirewall() async {
    try {
      final open = await firewall?.isOpenOutside() ?? outside;
      outsideFirewallDiffers = open != outside;
    } on ProcessException {
      // Can't tell.
    }
    notifyListeners();
  }

  /// Asks Windows to let the internet in while [outside] is on, and only then.
  Future<void> fixOutsideFirewall() async {
    await _lookOutsideFirewall();
    if (!outsideFirewallDiffers) return;
    try {
      await firewall!.allow(outside: outside);
    } on ProcessException {
      // It stays as it is, which is what is looked for next.
    }
    await _lookOutsideFirewall();
  }

  void closeFirewallNotice() {
    firewallStatus = FirewallStatus.ok;
    notifyListeners();
  }

  /// A code is made only while a screen shows it. Pair with [hideCode].
  void showCode() {
    _codeViews++;
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    if (_needsCode) newPairingCode();
  }

  void hideCode() {
    if (--_codeViews > 0) return;
    _ticker?.cancel();
    _ticker = null;
  }

  // Without a network there is no code either, so this also keeps asking until there is.
  bool get _needsCode {
    final code = pairingCode;
    return code == null || !now().isBefore(code.expires);
  }

  void _tick() {
    if (_needsCode) {
      newPairingCode();
    } else {
      notifyListeners();
    }
  }

  void _replaceCode() {
    pairingCode = null;
    if (_codeViews > 0) newPairingCode();
  }

  /// Only [byUser] turns the digits back on after too many wrong tries.
  Future<void> newPairingCode({bool byUser = false}) async {
    if (_makingCode) return;
    _makingCode = true;
    final expires = now().add(codeLifetime);
    try {
      final port = host?.port;
      host = await link.startHost();
      if (isMobile && !_hidden && host!.port != port) unawaited(_advertise());
      final code = await link.newPairingCode(byUser: byUser);
      pairingCode = (uri: code.uri, digits: code.digits, expires: expires);
      pairingCodeFailed = false;
    } catch (_) {
      pairingCode = null;
      pairingCodeFailed = true;
    }
    _makingCode = false;
    notifyListeners();
  }

  void _onLinkEvent(link.LinkEvent event) {
    switch (event) {
      case link.LinkEvent_Connected(:final peer):
        _update(peer).status = PeerStatus.connected;
        _found(peer.fingerprint);
        _askToNotify();
      case link.LinkEvent_Changed(:final peer):
        if (_peers[peer.fingerprint] case final known?) _describe(known, peer);
      case link.LinkEvent_Disconnected(:final fingerprint, :final lost):
        _peers[fingerprint]
          ?..status = PeerStatus.disconnected
          ..rttMicros = null;
        if (lost && _hidden && !_asleep) _searchFor(fingerprint);
      case link.LinkEvent_Rtt(:final fingerprint, :final micros):
        _peers[fingerprint]
          ?..status = PeerStatus.connected
          ..rttMicros = micros;
      case link.LinkEvent_Nearby(
        :final fingerprint,
        :final name,
        :final os,
        :final kind,
        :final addresses,
      ):
        _deviceSeen(fingerprint, (
          fingerprint: fingerprint,
          name: name,
          os: os,
          kind: kind,
          addresses: addresses,
        ));
      case link.LinkEvent_NearbyGone(:final fingerprint):
        _deviceGone(fingerprint);
      case link.LinkEvent_CodeUsed():
        _replaceCode();
      case link.LinkEvent_CodeLocked():
        if (pairingCode case final code?) {
          pairingCode = (uri: code.uri, digits: null, expires: code.expires);
        }
      case link.LinkEvent_Outside(:final state):
        outsideState = state;
    }
    notifyListeners();
  }

  void _onViewers(List<String> now) {
    final l10n = Background.l10nFor(language);
    final before = _viewers;
    _viewers = now;
    // The tray of Windows says it, and phones have their own notification.
    if (Platform.isLinux && tray != null) {
      for (final viewer in viewers) {
        if (before.contains(viewer.fingerprint)) continue;
        callOwner(title: 'Zero Link', text: viewerLine(l10n, viewer)).ignore();
      }
    }
    notifyListeners();
  }

  /// Ends the view that [viewer] has of this screen, or every one.
  void stopSharing([Peer? viewer]) {
    for (final fingerprint in [
      ?viewer?.fingerprint,
      if (viewer == null) ..._viewers,
    ]) {
      stopViewer(fingerprint: fingerprint);
    }
  }

  /// Takes over what Rust knows about a peer when the app or a connection starts.
  Peer _update(link.PeerInfo info) =>
      _describe(
          _peers.putIfAbsent(
            info.fingerprint,
            () => Peer(info.fingerprint, ''),
          ),
          info,
        )
        ..status = info.connected
            ? PeerStatus.connected
            : PeerStatus.disconnected
        ..rttMicros = null
        ..connectError = null;

  Peer _describe(Peer peer, link.PeerInfo info) => peer
    ..name = _clean(info.name)
    ..os = info.os
    ..kind = info.kind
    ..dialable = info.dialable
    ..dialedByUs = info.dialedByUs
    ..granted = info.granted
    ..allowed = info.allowed
    ..shares = info.shares
    ..minor = info.minor
    ..wakes = info.wakes
    ..way = info.way;

  /// Throws when it could not be saved; it holds until the app closes even then.
  Future<void> setPermission(Peer peer, Permission permission, bool on) async {
    peer.granted = peer.granted.set(permission, on);
    notifyListeners();
    await link.setGrants(fingerprint: peer.fingerprint, grants: peer.granted);
  }

  /// Throws when the code is refused or the device can't be reached.
  Future<void> pair(String uri) async => _paired(await link.pair(uri: uri));

  /// Like [pair], with the six digits on the screen of the device at [addresses].
  Future<void> pairWithDigits(List<String> addresses, String digits) async =>
      _paired(await link.pairWithDigits(addresses: addresses, digits: digits));

  void _paired(link.PeerInfo info) {
    _disconnectedByUser.remove(info.fingerprint);
    // The connected event normally came first, and pings may have followed it.
    if (_peers[info.fingerprint]?.status != PeerStatus.connected) {
      _update(info).status = PeerStatus.connected;
    }
    notifyListeners();
  }

  Future<void> connect(Peer peer) async {
    if (peer.status != PeerStatus.disconnected) return;
    _disconnectedByUser.remove(peer.fingerprint);
    peer
      ..status = PeerStatus.connecting
      ..connectError = null;
    notifyListeners();
    try {
      await link.connect(
        fingerprint: peer.fingerprint,
        addresses: {
          for (final device in _nearby.values)
            if (device.fingerprint == peer.fingerprint) ...device.addresses,
        }.toList(),
      );
      if (peer.status == PeerStatus.connecting) {
        peer.status = PeerStatus.connected;
      }
    } catch (e) {
      if (peer.status == PeerStatus.connecting) {
        peer
          ..status = PeerStatus.disconnected
          ..connectError = errorText(e);
        if (peer.connectError == forgottenThere) _found(peer.fingerprint);
      }
    }
    notifyListeners();
  }

  Future<void> disconnect(Peer peer) async {
    _disconnectedByUser.add(peer.fingerprint);
    await _drop(peer);
  }

  Future<void> _drop(Peer peer) async {
    try {
      await link.disconnect(fingerprint: peer.fingerprint);
    } catch (_) {
      // Already gone, which is what was asked for.
    }
    peer
      ..status = PeerStatus.disconnected
      ..rttMicros = null;
    notifyListeners();
  }

  Future<void> forget(Peer peer) async {
    await link.forget(fingerprint: peer.fingerprint);
    _peers.remove(peer.fingerprint);
    _disconnectedByUser.remove(peer.fingerprint);
    notifyListeners();
  }

  /// Lets other devices find this one. Without it, its code and address still work.
  Future<void> _advertise() async {
    await _stopAdvertising();
    final host = this.host!;
    try {
      final broadcast = _broadcast = BonsoirBroadcast(
        service: BonsoirService(
          name: host.fingerprint.substring(0, 16),
          type: _service,
          port: host.port,
          attributes: {
            'fp': host.fingerprint,
            'name': _clean(deviceName),
            'os': Platform.operatingSystem,
            'kind': _kind.name,
          },
        ),
      );
      await broadcast.initialize();
      if (_broadcast == broadcast) await broadcast.start();
    } catch (_) {
      _broadcast = null;
    }
  }

  Future<void> _stopAdvertising() async {
    final broadcast = _broadcast;
    _broadcast = null;
    try {
      if (broadcast != null && broadcast.isReady) await broadcast.stop();
    } catch (_) {
      // The platform already ended it.
    }
  }

  Future<void> _startDiscovery() async {
    await _stopDiscovery();
    discoveryFailed = false;
    _nearby.clear();
    _tried.clear();
    notifyListeners();
    BonsoirDiscovery? discovery;
    try {
      _discovery = discovery = BonsoirDiscovery(type: _service);
      await discovery.initialize();
      if (_discovery != discovery) return;
      _discoveryEvents = discovery.eventStream!.listen(
        (event) => _onDiscoveryEvent(discovery!, event),
        onError: (_) => _discoveryBroke(discovery),
      );
      await discovery.start();
    } catch (_) {
      _discoveryBroke(discovery);
    }
  }

  void _discoveryBroke(BonsoirDiscovery? discovery) {
    if (_discovery != discovery) return;
    discoveryFailed = true;
    notifyListeners();
  }

  Future<void> _stopDiscovery() async {
    final discovery = _discovery;
    final events = _discoveryEvents;
    _discovery = null;
    _discoveryEvents = null;
    try {
      await events?.cancel();
      if (discovery != null && discovery.isReady) await discovery.stop();
    } catch (_) {
      // The platform already ended it.
    }
  }

  void _onDiscoveryEvent(BonsoirDiscovery discovery, BonsoirDiscoveryEvent e) {
    switch (e) {
      case BonsoirDiscoveryServiceFoundEvent(:final service):
        // A failed lookup is reported again as an event.
        Future.sync(() => discovery.serviceResolver.resolveService(service))
            .ignore();
      case BonsoirDiscoveryServiceResolvedEvent(:final service) ||
          BonsoirDiscoveryServiceUpdatedEvent(:final service):
        _onServiceSeen(service);
      case BonsoirDiscoveryServiceLostEvent(:final service):
        _deviceGone(service.name);
        notifyListeners();
      default:
    }
  }

  void _onServiceSeen(BonsoirService service) {
    if (service.port < 1 || service.port > 65535) return;
    _deviceSeen(service.name, (
      fingerprint: service.attributes['fp'] ?? '',
      name: service.attributes['name'] ?? service.name,
      os:
          link.DeviceOs.values.asNameMap()[service.attributes['os']] ??
          link.DeviceOs.unknown,
      kind:
          link.DeviceKind.values.asNameMap()[service.attributes['kind']] ??
          link.DeviceKind.unknown,
      addresses: [
        for (final text in service.hostAddresses.take(8))
          if (InternetAddress.tryParse(text) case final address?)
            // A scoped address (fe80::1%wlan0) means nothing outside this lookup.
            if (!text.contains('%'))
              address.type == InternetAddressType.IPv6
                  ? '[$text]:${service.port}'
                  : '$text:${service.port}',
      ],
    ));
    notifyListeners();
  }

  void _deviceSeen(String key, NearbyDevice device) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(device.fingerprint) ||
        device.fingerprint == host?.fingerprint ||
        device.addresses.isEmpty ||
        // Anyone on the network can advertise; don't let them fill the list.
        (_nearby.length >= 32 && !_nearby.containsKey(key))) {
      return;
    }
    _nearby[key] = (
      fingerprint: device.fingerprint,
      name: _clean(device.name),
      os: device.os,
      kind: device.kind,
      addresses: device.addresses,
    );
    _autoConnect();
  }

  void _deviceGone(String key) {
    _nearby.remove(key);
    _tried.remove(key);
  }

  /// Connects to paired devices in reach, once per appearance.
  void _autoConnect() {
    if (!ready) return;
    for (final MapEntry(:key, value: device) in _nearby.entries) {
      final peer = _peers[device.fingerprint];
      if (peer != null &&
          peer.dialable &&
          peer.status == PeerStatus.disconnected &&
          !_disconnectedByUser.contains(device.fingerprint) &&
          _tried.add(key)) {
        connect(peer);
      }
    }
  }

  /// The app left the screen of a phone or tablet.
  void onHide() {
    _hidden = true;
    _updateBackground();
  }

  @override
  void notifyListeners() {
    _updateBackground();
    if (tray case final tray?) {
      final l10n = Background.l10nFor(language);
      tray.update(l10n, [for (final v in viewers) viewerLine(l10n, v)]);
    }
    super.notifyListeners();
  }

  void _updateBackground() {
    final background = this.background;
    String names(Iterable<Peer> peers) => peers.map((p) => p.name).join(', ');
    final linked = _peers.values.where((p) => p.status == PeerStatus.connected);
    final lost = _peers.values.where((p) => _lost.contains(p.fingerprint));
    final stay =
        background != null &&
        stayConnected &&
        (linked.isNotEmpty || lost.isNotEmpty);
    if (_hidden && !stay && !_asleep) {
      _asleep = true;
      _stopDiscovery();
      _stopAdvertising();
    }
    if (background == null) return;
    final l10n = Background.l10nFor(language);
    final viewer = viewers.lastOrNull;
    final user = cameras.users.lastOrNull;
    final used = [
      if (user != null) cameraUserLine(l10n, user),
      if (viewer != null) viewerLine(l10n, viewer),
    ].join(' · ');
    background.update(
      l10n,
      stay: stay,
      hidden: _hidden,
      title: used.isNotEmpty
          ? used
          : linked.isNotEmpty
          ? l10n.linkedTo(names(linked))
          : l10n.lookingFor(names(lost)),
      text: used.isEmpty && linked.isEmpty
          ? l10n.lookingForHow
          : l10n.linkedToHow,
      // It ends both.
      stop: user != null ? l10n.cameraStop : l10n.stopSharing,
    );
  }

  void _searchFor(String fingerprint) {
    _lost.add(fingerprint);
    _search ??= Timer.periodic(const Duration(seconds: 10), (_) => _dialLost());
    _searchEnd?.cancel();
    _searchEnd = Timer(searchTime, () {
      _stopSearch();
      notifyListeners();
    });
  }

  /// One that never was in our reach dials us, if it wants to.
  void _dialLost() {
    for (final peer in peers) {
      if (_lost.contains(peer.fingerprint) && peer.dialable) connect(peer);
    }
  }

  void _found(String fingerprint) {
    if (_lost.remove(fingerprint) && _lost.isEmpty) _stopSearch();
  }

  void _stopSearch() {
    _search?.cancel();
    _searchEnd?.cancel();
    _search = null;
    _lost.clear();
  }

  void _disconnectAll() {
    _stopSearch();
    for (final peer in peers) {
      if (peer.status == PeerStatus.connected) disconnect(peer);
    }
    notifyListeners();
  }

  /// Once, when there is a first reason to.
  void _askToNotify() {
    if (background == null ||
        !stayConnected ||
        _hidden ||
        _readFile(_settings)['asked'] != null) {
      return;
    }
    _writeFile(_settings, 'asked', 'yes');
    Background.ask();
  }

  void setStayConnected(bool value) {
    stayConnected = value;
    _writeFile(_settings, 'background', value ? null : 'off');
    notifyListeners();
  }

  void setSound(bool value) {
    sound = value;
    _writeFile(_settings, 'sound', value ? null : 'off');
    notifyListeners();
  }

  void setQuality(Quality of, int value) {
    _quality[of] = value;
    _writeFile(_settings, 'view-${of.name}', '$value');
    notifyListeners();
  }

  /// Back on screen: the OS may have cut sockets and mDNS in the meantime.
  Future<void> onShow() async {
    _hidden = false;
    if (!ready) return;
    for (final peer in _peers.values) {
      peer.rttMicros = null;
    }
    _dialLost();
    _stopSearch();
    final slept = _asleep;
    _asleep = false;
    if (slept) unawaited(_startDiscovery());
    notifyListeners();
    await Future<void>.delayed(const Duration(seconds: 3));
    if (_hidden) return;
    if (!slept) {
      final connected = peers.where((p) => p.status == PeerStatus.connected);
      if (connected.every((p) => p.rttMicros != null)) return;
      // Suspended in spite of [background].
      unawaited(_startDiscovery());
    }

    for (final peer in peers) {
      if (peer.dialable &&
          peer.status == PeerStatus.connected &&
          peer.rttMicros == null) {
        await _drop(peer);
        unawaited(connect(peer));
      }
    }
    final reached = peers.any((p) => !p.dialedByUs && p.rttMicros != null);
    if (!reached) {
      try {
        await link.stopHost();
        host = await link.startHost();
      } catch (_) {
        // Connecting out still works, and the next return to the app tries again.
      }
      _replaceCode();
    }
    if (_hidden) return;
    await _advertise();
    notifyListeners();
    // The old socket took links with it that came from devices we can reach ourselves.
    await Future<void>.delayed(const Duration(seconds: 1));
    if (!_hidden) _autoConnect();
  }

  Map<String, dynamic> _readFile(String name) {
    try {
      final text = File('$_dataDir/$name').readAsStringSync();
      return jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  void _writeFile(String name, String key, String? value) {
    try {
      File('$_dataDir/$name')
          .writeAsStringSync(jsonEncode({..._readFile(name), key: value}));
    } on FileSystemException {
      // Worst case it is checked or chosen again next time.
    }
  }

  /// An empty name brings the system's back.
  Future<void> rename(String name) async {
    final own = _clean(name);
    final next = own.isEmpty ? await _readDeviceName() : own;
    await link.rename(name: next);
    deviceName = next;
    _writeFile(_settings, 'name', own.isEmpty ? null : own);
    notifyListeners();
    if (isMobile && ready && !_hidden) await _advertise();
  }

  void setLanguage(String? value) {
    language = value;
    _writeFile(_settings, 'language', value);
    notifyListeners();
  }

  void setTheme(String? value) {
    theme = value;
    _writeFile(_settings, 'theme', value);
    notifyListeners();
  }

  /// Runs quietly at launch, at most once a day; [manual] always runs and reports.
  Future<void> checkForUpdate({bool manual = false}) async {
    if (fromPlay || updateStatus == UpdateStatus.checking) return;
    final current = parseVersion(appVersion);
    final saved = _readFile(_updates);
    if (!manual) {
      final last = DateTime.tryParse('${saved['checked']}');
      if (current == null ||
          inFlatpak ||
          last != null && now().difference(last).abs().inDays < 1) {
        return;
      }
    }
    if (manual) {
      updateStatus = UpdateStatus.checking;
      notifyListeners();
    }
    try {
      final release = newestRelease(
        await fetchReleases(),
        suffix: installableSuffix,
      );
      _writeFile(_updates, 'checked', now().toIso8601String());
      final isNewer =
          release != null &&
          compareVersions(release.version, current ?? (0, 0, 0)) > 0;
      if (isNewer && (manual || saved['dismissed'] != release.tag)) {
        update = release;
      }
      updateStatus = manual && !isNewer
          ? UpdateStatus.upToDate
          : UpdateStatus.idle;
    } catch (_) {
      updateStatus = manual ? UpdateStatus.failed : UpdateStatus.idle;
    }
    notifyListeners();
  }

  Future<void> installUpdate() async {
    final file = update?.file;
    if (file == null || updateProgress != null) return;
    updateProgress = 0;
    updateInstallFailed = updateDeclined = false;
    notifyListeners();
    try {
      updateDeclined = !await startInstall(
        await downloadUpdate(file, (progress) {
          final shown = (updateProgress! * 100).floor();
          updateProgress = progress;
          if ((progress * 100).floor() != shown) notifyListeners();
        }),
      );
    } catch (_) {
      updateInstallFailed = true;
    }
    updateProgress = null;
    notifyListeners();
  }

  void dismissUpdate() {
    _writeFile(_updates, 'dismissed', update!.tag);
    update = null;
    notifyListeners();
  }
}

String viewerLine(L10n l10n, Peer viewer) => viewer.granted.control
    ? l10n.controlledBy(viewer.name)
    : l10n.seenBy(viewer.name);

/// Names come from other devices, so drop control and direction characters.
String _clean(String name) {
  final text = name
      .replaceAll(RegExp(r'[\p{C}\p{Zl}\p{Zp}]', unicode: true), '')
      .trim();
  return String.fromCharCodes(text.runes.take(60)).trim();
}

/// Since iOS 16 [name] is only `iPad` or `iPhone`: Apple keeps the one its owner chose from apps
/// without a permission that free accounts cannot get.
String iosName(String name, String model, String modelName) {
  if (name.isNotEmpty && name != model) return name;
  // What the plugin says for models newer than itself.
  return modelName == 'Unknown device' ? model : modelName;
}

Future<String> _readDeviceName() async {
  final info = DeviceInfoPlugin();
  if (Platform.isIOS) {
    final ios = await info.iosInfo;
    return iosName(ios.name, ios.model, ios.modelName);
  }
  final name = Platform.localHostname.replaceFirst(RegExp(r'\.local$'), '');
  if (name.isNotEmpty && name != 'localhost') return name;
  if (Platform.isAndroid) {
    final android = await info.androidInfo;
    return android.name.isNotEmpty ? android.name : android.model;
  }
  return name;
}
