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
import 'package:zero_link/main.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/frb_generated.dart';

final fpA = 'a' * 64;
final fpB = 'b' * 64;

class FakeRust extends RustLibApi {
  late StreamController<LinkEvent> events;
  late List<PeerInfo> paired;
  late List<String> calls;
  late bool failStart, failPair, failConnect;
  late int codes;

  /// Holds connect() open until completed.
  Completer<void>? connectGate;

  void reset() {
    events = StreamController();
    paired = [];
    calls = [];
    failStart = failPair = failConnect = false;
    codes = 0;
    connectGate = null;
  }

  PeerInfo _peer(String fingerprint) =>
      paired.firstWhere((p) => p.fingerprint == fingerprint);

  @override
  Future<void> crateApiLinkStart({
    required String dataDir,
    required String deviceName,
  }) async {}

  @override
  Stream<LinkEvent> crateApiLinkEvents() => events.stream;

  @override
  Future<HostInfo> crateApiLinkStartHost() async {
    if (failStart) throw Exception('port in use');
    return const HostInfo(port: 47800, addresses: ['192.168.1.20']);
  }

  @override
  Future<String> crateApiLinkNewPairingUri() async =>
      'zerolink://pair?h=192.168.1.20,10.8.0.2&p=47800&f=$fpA'
      '&t=token-${++codes}-Zk3vQ9mXw2Lr8TbN5cYh&n=desk';

  @override
  Future<PeerInfo> crateApiLinkPair({required String uri}) async {
    calls.add('pair $uri');
    if (failPair) {
      throw AnyhowException(
        'This code was already used or has expired. Show a new one on the PC',
      );
    }
    final peer = PeerInfo(fingerprint: fpA, name: 'desk');
    paired.add(peer);
    events.add(LinkEvent.connected(peer: peer));
    return peer;
  }

  @override
  Future<PeerInfo> crateApiLinkConnect({
    required String fingerprint,
    required List<String> addresses,
  }) async {
    calls.add('connect ${fingerprint[0]} ${addresses.join(',')}');
    await connectGate?.future;
    if (failConnect) throw AnyhowException('No answer. Check that');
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
  Future<void> crateApiLinkForget({required String fingerprint}) async {
    calls.add('forget ${fingerprint[0]}');
    paired.removeWhere((p) => p.fingerprint == fingerprint);
  }
}

class FakeBonsoir extends BonsoirPlatformInterface {
  late FakeDiscovery discovery;

  @override
  BonsoirAction<BonsoirDiscoveryEvent> createDiscoveryAction(
    String type, {
    bool printLogs = false,
  }) => discovery = FakeDiscovery();

  @override
  BonsoirAction<BonsoirBroadcastEvent> createBroadcastAction(
    BonsoirService service, {
    bool printLogs = false,
  }) => throw UnimplementedError();

  void appear(String name, String fingerprint) => discovery.events.add(
    BonsoirDiscoveryServiceResolvedEvent(
      service: BonsoirService(
        name: name,
        type: '_zerolink._udp',
        port: 47800,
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

class FakeDiscovery extends BonsoirAction<BonsoirDiscoveryEvent>
    with ServiceResolver {
  final events = StreamController<BonsoirDiscoveryEvent>.broadcast();

  @override
  Stream<BonsoirDiscoveryEvent> get eventStream => events.stream;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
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

Future<AppState> pumpApp(WidgetTester tester, {required bool isHost}) async {
  final state = AppState(isHost: isHost, now: tester.binding.clock.now);
  addTearDown(state.dispose);
  state.start();
  await tester.pumpWidget(ZeroLinkApp(state: state));
  await settle(tester);
  return state;
}

/// Lets the fakes' streams and futures land without waiting on endless timers.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}
