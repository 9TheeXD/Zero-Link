import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:zl_video/zl_video.dart';

import '../app_state.dart';
import '../background.dart';
import '../l10n/l10n.dart';
import '../share.dart' show Sharing;
import '../src/rust/api/camera.dart';
import '../src/rust/api/link.dart' show DeviceOs;
import '../src/rust/api/screen.dart' show ViewEnd, ViewEvent;
import '../src/rust/api/screen.dart' as view;
import '../src/rust/api/share.dart' show callOwner;

/// Whether [peer] can use the camera of a phone, which only phones cannot.
bool usesCameras(Peer peer) =>
    peer.os != DeviceOs.android && peer.os != DeviceOs.ios;

/// On the phone: who has its camera or microphone.
String cameraUserLine(L10n l10n, Peer user) => l10n.cameraUsedBy(user.name);

/// Phones as cameras: on a computer the one it uses, on a phone the computers that use it.
class Cameras extends ChangeNotifier {
  Cameras(this._state);

  static const _screen = MethodChannel('zero_link/screen');

  final AppState _state;

  /// The phone that this computer uses, also after its page is closed.
  PhoneCamera? current;

  /// A phone that offers itself, until its owner here has answered.
  Peer? offer;

  List<String> _users = const [];

  /// The computers that use this phone now.
  List<Peer> get users => [
    for (final peer in _state.peers)
      if (_users.contains(peer.fingerprint)) peer,
  ];

  StreamSubscription<Object>? _events;
  AppLifecycleListener? _lifecycle;

  void start() {
    if (_state.isMobile) {
      _events = watchCameraUsers().listen((users) {
        _users = users;
        // Its camera ends when an iPhone locks itself. Android goes on.
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          _screen.invokeMethod<void>('keepOn', users.isNotEmpty).ignore();
        }
        notifyListeners();
      });
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        _lifecycle = AppLifecycleListener(
          onHide: () => setCameraInFront(is_: false),
          onShow: () => setCameraInFront(is_: true),
        );
      }
    } else {
      _events = watchCameraOffers().listen(_onOffer);
    }
  }

  void _onOffer(String fingerprint) {
    final peer = _state.peers
        .where((peer) => peer.fingerprint == fingerprint)
        .firstOrNull;
    if (peer == null || offer != null || current?.peer == peer) return;
    offer = peer;
    if (!Sharing.inFront) {
      final l10n = Background.l10nFor(_state.language);
      callOwner(
        title: l10n.cameraOffered(peer.name),
        text: l10n.cameraOfferedHow,
      ).ignore();
    }
    notifyListeners();
  }

  void answered() {
    offer = null;
    notifyListeners();
  }

  /// The camera of [peer], which takes the place of another phone.
  PhoneCamera use(Peer peer) {
    if (current case final now? when now.peer == peer) return now;
    current?.dispose();
    final camera = current = PhoneCamera(_state, peer);
    camera.addListener(notifyListeners);
    notifyListeners();
    return camera;
  }

  void close() {
    current?.dispose();
    current = null;
    notifyListeners();
  }

  /// Takes camera and microphone of this phone from [user] at once, or from everybody.
  void stop([Peer? user]) {
    for (final fingerprint in [
      ?user?.fingerprint,
      if (user == null) ..._users,
    ]) {
      stopCamera(fingerprint: fingerprint);
    }
  }

  @override
  void dispose() {
    _events?.cancel();
    _lifecycle?.dispose();
    current?.dispose();
    super.dispose();
  }
}

enum CameraPhase {
  /// Camera and microphone are both switched off.
  off,
  opening,
  running,
  lost,
  ended,
}

/// Camera and microphone of the phone [peer], for the programs of this computer.
class PhoneCamera extends ChangeNotifier {
  PhoneCamera(this._state, this.peer) {
    unawaited(_start());
  }

  final AppState _state;
  final Peer peer;

  VideoTexture? texture;
  CameraPhase phase = CameraPhase.opening;

  /// Why, once [phase] is ended.
  ViewEnd? end;
  String detail = '';

  bool camera = true, microphone = false;
  bool front = false, torch = false, large = false;

  /// Quarter turns clockwise.
  int turns = 0;

  /// Of the picture. Null until the first one.
  Size? size;

  /// The first picture should be here by now. The phone may be asking its owner, or be one with an older
  /// version that does not say what is wrong.
  bool overdue = false;
  Timer? _patience;

  /// Why programs do not get it. Empty when they do, null while that is not known.
  String? cameraError, microphoneError;

