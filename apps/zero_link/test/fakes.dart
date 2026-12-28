import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show AnyhowException;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/background.dart';
import 'package:zero_link/extra_display.dart';
import 'package:zero_link/firewall.dart';
import 'package:zero_link/main.dart';
import 'package:zero_link/src/rust/api/camera.dart';
import 'package:zero_link/src/rust/api/deck.dart';
import 'package:zero_link/src/rust/api/checks.dart';
import 'package:zero_link/src/rust/api/guard.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/api/notices.dart';
import 'package:zero_link/src/rust/api/screen.dart';
import 'package:zero_link/src/rust/api/share.dart';
import 'package:zero_link/src/rust/api/hid.dart';
import 'package:zero_link/src/rust/api/system.dart';
import 'package:zero_link/src/rust/frb_generated.dart';
import 'package:zero_link/ssh/files.dart';
import 'package:zero_link/ssh/ssh.dart';
import 'package:zero_link/tray.dart';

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
  bool? shares,
  int minor = 3,
  bool wakes = false,
  LinkWay? way,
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
  shares: shares ?? connected,
  minor: connected ? minor : 0,
  wakes: wakes,
  way: way,
);

class FakeRust extends RustLibApi {
  /// Calls no test makes throw, so a new one in Rust doesn't break every test.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  late StreamController<LinkEvent> events;
  late StreamController<List<String>> viewers;
  late StreamController<ShareEvent> share;
  late List<PeerInfo> paired;
  late List<String> calls;
  late bool failStart, failConnect, failSave;
  String? pairError, failSend;
  late int codes, port;
  late bool locked;

  /// Of the view opened last, and what was sent to its other device.
  late StreamController<ViewEvent> view;
  final inputs = <ViewInput>[];

  /// Of Bluetooth, and what went through it.
  late StreamController<HidEvent> hid;
  final taps = <(ViewInput, HidPlace)>[];

  /// Whether controllers of other devices are possible here.
  bool controllerDriver = true;

  @override
  Future<bool> crateApiScreenHasControllerDriver() async => controllerDriver;

  /// Of the camera opened last, and what programs of this computer can get.
  late StreamController<CameraEvent> camera;
  late StreamController<List<String>> cameraUsers;
  late StreamController<String> cameraOffers;
  CameraOutlets outlets = allOutlets;
  static const allOutlets = CameraOutlets(
    camera: true,
    loopback: true,
    microphone: true,
  );

  @override
  Future<CameraOutlets> crateApiCameraCameraOutlets() async => outlets;
  @override
  Stream<List<String>> crateApiCameraWatchCameraUsers() => cameraUsers.stream;
  @override
  Stream<String> crateApiCameraWatchCameraOffers() => cameraOffers.stream;
  @override
  Stream<CameraEvent> crateApiCameraOpenCamera({
    required int textureId,
    required String fingerprint,
  }) {
    calls.add('openCamera ${fingerprint[0]}');
    camera = StreamController();
    return camera.stream;
  }

  @override
  Future<void> crateApiCameraShowCamera({
    required int textureId,
    CameraLens? lens,
    required bool large,
    required bool sound,
  }) async => calls.add(
    [
      'camera',
      if (lens case CameraLens(:final front, :final torch, :final turns)) ...[
        front ? 'front' : 'back',
        if (torch) 'torch',
        '$turns',
      ],
      if (large) 'large',
      if (sound) 'sound',
    ].join(' '),
  );

  @override
  Future<void> crateApiCameraCloseCamera({required int textureId}) async =>
      calls.add('closeCamera');
  @override
  Future<void> crateApiCameraOfferCamera({required String fingerprint}) async {
    calls.add('offerCamera ${fingerprint[0]}');
    if (pairError case final error?) throw AnyhowException(error);
  }

  @override
  void crateApiCameraStopCamera({required String fingerprint}) =>
      calls.add('stopCamera ${fingerprint[0]}');
  @override
  void crateApiCameraSetCameraInFront({required bool is_}) =>
      calls.add('inFront $is_');

