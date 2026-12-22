import 'dart:async';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show AnyhowException;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/firewall.dart';
import 'package:zero_link/main.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/frb_generated.dart';
import 'package:zero_link/ssh/ssh.dart';

final fpA = 'a' * 64;
final fpB = 'b' * 64;
final fpOwn = '0' * 64;

PeerInfo peer(
  String fingerprint,
  String name, {
  bool connected = false,
  bool dialable = true,
  bool dialedByUs = false,
  Grants granted = noGrants,
  Grants allowed = noGrants,
  DeviceOs os = DeviceOs.unknown,
  DeviceKind kind = DeviceKind.unknown,
}) => PeerInfo(
  fingerprint: fingerprint,
  name: name,
  os: os,
  kind: kind,
  connected: connected,
  dialable: dialable,
  dialedByUs: dialedByUs,
  granted: granted,
  allowed: allowed,
);

class FakeRust extends RustLibApi {
  /// Calls no test makes throw, so a new one in Rust doesn't break every test.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  late StreamController<LinkEvent> events;
  late List<PeerInfo> paired;
  late List<String> calls;
  late bool failStart, failConnect, failSave;
  String? pairError;
  late int codes, port;
  late bool locked;

  /// Holds connect() open until completed.
  Completer<void>? connectGate;

  void reset() {
    events = StreamController();
    paired = [];
    calls = [];
    failStart = failConnect = failSave = locked = false;
    pairError = null;
    codes = 0;
    port = 51734;
    connectGate = null;
  }

  PeerInfo _peer(String fingerprint) =>
      paired.firstWhere((p) => p.fingerprint == fingerprint);

  @override
  Future<void> crateApiLinkStart({
    required String dataDir,
    required String deviceName,
    required DeviceKind kind,
  }) async {}

  @override
  Stream<LinkEvent> crateApiLinkEvents() => events.stream;

  @override
  Future<HostInfo> crateApiLinkStartHost() async {
    if (failStart) throw Exception('port in use');
    return HostInfo(
      fingerprint: fpOwn,
      port: port,
      addresses: const ['192.168.1.20'],
    );
  }

  @override
  Future<void> crateApiLinkStopHost() async {
    calls.add('stopHost');
    port = 40022;
  }

  @override
  Future<PairingCode> crateApiLinkNewPairingCode({required bool byUser}) async {
    if (byUser) locked = false;
    codes++;
    return PairingCode(
      uri:
          'zerolink://pair?h=192.168.1.20,10.8.0.2&p=$port&f=$fpOwn'
          '&t=token-$codes-Zk3vQ9mXw2Lr8TbN5cYh&n=desk',
      digits: locked ? null : '${codes}23456',
    );
  }

  @override
  Future<PeerInfo> crateApiLinkPair({required String uri}) =>
      _pair('pair $uri');

  @override
  Future<PeerInfo> crateApiLinkPairWithDigits({
    required List<String> addresses,
    required String digits,
  }) => _pair('digits ${addresses.join(',')} $digits');

  Future<PeerInfo> _pair(String call) async {
    calls.add(call);
    if (pairError case final error?) throw AnyhowException(error);
    final info = peer(fpA, 'desk', connected: true);
    paired.add(info);
    events.add(LinkEvent.connected(peer: info));
    return info;
  }

  @override
  Future<PeerInfo> crateApiLinkConnect({
    required String fingerprint,
    required List<String> addresses,
  }) async {
    calls.add('connect ${fingerprint[0]} ${addresses.join(',')}');
    await connectGate?.future;
    if (failConnect) {
      throw AnyhowException(
        'No answer from the other device\nTried 192.168.1.20:53124',
      );
    }
    final peer = _peer(fingerprint);
    events.add(LinkEvent.connected(peer: peer));
    return peer;
  }

  @override
  Future<void> crateApiLinkDisconnect({required String fingerprint}) async {
    calls.add('disconnect ${fingerprint[0]}');
    events.add(LinkEvent.disconnected(fingerprint: fingerprint));
  }