  /// What the phone has.
  Set<String> _sources = const {};
  StreamSubscription<CameraEvent>? _events;
  Timer? _retry;
  bool _closed = false;

  /// Until then Rust may still draw to [texture].
  Future<void> _gone = Future.value();

  bool get hasTorch => !front && _sources.contains('back torch');
  bool get hasBoth => _sources.containsAll(const ['front', 'back']);

  Future<void> _start() async {
    try {
      final created = await VideoTexture.create();
      if (_closed) return await created.dispose();
      texture = created;
      open();
    } catch (e) {
      if (!_closed) _finish(ViewEnd.failed, errorText(e));
    }
  }

  void open() {
    if (_closed) return;
    final texture = this.texture;
    if (texture == null) {
      unawaited(_start());
      return;
    }
    if (phase != CameraPhase.lost) phase = CameraPhase.opening;
    _sources = const {};
    size = null;
    _wait();
    _events?.cancel();
    _events = openCamera(
      textureId: texture.id,
      fingerprint: peer.fingerprint,
    ).listen(_onEvent);
    notifyListeners();
  }

  /// Changes what the phone sends.
  void set({
    bool? camera,
    bool? microphone,
    bool? front,
    bool? torch,
    bool? large,
    int? turns,
  }) {
    this.camera = camera ?? this.camera;
    this.microphone = microphone ?? this.microphone;
    this.front = front ?? this.front;
    this.torch = torch ?? this.torch;
    this.large = large ?? this.large;
    this.turns = turns ?? this.turns;
    if (camera == true) {
      cameraError = null;
      _wait();
    }
    if (microphone == true) microphoneError = null;
    if (!this.camera && !this.microphone) {
      _stop();
      phase = CameraPhase.off;
    } else if (phase == CameraPhase.off) {
      return open();
    } else if (phase == CameraPhase.running) {
      _show();
    }
    notifyListeners();
  }

  void _wait() {
    _patience?.cancel();
    overdue = false;
    _patience = Timer(const Duration(seconds: 8), () {
      overdue = true;
      notifyListeners();
    });
  }

  void _show() => showCamera(
    textureId: texture!.id,
    lens: camera
        ? CameraLens(front: front, torch: torch && hasTorch, turns: turns)
        : null,
    large: large,
    sound: microphone,
  ).ignore();

  void _onEvent(CameraEvent event) {
    switch (event) {
      case CameraEvent_Camera(:final error):
        cameraError = error;
      case CameraEvent_Microphone(:final error):
        microphoneError = error;
      case CameraEvent_View(:final event):
        return _onView(event);
    }
    notifyListeners();
  }

  void _onView(ViewEvent event) {
    switch (event) {
      case view.ViewEvent_Displays(:final displays):
        _sources = {for (final source in displays) source.id};
        if (phase == CameraPhase.running) break;
        if (!_sources.contains(front ? 'front' : 'back')) front = !front;
        phase = CameraPhase.running;
        _show();
      case view.ViewEvent_Resized(:final width, :final height):
        size = Size(width.toDouble(), height.toDouble());
        _patience?.cancel();
      case view.ViewEvent_Ended(reason: ViewEnd.linkLost):
        _stop();
        phase = CameraPhase.lost;
        _retry = Timer(const Duration(seconds: 1), _relink);
      case view.ViewEvent_Ended(:final reason, :final detail):
        return _finish(reason, detail);
      default:
        return;
    }
    notifyListeners();
  }

  Future<void> _relink() async {
    if (peer.dialable && peer.status == PeerStatus.disconnected) {
      await _state.connect(peer);
    }
    if (_closed || phase != CameraPhase.lost) return;
    if (peer.status == PeerStatus.connected) {
      open();
    } else if (peer.connectError == forgottenThere) {
      _finish(ViewEnd.linkLost, '');
    } else {
      _retry = Timer(const Duration(seconds: 1), _relink);
    }
  }

  void _finish(ViewEnd reason, String detail) {
    _stop();
    phase = CameraPhase.ended;
    end = reason;
    this.detail = detail;
    notifyListeners();
  }

  /// Programs lose camera and microphone too.
  void _stop() {
    _retry?.cancel();
    _patience?.cancel();
    _events?.cancel();
    _events = null;
    size = null;
    cameraError = microphoneError = null;
    if (texture case final texture?) {
      _gone = closeCamera(textureId: texture.id).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _closed = true;
    _stop();
    if (texture case final texture?) _gone.whenComplete(texture.dispose);
    super.dispose();
  }
}