  /// The name this device started with.
  String? startedAs;

  /// Holds connect() open until completed.
  Completer<void>? connectGate;

  void reset() {
    events = StreamController();
    viewers = StreamController.broadcast();
    share = StreamController();
    cameraUsers = StreamController.broadcast();
    cameraOffers = StreamController.broadcast();
    outlets = allOutlets;
    paired = [];
    calls = [];
    inputs.clear();
    taps.clear();
    scripts.clear();
    said.clear();
    stopped = Completer();
    controllerDriver = true;
    failStart = failConnect = failSave = locked = false;
    pairError = failSend = null;
    arrange = null;
    ownExtras = 0;
    ownExtrasOn = [];
    lacksSizes = false;
    extrasUnsupported = false;
    linux.clear();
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
  }) async => startedAs = deviceName;

  @override
  Future<void> crateApiLinkRename({required String name}) async =>
      calls.add('rename $name');

  @override
  Stream<LinkEvent> crateApiLinkEvents() => events.stream;

  @override
  Stream<ShareEvent> crateApiShareShareEvents({required String folder}) =>
      share.stream;

  @override
  Future<int> crateApiShareSendFiles({
    required String fingerprint,
    required List<String> paths,
  }) async {
    calls.add('send ${fingerprint[0]} ${paths.join(',')}');
    if (failSend case final error?) throw AnyhowException(error);
    return 1;
  }

  @override
  Future<void> crateApiShareAnswerFiles({
    required int id,
    required bool accept,
  }) async => calls.add('answer $id $accept');

  @override
  Future<void> crateApiShareCancelFiles({required int id}) async =>
      calls.add('cancel $id');

  ClipboardSent sentClipboard = ClipboardSent.sent;

  @override
  Future<ClipboardSent> crateApiShareSendClipboard({
    required String fingerprint,
  }) async {
    calls.add('clipboard ${fingerprint[0]}');
    return sentClipboard;
  }

  @override
  Future<bool> crateApiShareSendText({
    required String fingerprint,
    required String text,
  }) async {
    calls.add('text ${fingerprint[0]} $text');
    return true;
  }

  @override
  Future<bool> crateApiShareSendPicture({
    required String fingerprint,
    required List<int> png,
  }) async {
    calls.add('picture ${fingerprint[0]} $png');
    return true;
  }

  /// What a linked phone tells, by its fingerprint.
  final notices = <String, StreamController<NoticeEvent>>{};

  @override
  Stream<NoticeEvent> crateApiNoticesWatchNotices({
    required String fingerprint,
  }) => (notices[fingerprint] = StreamController()).stream;

  @override
  Future<bool> crateApiNoticesDismissNotice({
    required String fingerprint,
    required String id,
  }) async {
    calls.add('dismiss ${fingerprint[0]} $id');
    return id != 'gone';
  }

  @override
  Future<bool> crateApiNoticesAnswerNotice({
    required String fingerprint,
    required String id,
    required String text,
  }) async {
    calls.add('answer ${fingerprint[0]} $id $text');
    return true;
  }

  @override
  Future<void> crateApiShareCallOwner({
    required String title,
    required String text,
  }) async => calls.add('call $title');

  /// What a linked computer tells while its page is open.
  late StreamController<MediaState> media;
  late StreamController<SystemState> system;

  @override
  Stream<MediaState> crateApiSystemWatchMedia({required String fingerprint}) =>
      (media = StreamController()).stream;

  @override
  Stream<SystemState> crateApiSystemWatchSystem({
    required String fingerprint,
  }) => (system = StreamController()).stream;

  @override
  Future<void> crateApiSystemPressPlayerKey({
    required String fingerprint,
    required String player,
    required PlayerKey key,
  }) async {
    calls.add('press ${fingerprint[0]} $player $key');
    if (pairError case final error?) throw AnyhowException(error);
  }

  @override
  Future<void> crateApiSystemChangeVolume({
    required String fingerprint,
    required String program,
    required VolumeChange change,
  }) async => calls.add('volume ${fingerprint[0]} $program $change');

  @override
  Future<void> crateApiSystemSetPower({
    required String fingerprint,
    required PowerAction action,
  }) async => calls.add('power ${fingerprint[0]} ${action.name}');

  @override
  Future<void> crateApiSystemWake({required String fingerprint}) async =>
      calls.add('wake ${fingerprint[0]}');

  /// The program in front, as a linked computer tells a deck.
  late StreamController<String?> front;

  /// What a script asks for, by its text. It ends when [stopped] does, too.
  final scripts = <String, List<String>>{};
  final said = <String>[];
  Completer<void> stopped = Completer();

  @override
  Stream<String?> crateApiDeckWatchFront({required String fingerprint}) =>
      (front = StreamController()).stream;

  @override
  Future<void> crateApiDeckPressKeys({
    required String fingerprint,
    required List<int> usages,
  }) async {
    calls.add('keys ${fingerprint[0]} $usages');
    if (pairError case final error?) throw AnyhowException(error);
  }

  @override
  Future<void> crateApiDeckTypeText({
    required String fingerprint,
    required String text,
  }) async => calls.add('type ${fingerprint[0]} $text');

  @override
  Future<void> crateApiDeckOpenThere({
    required String fingerprint,
    required String what,
    required String arguments,
  }) async => calls.add('open ${fingerprint[0]} $what|$arguments');

  @override
  ScriptFailure? crateApiDeckCheckScript({required String script}) =>
      script.contains('wrong')
      ? const ScriptFailure(line: 2, why: "Expecting '}'")
      : null;

  @override
  Future<ScriptFailure?> crateApiDeckRunScript({
    required int run,
    required String fingerprint,
    required String script,
    required FutureOr<String> Function(String) act,
  }) async {
    for (final ask in scripts[script] ?? const <String>[]) {
      said.add(await act(ask));
      if (stopped.isCompleted) return null;
      if (said.last.isNotEmpty) return ScriptFailure(line: 1, why: said.last);
    }
    if (script == 'wait') await stopped.future;
    return null;
  }

  @override
  void crateApiDeckStopScript({required int run}) {
    calls.add('stop');
    if (!stopped.isCompleted) stopped.complete();
  }

  @override
  Stream<List<String>> crateApiScreenWatchViewers() => viewers.stream;

  @override
  void crateApiScreenStopViewer({required String fingerprint}) =>
      calls.add('stopViewer ${fingerprint[0]}');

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
  Future<void> crateApiLinkSetOutside({required bool wanted}) async =>
      calls.add('outside $wanted');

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
          'https://zerolink.yumistack.net/pair/?openExternalBrowser=1'
          '#h=192.168.1.20,10.8.0.2&p=$port&f=$fpOwn'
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
    events.add(LinkEvent.disconnected(fingerprint: fingerprint, lost: false));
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

  @override
  Stream<ViewEvent> crateApiScreenOpenView({
    required int textureId,
    required String fingerprint,
  }) {
    calls.add('openView ${fingerprint[0]}');
    view = StreamController();
    return view.stream;
  }

  @override
  void crateApiScreenCloseView({required int textureId}) =>
      calls.add('closeView');

  @override
  void crateApiScreenSetSound({required int textureId, int? wanted}) =>
      calls.add('setSound $wanted');

  /// What the other device says about its displays. Null for one that knows nothing of it.
  DisplayState Function(String display, DisplaySize? size)? arrange;

  @override
  Future<DisplayState> crateApiScreenArrangeDisplay({
    required int textureId,
    required String display,
    DisplaySize? size,
  }) async {
    final arrange = this.arrange;
    if (arrange == null) throw AnyhowException('stream closed');
    if (size != null) {
      calls.add('arrange $display ${size.width}x${size.height}@${size.hz}');
    }
    return arrange(display, size);
  }

  /// What a Linux desktop has.
  final linux = <LinuxNeed>{};

  /// Of a Windows PC.
  bool hevcExtension = true;

  @override
  Future<bool> crateApiChecksHasHevcExtension() async => hevcExtension;

  @override
  Future<bool> crateApiChecksLinuxHas({required LinuxNeed need}) async =>
      linux.contains(need);

  /// How many extra displays this device can have, and which are on. The driver can be there without any.
  int ownExtras = 0;
  List<int> ownExtrasOn = [];
  bool lacksSizes = false, extrasUnsupported = false, extraDriver = false;

  @override
  Future<OwnExtras> crateApiScreenOwnExtraDisplays({
    required bool add,
    String? remove,
  }) async {
    if (add) ownExtrasOn.add((ownExtrasOn.lastOrNull ?? 0) + 1);
    ownExtrasOn.removeWhere((n) => remove == '\\\\.\\DISPLAY$n');
    return OwnExtras(
      extra: extrasUnsupported
          ? ExtraDisplay.unsupported
          : ownExtras == 0 && !extraDriver
          ? ExtraDisplay.notInstalled
          : ownExtrasOn.isEmpty
          ? ExtraDisplay.absent
          : ExtraDisplay.present,
      displays: [
        for (final n in ownExtrasOn)
          OwnExtra(
            name: '\\\\.\\DISPLAY$n',
            label: 'Zero Link $n',
            width: 2048,
            height: 1536,
          ),
      ],
      spare: max(0, ownExtras - ownExtrasOn.length),
      lacksSizes: lacksSizes,
    );
  }

  /// The service for protected screens of this device.
  GuardState guard = const GuardState(
    possible: true,
    installed: false,
    devices: [],
  );
  bool guardAgreed = true;

  @override
  Future<GuardState> crateApiGuardGuardState() async => guard;

  @override
  Future<bool> crateApiGuardSetGuard({required bool wanted}) async {
    if (!guardAgreed) return false;
    final may = paired.where((p) => p.granted.view && p.granted.control);
    guard = GuardState(
      possible: true,
      installed: wanted,
      devices: [if (wanted) ...may.map((peer) => peer.fingerprint)],
    );
    return true;
  }

  @override
  void crateApiScreenUseProtectedScreen({
    required int textureId,
    required int number,
  }) => calls.add('useProtected $number');

  @override
  void crateApiScreenListDisplays({required int textureId}) =>
      calls.add('listDisplays');

  @override
  void crateApiScreenShowDisplay({
    required int textureId,
    required String display,
    required ViewSettings settings,
  }) => calls.add(
    'showDisplay $display ${settings.maxSize} ${settings.fps} '
    '${settings.bitsPerSecond ~/ 1000000}'
    '${settings.codec == ViewCodec.automatic ? '' : ' ${settings.codec.name}'}',
  );

  @override
  void crateApiScreenSendInput({
    required int textureId,
    required ViewInput input,
  }) => inputs.add(input);

  @override
  bool crateApiHidHidSupported() => true;

  @override
  Stream<HidEvent> crateApiHidStartHid() {
    calls.add('startHid');
    hid = StreamController();
    return hid.stream;
  }

  @override
  void crateApiHidStopHid() => calls.add('stopHid');

  @override
  void crateApiHidAnswerHid({required bool yes}) => calls.add('answerHid $yes');

  @override
  void crateApiHidSendHidInput({
    required ViewInput input,
    required HidPlace place,
  }) => taps.add((input, place));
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
  bool allowed = false, openOutside = false, userAgrees = true;

  @override
  Future<bool> isAllowed() async => allowed;
  @override
  Future<bool> isOpenOutside() async => openOutside;
  @override
  Future<void> allow({bool outside = false}) async {
    if (!userAgrees) return;
    allowed = true;
    openOutside = outside;
  }
}

