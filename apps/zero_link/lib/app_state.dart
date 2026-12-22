import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show AnyhowException;
import 'package:path_provider/path_provider.dart';

import 'src/rust/api/link.dart' as link;
import 'src/rust/frb_generated.dart';
import 'update_check.dart';

enum PeerStatus { disconnected, connecting, connected }

class Peer {
  Peer(this.fingerprint, this.name);

  final String fingerprint;
  String name;
  PeerStatus status = PeerStatus.disconnected;

  /// Null until the first ping of this connection returns.
  int? rttMicros;
  String? connectError;
}

/// A computer seen over mDNS. Untrusted: only a hint until TLS proves the fingerprint.
typedef NearbyHost = ({
  String fingerprint,
  String name,
  List<String> addresses,
});

enum UpdateStatus { idle, checking, upToDate, failed }

String errorText(Object error) =>
    (error is AnyhowException ? error.message : '$error').split('\n').first;

bool isPairingLink(String text) {
  final uri = Uri.tryParse(text);
  return uri != null && uri.scheme == 'zerolink' && uri.host == 'pair';
}

class AppState extends ChangeNotifier {
  AppState({required this.isHost, this.now = DateTime.now});

  static const codeLifetime = Duration(minutes: 5);

  final bool isHost;
  final DateTime Function() now;

  bool ready = false;
  String? startError;
  String deviceName = '';

  link.HostInfo? host;
  ({String uri, DateTime expires})? pairingCode;
  bool pairingCodeFailed = false;

  bool discoveryFailed = false;

  UpdateStatus updateStatus = UpdateStatus.idle;
  Release? update;

  final _peers = <String, Peer>{};
  List<Peer> get peers => List.of(_peers.values);

  final _nearby = <String, NearbyHost>{};
  bool isNearby(Peer peer) =>
      _nearby.values.any((host) => host.fingerprint == peer.fingerprint);
  List<NearbyHost> get unpairedNearby => [
    for (final host in _nearby.values)
      if (!_peers.containsKey(host.fingerprint)) host,
  ];

  String? _dataDir;
  Timer? _ticker;
  bool _makingCode = false;
  StreamSubscription<link.LinkEvent>? _events;

  BonsoirDiscovery? _discovery;
  StreamSubscription<BonsoirDiscoveryEvent>? _discoveryEvents;

  /// mDNS services already auto-connected since they appeared.
  final _tried = <String>{};
  final _disconnectedByUser = <String>{};

  @override
  void dispose() {
    _ticker?.cancel();
    _events?.cancel();
    stopDiscovery();
    super.dispose();
  }

  Future<void> start() async {
    startError = null;
    notifyListeners();
    try {
      if (!RustLib.instance.initialized) await RustLib.init();
      if (_events == null) {
        final dir = (await getApplicationSupportDirectory()).path;
        deviceName = await _readDeviceName();
        await link.start(dataDir: dir, deviceName: deviceName);
        _dataDir = dir;
        _events = link.events().listen(_onLinkEvent);
      }
      if (isHost) host = await link.startHost();
      for (final peer in await link.peers()) {
        _peers.putIfAbsent(
          peer.fingerprint,
          () => Peer(peer.fingerprint, _clean(peer.name)),
        );
      }
      ready = true;
    } catch (e) {
      startError = errorText(e);
    }
    notifyListeners();
    if (!ready) return;

    if (isHost) {
      await newPairingCode();
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    } else {
      unawaited(startDiscovery());
    }
    unawaited(checkForUpdate());
  }

  void _tick() {
    final code = pairingCode;
    // Without a network there is no code to show, so keep asking until there is.
    if (code == null || !now().isBefore(code.expires)) {
      newPairingCode();
    } else {
      notifyListeners();
    }
  }

  Future<void> newPairingCode() async {
    if (_makingCode) return;
    _makingCode = true;
    final expires = now().add(codeLifetime);
    try {
      host = await link.startHost();
      pairingCode = (uri: await link.newPairingUri(), expires: expires);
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
        _peers.putIfAbsent(peer.fingerprint, () => Peer(peer.fingerprint, ''))
          ..name = _clean(peer.name)
          ..status = PeerStatus.connected
          ..rttMicros = null
          ..connectError = null;
        // The event doesn't say whether the code was used, and a used code can't pair again.
        if (isHost) newPairingCode();
      case link.LinkEvent_Disconnected(:final fingerprint):
        _peers[fingerprint]
          ?..status = PeerStatus.disconnected
          ..rttMicros = null;
      case link.LinkEvent_Rtt(:final fingerprint, :final micros):
        _peers[fingerprint]
          ?..status = PeerStatus.connected
          ..rttMicros = micros;
    }
    notifyListeners();
  }