  @override
  Future<List<PeerInfo>> crateApiLinkPeers() async => paired;

  @override
  Future<void> crateApiLinkSetGrants({
    required String fingerprint,
    required Grants grants,
  }) async {
    final on = Permission.values.where(grants.has).map((p) => p.name);
    calls.add('grant ${fingerprint[0]} ${on.join(',')}');
    if (failSave) throw AnyhowException('disk full');
  }

  @override
  Future<void> crateApiLinkForget({required String fingerprint}) async {
    calls.add('forget ${fingerprint[0]}');
    paired.removeWhere((p) => p.fingerprint == fingerprint);
  }
}

class FakeBonsoir extends BonsoirPlatformInterface {
  late FakeAction<BonsoirDiscoveryEvent> discovery;

  /// What this device advertises, and nothing while it doesn't.
  BonsoirService? advertised;

  @override
  BonsoirAction<BonsoirDiscoveryEvent> createDiscoveryAction(
    String type, {
    bool printLogs = false,
  }) => discovery = FakeAction();

  @override
  BonsoirAction<BonsoirBroadcastEvent> createBroadcastAction(
    BonsoirService service, {
    bool printLogs = false,
  }) => FakeAction(
    onStart: () => advertised = service,
    onStop: () => advertised = null,
  );

  void appear(String name, String fingerprint) => discovery.events.add(
    BonsoirDiscoveryServiceResolvedEvent(
      service: BonsoirService(
        name: name,
        type: '_zerolink._udp',
        port: 53124,
        hostAddresses: ['192.168.1.20'],
        attributes: {'fp': fingerprint, 'name': name},
      ),
    ),
  );

  void vanish(String name) => discovery.events.add(
    BonsoirDiscoveryServiceLostEvent(
      service: BonsoirService(name: name, type: '_zerolink._udp', port: 0),
    ),
  );
}

class FakeAction<T extends BonsoirEvent> extends BonsoirAction<T>
    with ServiceResolver {
  FakeAction({this.onStart, this.onStop});

  final VoidCallback? onStart, onStop;
  final events = StreamController<T>.broadcast();

  @override
  Stream<T> get eventStream => events.stream;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> start() async => onStart?.call();
  @override
  Future<void> stop() async => onStop?.call();
  @override
  bool get isReady => true;
  @override
  bool get isStopped => false;
  @override
  void resolveService(BonsoirService service) {}
  @override
  bool supportsMdnsHostname() => false;
}

class FakeCamera extends MobileScannerPlatform {
  final barcodes = StreamController<BarcodeCapture?>.broadcast();
  MobileScannerException? error;

  void see(String text, {int frames = 1}) {
    for (var i = 0; i < frames; i++) {
      barcodes.add(
        BarcodeCapture(
          barcodes: [Barcode(rawValue: text, format: BarcodeFormat.qrCode)],
        ),
      );
    }
  }

  @override
  Stream<BarcodeCapture?> get barcodesStream => barcodes.stream;
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();
  @override
  Widget buildCameraView() => const ColoredBox(color: Color(0xFF3A403E));
  @override
  Future<MobileScannerViewAttributes> start(StartOptions options) async {
    if (error case final error?) throw error;
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.unavailable,
      size: Size(720, 1280),
    );
  }

  @override
  Future<void> updateScanWindow(Rect? window) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

class FakeFirewall extends Firewall {
  bool allowed = false, userAgrees = true;

  @override
  Future<bool> isAllowed() async => allowed;
  @override
  Future<void> allow() async => allowed = userAgrees;
}

class FakeSsh extends SshBackend {
  @override
  final groups = const [
    SshGroup(id: 'prod', name: 'Production'),
    SshGroup(id: 'db', name: 'Databases', parent: 'prod'),
    SshGroup(id: 'home', name: 'Home lab'),
  ];