mixin _FakeLink on SshLink {
  final said = <String>[];
  SshState _state = const SshConnected();
  @override
  SshState get state => _state;
  set state(SshState state) {
    _state = state;
    notifyListeners();
  }

  @override
  void trust(bool yes) => said.add('trust $yes');
  @override
  void answer(List<String>? answers) => said.add('answer $answers');
  @override
  void retry() => said.add('retry');
}

class FakeSession extends SshSession with _FakeLink {
  FakeSession(this.place);

  @override
  final SshPlace place;
  final _output = StreamController<SshOutput>();
  @override
  Stream<SshOutput> get output => _output.stream;

  void print(String text) =>
      _output.add(SshBytes(Uint8List.fromList(utf8.encode(text))));
  void resumed(SshResume kind) => _output.add(SshResumed(kind));

  String get typed => said.join();

  @override
  bool write(String text) {
    said.add(text);
    return true;
  }

  @override
  void resize(int columns, int rows) {}
}

/// Folders and their contents by path, for either side of a copy.
class FakeFiles extends SshFiles with _FakeLink {
  FakeFiles(this.place);

  @override
  final SshPlace place;
  final folders = <String, List<FileEntry>>{
    '/home/me': [
      entry('/home/me/www', FileKind.folder),
      entry('/home/me/notes.txt', FileKind.file, size: 1234),
      entry('/home/me/.profile', FileKind.file, size: 807),
      entry('/home/me/backup.tar', FileKind.file, size: 734003200),
    ],
    '/home/me/www': [entry('/home/me/www/index.html', FileKind.file)],
  };
  final copies = <FakeCopy>[];