  /// Throws when the code is refused or the computer can't be reached.
  Future<void> pair(String uri) async {
    final info = await link.pair(uri: uri);
    _disconnectedByUser.remove(info.fingerprint);
    _peers.putIfAbsent(
        info.fingerprint,
        () => Peer(info.fingerprint, _clean(info.name)),
      )
      ..status = PeerStatus.connected
      ..connectError = null;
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
          for (final host in _nearby.values)
            if (host.fingerprint == peer.fingerprint) ...host.addresses,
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

  Future<void> startDiscovery() async {
    await stopDiscovery();
    discoveryFailed = false;
    _nearby.clear();
    _tried.clear();
    notifyListeners();
    BonsoirDiscovery? discovery;
    try {
      _discovery = discovery = BonsoirDiscovery(type: '_zerolink._udp');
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

  Future<void> stopDiscovery() async {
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
        _onHostSeen(service);
      case BonsoirDiscoveryServiceLostEvent(:final service):
        _nearby.remove(service.name);
        _tried.remove(service.name);
        notifyListeners();
      default:
    }
  }

  void _onHostSeen(BonsoirService service) {
    final fingerprint = service.attributes['fp'] ?? '';
    final addresses = [
      for (final text in service.hostAddresses.take(8))
        if (InternetAddress.tryParse(text) case final address?)
          // A scoped address (fe80::1%wlan0) means nothing outside this lookup.
          if (!text.contains('%'))
            address.type == InternetAddressType.IPv6
                ? '[$text]:${service.port}'
                : '$text:${service.port}',
    ];
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(fingerprint) ||
        service.port < 1 ||
        service.port > 65535 ||
        addresses.isEmpty ||
        // Anyone on the network can advertise; don't let them fill the list.
        (_nearby.length >= 32 && !_nearby.containsKey(service.name))) {
      return;
    }
    _nearby[service.name] = (
      fingerprint: fingerprint,
      name: _clean(service.attributes['name'] ?? service.name),
      addresses: addresses,
    );
    notifyListeners();

    final peer = _peers[fingerprint];
    if (peer != null &&
        peer.status == PeerStatus.disconnected &&
        !_disconnectedByUser.contains(fingerprint) &&
        _tried.add(service.name)) {
      connect(peer);
    }
  }

  /// The OS may have cut sockets and mDNS while the phone app was in the background.
  Future<void> recheckConnections() async {
    if (!ready) return;
    for (final peer in _peers.values) {
      peer.rttMicros = null;
    }
    unawaited(startDiscovery());
    await Future<void>.delayed(const Duration(seconds: 3));
    for (final peer in peers) {
      if (peer.status == PeerStatus.connected && peer.rttMicros == null) {
        await _drop(peer);
        unawaited(connect(peer));
      }
    }
  }

  File get _updateFile => File('$_dataDir/update_check.json');

  Map<String, dynamic> _readUpdateFile() {
    try {
      return jsonDecode(_updateFile.readAsStringSync()) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  void _writeUpdateFile(String key, String value) {
    try {
      _updateFile.writeAsStringSync(
        jsonEncode({..._readUpdateFile(), key: value}),
      );
    } on FileSystemException {
      // Worst case the next launch checks again.
    }
  }

  /// Runs quietly at launch, at most once a day; [manual] always runs and reports.
  Future<void> checkForUpdate({bool manual = false}) async {
    if (updateStatus == UpdateStatus.checking) return;
    final current = parseVersion(appVersion);
    final saved = _readUpdateFile();
    if (!manual) {
      final last = DateTime.tryParse('${saved['checked']}');
      if (current == null ||
          last != null && now().difference(last).abs().inDays < 1) {
        return;
      }
    }
    if (manual) {
      updateStatus = UpdateStatus.checking;
      notifyListeners();
    }
    try {
      final release = newestRelease(await fetchReleases());
      _writeUpdateFile('checked', now().toIso8601String());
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

  void dismissUpdate() {
    _writeUpdateFile('dismissed', update!.tag);
    update = null;
    notifyListeners();
  }
}

/// Names come from other devices, so drop control and direction characters.
String _clean(String name) {
  final text = name
      .replaceAll(RegExp(r'[\p{C}\p{Zl}\p{Zp}]', unicode: true), '')
      .trim();
  return text.length > 64 ? text.substring(0, 64) : text;
}

Future<String> _readDeviceName() async {
  final name = Platform.localHostname.replaceFirst(RegExp(r'\.local$'), '');
  if (name.isNotEmpty && name != 'localhost') return name;
  final info = DeviceInfoPlugin();
  if (Platform.isAndroid) {
    final android = await info.androidInfo;
    return android.name.isNotEmpty ? android.name : android.model;
  }
  if (Platform.isIOS) return (await info.iosInfo).modelName;
  return name;
}