  @override
  final hosts = const [
    SshHost(
      id: '1',
      name: 'web-1',
      user: 'deploy',
      addresses: [(host: 'web-1.example.com', port: 22)],
      tags: ['web'],
      os: 'ubuntu',
    ),
    SshHost(
      id: '2',
      name: 'pg-main',
      user: 'postgres',
      addresses: [(host: '10.20.0.4', port: 2222)],
      group: 'db',
      tags: ['db'],
      os: 'debian',
    ),
    SshHost(
      id: '3',
      name: 'Raspberry Pi',
      user: 'pi',
      addresses: [
        (host: '192.168.1.44', port: 22),
        (host: 'pi.example.net', port: 60022),
      ],
      group: 'home',
      os: 'raspbian',
    ),
    SshHost(
      id: '4',
      name: 'ThinkPad X1',
      user: 'boss',
      addresses: [(host: '192.168.1.51', port: 22)],
      os: 'arch',
    ),
    SshHost(
      id: '5',
      name: 'เครื่องสำรองข้อมูล',
      user: 'backup',
      addresses: [(host: 'fd00::9', port: 22)],
      tags: ['db', 'backup'],
      os: 'fedora',
    ),
    SshHost(
      id: '6',
      name: 'build-win',
      user: 'ci',
      addresses: [(host: 'build.example.com', port: 22)],
      os: 'windows',
    ),
    SshHost(
      id: '7',
      name: 'edge router',
      addresses: [(host: '192.168.1.1', port: 22)],
    ),
  ];

  @override
  final List<SshSession> sessions = [];

  int _ids = 0;

  SshSession _open(String title, [SshHost? host]) {
    final session = SshSession('${_ids++}', title, host: host);
    sessions.add(session);
    notifyListeners();
    return session;
  }

  @override
  SshSession open(SshHost host) => _open(host.name, host);

  @override
  SshSession openTarget(SshTarget target) =>
      _open('${target.user}@${target.address.host}:${target.address.port}');

  @override
  void close(SshSession session) {
    sessions.remove(session);
    notifyListeners();
  }
}

const desktop = Size(1280, 860), phone = Size(390, 844);

final rust = FakeRust();
final bonsoir = FakeBonsoir();
late FakeCamera camera;
late Directory dataDir;

/// Call once at the top of main().
void useFakes() {
  setUpAll(() {
    RustLib.initMock(api: rust);
    BonsoirPlatformInterface.instance = bonsoir;
  });
  setUp(() {
    rust.reset();
    bonsoir.advertised = null;
    MobileScannerController.resetPlatformSessionOwner();
    MobileScannerPlatform.instance = camera = FakeCamera();
    dataDir = Directory.systemTemp.createTempSync('zero_link_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dataDir.path,
        );
  });
  tearDown(() => dataDir.deleteSync(recursive: true));
}

Future<AppState> pumpApp(
  WidgetTester tester,
  Size size, {
  Firewall? firewall,
  SshBackend? ssh,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(
    isMobile: size != desktop,
    firewall: firewall,
    permissions: Permission.values.toSet(),
    now: tester.binding.clock.now,
  );
  addTearDown(state.dispose);
  state.start();
  await tester.pumpWidget(ZeroLinkApp(state: state, ssh: ssh));
  await settle(tester);
  return state;
}

/// Lets the fakes' streams and futures land without waiting on endless timers.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

/// Desktops hear of nearby devices from Rust.
void nearby(String fingerprint, String name) => rust.events.add(
  LinkEvent.nearby(
    fingerprint: fingerprint,
    name: name,
    os: DeviceOs.android,
    kind: DeviceKind.phone,
    addresses: ['192.168.1.30:60871'],
  ),
);

void hideAndShow(WidgetTester tester, {void Function()? whileHidden}) {
  final go = tester.binding.handleAppLifecycleStateChanged;
  go(AppLifecycleState.inactive);
  go(AppLifecycleState.hidden);
  whileHidden?.call();
  go(AppLifecycleState.inactive);
  go(AppLifecycleState.resumed);
}