  static FileEntry entry(String path, FileKind kind, {int size = 0}) =>
      FileEntry(
        path: path,
        name: utf8.decode(latin1.encode(path.split('/').last)),
        kind: kind,
        size: size,
        modified: DateTime(2026, 12, 20, 9, 14),
      );

  @override
  Future<String> home() async => '/home/me';
  @override
  Future<List<FileEntry>> list(String folder) async => List.of(
    folders[folder] ??
        (throw AnyhowException(
          'You may not open or change this file or folder\n$folder',
        )),
  );
  @override
  Future<void> createFolder(String path) async {
    folders[path] = [];
    folders[parent(path)]!.add(entry(path, FileKind.folder));
  }

  @override
  Future<void> rename(String from, String to) async => said.add('$from > $to');
  @override
  Future<void> remove(FileEntry entry) async =>
      folders[parent(entry.path)]!.removeWhere((e) => e.path == entry.path);
  @override
  SshCopy download(String from, String into) => _copy('$from > $into');
  @override
  SshCopy upload(String from, String into) => _copy('$from > $into');

  FakeCopy _copy(String what) {
    final copy = FakeCopy(what);
    copies.add(copy);
    return copy;
  }
}

class FakeTunnel extends SshTunnel with _FakeLink {
  FakeTunnel(this.forward, this.place);

  @override
  final SshForward forward;
  @override
  final SshPlace place;
  @override
  int? port;
  @override
  String? portError;
}

class FakeCopy extends SshCopy {
  FakeCopy(this.what);

  final String what;
  final runs = <bool>[];
  late StreamController<SshProgress> now;
  bool stopped = false, discarded = false, failDiscard = false;

  @override
  Stream<SshProgress> run({required bool overwrite}) {
    runs.add(overwrite);
    stopped = false;
    now = StreamController(onCancel: () => stopped = true);
    return now.stream;
  }

  @override
  Future<void> discard() async {
    if (failDiscard) throw AnyhowException('The SSH connection was closed');
    discarded = true;
  }
}

class FakeSsh extends SshBackend {
  @override
  final List<SshGroup> groups = [
    const SshGroup(
      id: 'prod',
      name: 'Production',
      settings: SshSettings(user: 'deploy', key: 'k1'),
    ),
    const SshGroup(id: 'db', name: 'Databases', parent: 'prod'),
    const SshGroup(id: 'home', name: 'Home lab'),
  ];

  @override
  final List<SshKey> keys = [fakeKey('k1', 'laptop')];
  @override
  final List<SshRan> history = [];

  @override
  Future<void> addHistory(SshRan ran) async => history
    ..remove(ran)
    ..insert(0, ran);

  @override
  Future<void> forgetHistory(String? text) async =>
      history.removeWhere((ran) => text == null || ran.text == text);

  @override
  SshKey? deviceKey = fakeKey('', '');
  @override
  final List<SshSnippet> snippets = [];
  @override
  final List<SshKnownHost> knownHosts = [];

  static SshKey fakeKey(String id, String name) => (
    id: id,
    name: name,
    kind: 'ssh-ed25519',
    fingerprint: 'SHA256:q7Zk0J8mT1vXc4LrB6uNwYpE2sHdGfAi9oKxQb5R${id}w',
    publicLine:
        'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGt3p0Vw7mQx9LkYh2sB4nR8cJfD6uTzE1aXoK5iN0q$id zero-link',
  );

  @override
  Future<SshSnippet> saveSnippet(SshSnippet snippet) async {
    final saved = SshSnippet(
      id: snippet.id.isEmpty ? 's${snippets.length}' : snippet.id,
      name: snippet.name,
      text: snippet.text,
      run: snippet.run,
    );
    snippets
      ..removeWhere((s) => s.id == saved.id)
      ..add(saved);
    notifyListeners();
    return saved;
  }

  @override
  Future<void> deleteSnippet(SshSnippet snippet) async {
    snippets.remove(snippet);
    notifyListeners();
  }

  SshKey _addKey(String name) {
    final key = fakeKey('k${keys.length + 1}', name);
    keys.add(key);
    notifyListeners();
    return key;
  }

  @override
  Future<SshKey> createKey(String name) async => _addKey(name);

  /// The passphrase of every key that is imported.
  String? passphrase;

  @override
  Future<SshKey> importKey(
    String name,
    String pem, {
    String? passphrase,
  }) async {
    if (this.passphrase != null && passphrase == null) {
      throw AnyhowException('This private key needs its passphrase');
    }
    if (this.passphrase != passphrase) {
      throw AnyhowException('The passphrase of this private key is wrong');
    }
    return _addKey(name);
  }

  @override
  Future<void> deleteKey(SshKey key) async {
    keys.remove(key);
    notifyListeners();
  }

  @override
  Future<void> forgetHost(SshKnownHost host) async {
    knownHosts.remove(host);
    notifyListeners();
  }

  SshConfig? config;
  final imported = <String>[];
  bool? importedKeys;
  List<({String file, String error})> notCopied = [];

  @override
  Future<SshConfig> readConfig([String? path]) async =>
      config ?? (throw AnyhowException('The file or folder does not exist'));
  @override
  Future<List<({String file, String error})>> importHosts(
    List<SshFound> hosts, {
    required bool withKeys,
  }) async {
    imported.addAll([for (final h in hosts) h.host.id]);
    importedKeys = withKeys;
    return notCopied;
  }

  @override
  final List<SshHost> hosts = [
    const SshHost(
      id: '1',
      name: 'web-1',
      addresses: [(host: 'web-1.example.com', port: 22)],
      tags: ['web'],
      os: 'ubuntu',
      settings: SshSettings(user: 'deploy'),
    ),
    const SshHost(
      id: '2',
      name: 'pg-main',
      addresses: [(host: '10.20.0.4', port: 2222)],
      group: 'db',
      tags: ['db'],
      os: 'debian',
      settings: SshSettings(hasPassword: true),
    ),
    const SshHost(
      id: '3',
      name: 'Raspberry Pi',
      addresses: [
        (host: '192.168.1.44', port: 22),
        (host: 'pi.example.net', port: 60022),
      ],
      group: 'home',
      os: 'raspbian',
      settings: SshSettings(user: 'pi'),
    ),
    const SshHost(
      id: '4',
      name: 'ThinkPad X1',
      addresses: [(host: '192.168.1.51', port: 22)],
      os: 'arch',
      settings: SshSettings(user: 'boss'),
    ),
    const SshHost(
      id: '5',
      name: 'เครื่องสำรองข้อมูล',
      addresses: [(host: 'fd00::9', port: 22)],
      tags: ['db', 'backup'],
      os: 'fedora',
      settings: SshSettings(user: 'backup'),
    ),
    const SshHost(
      id: '6',
      name: 'build-win',
      addresses: [(host: 'build.example.com', port: 22)],
      os: 'windows',
      settings: SshSettings(user: 'ci'),
    ),
    const SshHost(
      id: '7',
      name: 'edge router',
      addresses: [(host: '192.168.1.1', port: 22)],
    ),
  ];

  @override
  final List<FakeSession> sessions = [];

  /// Passwords as they were saved, which the app can't read back.
  final passwords = <String, String?>{};
  bool failSave = false;

  @override
  Future<SshHost> saveHost(SshHost host, {String? password}) async {
    if (failSave) throw AnyhowException('disk full');
    passwords[host.name] = password;
    final saved = SshHost(
      id: host.id.isEmpty ? 'new' : host.id,
      name: host.name,
      addresses: host.addresses,
      group: host.group,
      tags: host.tags,
      os: host.os,
      settings: host.settings,
    );
    final at = hosts.indexWhere((h) => h.id == host.id);
    at < 0 ? hosts.add(saved) : hosts[at] = saved;
    notifyListeners();
    return saved;
  }

  @override
  Future<void> deleteHost(SshHost host) async {
    hosts.remove(host);
    notifyListeners();
  }

  @override
  Future<SshGroup> saveGroup(SshGroup group, {String? password}) async {
    groups
      ..removeWhere((g) => g.id == group.id)
      ..add(group);
    notifyListeners();
    return group;
  }

  @override
  Future<void> deleteGroup(SshGroup group) async {
    groups.remove(group);
    notifyListeners();
  }

  @override
  FakeSession open(SshPlace place) {
    final session = FakeSession(place);
    sessions.add(session);
    notifyListeners();
    return session;
  }

  @override
  void close(SshLink link) {
    closed.add(link);
    sessions.remove(link);
    tunnels.remove(link);
    notifyListeners();
  }

  @override
  void wake() {}

  @override
  final List<SshForward> forwards = [];
  @override
  final List<FakeTunnel> tunnels = [];

  @override
  Future<SshForward> saveForward(SshForward forward) async {
    if (failSave) throw AnyhowException('disk full');
    final saved = SshForward(
      id: forward.id.isEmpty ? 'f${forwards.length}' : forward.id,
      name: forward.name,
      through: forward.through,
      kind: forward.kind,
      port: forward.port,
      to: forward.to,
    );
    forwards
      ..removeWhere((f) => f.id == saved.id)
      ..add(saved);
    notifyListeners();
    return saved;
  }

  @override
  Future<void> deleteForward(SshForward forward) async {
    forwards.remove(forward);
    notifyListeners();
  }

  @override
  void start(SshForward forward, SshPlace through) {
    tunnels.add(FakeTunnel(forward, through));
    notifyListeners();
  }

  final files = <FakeFiles>[];
  final closed = <SshLink>[];

  @override
  FakeFiles openFiles(SshPlace place) {
    final opened = FakeFiles(place);
    files.add(opened);
    return opened;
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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('zl_video'),
          (call) async => call.method == 'create' ? 1 : null,
        );
  });
  tearDown(() => dataDir.deleteSync(recursive: true));
}

Future<AppState> pumpApp(
  WidgetTester tester,
  Size size, {
  Firewall? firewall,
  SshBackend? ssh,
  Background? background,
  Tray? tray,
  ExtraDisplayDriver? extraDisplay,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = AppState(
    isMobile: size != desktop,
    firewall: firewall,
    permissions: Permission.values.toSet(),
    background: background,
    tray: tray,
    extraDisplay: extraDisplay,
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
