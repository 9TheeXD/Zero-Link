import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:zl_video/zl_video.dart';

import '../app_state.dart';
import '../src/rust/api/hid.dart';
import '../src/rust/api/link.dart' show DeviceOs;
import '../src/rust/api/screen.dart';
import '../ssh/key_bar.dart' show latinKey;
import '../ssh/terminal.dart' show Sticky;

enum ViewPhase { opening, showing, lost, ended }

/// USB HID usages, keyboard page.
abstract final class Keys {
  static const enter = 0x28, escape = 0x29, backspace = 0x2a, tab = 0x2b;
  static const f1 = 0x3a, delete = 0x4c;
  static const right = 0x4f, left = 0x50, down = 0x51, up = 0x52;
  static const control = 0xe0, shift = 0xe1, alt = 0xe2, win = 0xe3;

  static const _symbols = ' -=[]\\';
  static const _moreSymbols = ";'`,./";

  /// The key that has this character on a US or Thai keyboard, for shortcuts.
  static int? of(String text) {
    final character = latinKey(text);
    final code = character.toLowerCase().codeUnits.single;
    if (code >= 0x61 && code <= 0x7a) return 0x04 + code - 0x61;
    if (code >= 0x31 && code <= 0x39) return 0x1e + code - 0x31;
    if (code == 0x30) return 0x27;
    final symbol = _symbols.indexOf(character);
    if (symbol >= 0) return 0x2c + symbol;
    final more = _moreSymbols.indexOf(character);
    return more < 0 ? null : 0x33 + more;
  }
}

class RemoteCursor {
  const RemoteCursor(this.position, this.visible, this.image, this.hotspot);

  /// In pixels of the shared display.
  final ui.Offset position, hotspot;
  final bool visible;

  /// Null until the first one arrives.
  final ui.Image? image;
}

/// The screen of [peer], from opening its page to closing it.
class RemoteScreen extends ChangeNotifier {
  RemoteScreen(this.state, this.peer)
    : _allowed = peer.allowed.view,
      _controlled = peer.allowed.control {
    state.addListener(_onState);
    _start();
  }

  final AppState state;
  final Peer peer;

  VideoTexture? texture;
  ViewPhase phase = ViewPhase.opening;

  /// Why, once [phase] is ended.
  ViewEnd? end;
  String detail = '';

  List<ViewDisplay> displays = const [];
  ViewDisplay? display;

  /// Of the picture, which can be smaller than the display.
  ui.Size? size;
  ViewEvent_Stats? stats;

  /// What the shown display can be, and which extra ones there are. Null while this device may not
  /// change that.
  DisplayState? arranged;

  /// While something there changes.
  bool arranging = false;

  /// Why the last change was not made.
  String? arrangeError;

  /// The sizes chosen here by display. Null follows the size of this device.
  final _chosen = <String, DisplaySize?>{};
  DisplaySize? _device;
  Timer? _fitting;

  /// The extra display that this view is. It goes when the link does, and comes back with it.
  String? _extra;

  /// A display to show as soon as it is listed.
  String? _next;

  /// The system there just kept input from Zero Link.
  bool inputBlocked = false;

  /// The number of the protected screen that is on there, or 0, and of the one that the person here
  /// agreed to use.
  int protected = 0, _used = 0;
  bool get usesProtected => protected != 0 && protected == _used;

  void useProtected() {
    _used = protected;
    useProtectedScreen(textureId: texture!.id, number: protected);
    notifyListeners();
  }

  final cursor = ValueNotifier<RemoteCursor?>(null);

  /// Modifiers that are not off. A locked one is held down on the other device.
  final sticky = <int, Sticky>{};
  List<int> _dragging = const [];

  /// Held on a real mouse and keyboard.
  final _pressed = <MouseButton>{};
  final _heldKeys = <int>{};

  StreamSubscription<ViewEvent>? _events;
  Timer? _retry, _unblock;
  bool _closed = false, _hidden = false, _asked = false;
  bool _allowed, _controlled;

  /// iOS lets no app tap or type, so this device does it as a Bluetooth device.
  late final overBluetooth = peer.os == DeviceOs.ios;

  /// How far that is. Null while it is not used.
  HidEvent? bluetooth;
  StreamSubscription<HidEvent>? _bluetooth;

  /// Whether a click there is one of a finger, or of a mouse.
  bool asFinger = true;

  bool get canControl =>
      phase == ViewPhase.showing &&
      peer.allowed.control &&
      (!overBluetooth || bluetooth is HidEvent_Connected);

  /// Devices before 0.3 cannot read these.
  bool get takesFingers =>
      canControl &&
      peer.minor >= 3 &&
      const {
        DeviceOs.windows,
        DeviceOs.linux,
        DeviceOs.android,
      }.contains(peer.os);
  bool get takesPens => takesFingers && peer.os != DeviceOs.android;
  bool get takesControllers => takesPens;

  void Function(int pad, int heavy, int light)? onRumble;

  /// The other device needs something before it can have a controller.
  VoidCallback? onNoController;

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
    final texture = this.texture;
    if (_closed || _hidden) return;
    if (texture == null) {
      phase = ViewPhase.opening;
      notifyListeners();
      _start();
      return;
    }
    _retry?.cancel();
    _events?.cancel();
    // Until it shows something again, a lost link stays lost for the user.
    if (phase != ViewPhase.lost) phase = ViewPhase.opening;
    _asked = false;
    protected = _used = 0;
    _events = openView(
      textureId: texture.id,
      fingerprint: peer.fingerprint,
    ).listen(_onEvent);
    notifyListeners();
  }

  void _onEvent(ViewEvent event) {
    switch (event) {
      case ViewEvent_Displays(:final displays):
        if (displays.isEmpty) return _finish(ViewEnd.failed, 'No display');
        this.displays = displays;
        final wanted = displays.any((d) => d.id == _next) ? _next : display?.id;
        if (wanted == _next) _next = null;
        final next = displays.firstWhere(
          (d) => d.id == wanted,
          orElse: () => displays.firstWhere(
            (d) => d.primary,
            orElse: () => displays.first,
          ),
        );
        if (!_asked || next.id != display?.id) return show(next);
        display = next;
      case ViewEvent_Resized(:final width, :final height):
        // The display may have a new resolution, which places the cursor.
        if (phase == ViewPhase.showing || overBluetooth) {
          listDisplays(textureId: texture!.id);
        }
        size = ui.Size(width.toDouble(), height.toDouble());
        final first = phase != ViewPhase.showing;
        phase = ViewPhase.showing;
        _setSound();
        if (first) _arrangeAgain();
      case ViewEvent_Cursor():
        unawaited(_moveCursor(event));
        return;
      case ViewEvent_Stats():
        stats = event;
        // Turned upside down it has the same size, but another place for each tap.
        if (overBluetooth && canControl) listDisplays(textureId: texture!.id);
      case ViewEvent_InputBlocked():
        inputBlocked = true;
        _unblock?.cancel();
        _unblock = Timer(const Duration(seconds: 6), () {
          inputBlocked = false;
          notifyListeners();
        });
      case ViewEvent_Protected(:final number):
        protected = number;
      case ViewEvent_Rumble(:final pad, :final heavy, :final light):
        onRumble?.call(pad, heavy, light);
        return;
      case ViewEvent_NoController():
        onNoController?.call();
        return;
      case ViewEvent_Ended(reason: ViewEnd.linkLost):
        _stop();
        phase = ViewPhase.lost;
        _retryAfter(const Duration(milliseconds: 300));
      case ViewEvent_Ended(:final reason, :final detail):
        return _finish(reason, detail);
    }
    notifyListeners();
  }

  void show(ViewDisplay next) {
    display = next;
    _asked = true;
    _showDisplay();
    if (phase == ViewPhase.showing) _arrangeAgain();
    notifyListeners();
  }

  void _showDisplay() => showDisplay(
    textureId: texture!.id,
    display: display!.id,
    settings: ViewSettings(
      maxSize: state.quality(Quality.size),
      fps: state.quality(Quality.fps),
      bitsPerSecond: state.quality(Quality.picture) * 1000000,
      codec: ViewCodec.values[state.quality(Quality.codec)],
    ),
  );

  void _setSound() => setSound(
    textureId: texture!.id,
    wanted: state.sound ? state.quality(Quality.sound) * 1000 : null,
  );

  void setQuality(Quality of, int value) {
    state.setQuality(of, value);
    if (phase != ViewPhase.showing) return;
    of == Quality.sound ? _setSound() : _showDisplay();
  }

  /// Whether the shown display follows the size of this device.
  bool get fits =>
      _chosen.containsKey(display?.id) && _chosen[display?.id] == null;

  DisplaySize? _sizeFor(String? display) =>
      _chosen.containsKey(display) ? _chosen[display] ?? _device : null;

  void setFits(bool on) {
    final id = display!.id;
    // Off leaves it as it is now.
    final now = arranged?.current;
    if (!on && now == null) return;
    _chosen[id] = on ? null : now;
    on ? _arrange(size: _device) : notifyListeners();
  }

  Future<void> resize(DisplaySize size) {
    _chosen[display!.id] = size;
    return _arrange(size: size);
  }

  /// How large a display would have to be to fill this device, at every change of that.
  void setDevice(DisplaySize device) {
    if (_device == device) return;
    _device = device;
    if (!fits) return;
    // Turning a phone and dragging a window go through many sizes.
    _fitting?.cancel();
    _fitting = Timer(const Duration(milliseconds: 500), () {
      if (fits) _arrange(size: _device);
    });
  }

  /// Whether another extra display can be asked for. Devices before 0.2.1 have one at most.
  bool get canAdd => switch (arranged) {
    null || DisplayState(extra: ExtraDisplay.unsupported) => false,
    DisplayState(extra: ExtraDisplay.present, :final extras) =>
      extras.isNotEmpty,
    _ => true,
  };

  /// The extra display that can be taken away: the shown one. Devices before 0.2.1 do not say which
  /// one that is.
  String? get removable => switch (arranged) {
    DisplayState(extra: ExtraDisplay.present, :final extras)
        when extras.isEmpty || extras.contains(display?.id) =>
      display?.id,
    _ => null,
  };

  /// Takes the shown extra display away, and looks at another one.
  Future<void> removeExtra() async {
    final id = removable;
    if (id == null) return;
    _next = null;
    _extra = null;
    // The main one, if nobody else is looking at it.
    final others = arranged!.extras.isEmpty
        ? displays
        : displays.where((d) => d.id != id);
    if (others.isEmpty) return;
    final other = others.firstWhere(
      (d) => d.primary,
      orElse: () => others.first,
    );
    if (other.id != id) show(other);
    await _arrange(remove: id);
    // That was about the one that is gone.
    final error = arrangeError;
    await _arrange();
    arrangeError ??= error;
    if (phase == ViewPhase.showing) listDisplays(textureId: texture!.id);
  }

  /// With another display there, this device becomes its screen.
  Future<void> addExtra() async {
    await _arrange(size: _device, add: true);
    final id = arranged?.display;
    if (arrangeError != null || id == null || _closed) return;
    _chosen.putIfAbsent(id, () => null);
    _extra = id;
    _next = id;
    if (phase == ViewPhase.showing) listDisplays(textureId: texture!.id);
  }

  /// Nothing of it outlasts a view there, and only the shown display is asked about.
  void _arrangeAgain() {
    final id = _extra;
    if (id == null || displays.any((d) => d.id == id)) {
      _arrange(size: _sizeFor(display?.id));
    } else {
      addExtra();
    }
  }

  Future<void> _arrange({
    DisplaySize? size,
    bool add = false,
    String? remove,
  }) async {
    final texture = this.texture;
    if (!canControl || overBluetooth || texture == null) {
      arranged = null;
      return;
    }
    final asked = display!.id;
    arranging = true;
    arrangeError = null;
    notifyListeners();
    DisplayState? answer;
    try {
      answer = await arrangeDisplay(
        textureId: texture.id,
        display: remove ?? asked,
        size: size,
        extra: add ? true : (remove == null ? null : false),
      );
    } catch (e) {
      // One from before this could be asked says nothing, and then nothing is offered.
      if (arranged != null) arrangeError = errorText(e);
    }
    if (_closed) return;
    arranging = false;
    if (answer != null) {
      arrangeError = answer.error.isEmpty ? null : answer.error;
      // Another one may be shown by now.
      if (add || remove == null && display?.id == asked) arranged = answer;
      if (size != null && phase == ViewPhase.showing) {
        listDisplays(textureId: texture.id);
      }
    }
    notifyListeners();
  }

  void toggleSound() {
    state.setSound(!state.sound);
    _setSound();
  }

  void _stop() {
    _events?.cancel();
    _events = null;
    sticky.clear();
    stats = null;
    arranged = null;
    arranging = false;
    _fitting?.cancel();
  }

  void _finish(ViewEnd reason, String detail) {
    _stop();
    phase = ViewPhase.ended;
    end = reason;
    this.detail = detail;
    notifyListeners();
  }

  void _retryAfter(Duration wait) {
    _retry?.cancel();
    _retry = Timer(wait, _relink);
  }

  Future<void> _relink() async {
    if (peer.dialable) await state.connect(peer);
    if (_closed || _hidden || phase != ViewPhase.lost) return;
    if (peer.status == PeerStatus.connected) {
      open();
    } else if (peer.connectError == forgottenThere) {
      _finish(ViewEnd.linkLost, '');
    } else {
      _retryAfter(const Duration(seconds: 1));
    }
  }

  void _onState() {
    if (!peer.allowed.control) sticky.clear();
    final wasAllowed = _allowed;
    _allowed = peer.allowed.view;
    if (phase == ViewPhase.ended &&
        end == ViewEnd.notAllowed &&
        _allowed &&
        !wasAllowed) {
      open();
    } else {
      final controlled = peer.allowed.control;
      if (controlled != _controlled) {
        _controlled = controlled;
        controlled && phase == ViewPhase.showing
            ? _arrangeAgain()
            : arranged = null;
      }
      notifyListeners();
    }
  }

  void startBluetooth() {
    stopBluetooth();
    _bluetooth = startHid().listen((event) {
      bluetooth = event;
      notifyListeners();
    });
    notifyListeners();
  }

  void answerBluetooth(bool yes) {
    // Until it connects or is refused.
    bluetooth = null;
    answerHid(yes: yes);
    notifyListeners();
  }

  void stopBluetooth() {
    if (_bluetooth == null) return;
    _bluetooth?.cancel();
    _bluetooth = bluetooth = null;
    stopHid();
  }

  void useAsFinger(bool finger) {
    releaseAll();
    asFinger = finger;
    notifyListeners();
  }

  /// Nothing is sent to a phone in a pocket.
  void onHide() {
    _hidden = true;
    _retry?.cancel();
    releaseAll();
    stopBluetooth();
    _stop();
    if (texture case final texture?) closeView(textureId: texture.id);
  }

  void onShow() {
    _hidden = false;
    if (phase == ViewPhase.ended) return;
    phase = ViewPhase.opening;
    open();
  }

  @override
  void dispose() {
    _closed = true;
    state.removeListener(_onState);
    _retry?.cancel();
    _unblock?.cancel();
    releaseAll();
    stopBluetooth();
    _stop();
    if (texture case final texture?) {
      closeView(textureId: texture.id);
      texture.dispose();
    }
    cursor.value?.image?.dispose();
    cursor.dispose();
    super.dispose();
  }

  Future<void> _moveCursor(ViewEvent_Cursor event) async {
    final position = ui.Offset(event.x.toDouble(), event.y.toDouble());
    final before = cursor.value;
    cursor.value = RemoteCursor(
      position,
      event.visible,
      before?.image,
      before?.hotspot ?? ui.Offset.zero,
    );
    final shape = event.image;
    if (shape == null || shape.width == 0 || shape.height == 0) return;
    final image = await _decode(shape);
    if (_closed) return image.dispose();
    final now = cursor.value;
    cursor.value = RemoteCursor(
      now?.position ?? position,
      now?.visible ?? event.visible,
      image,
      ui.Offset(shape.hotspotX.toDouble(), shape.hotspotY.toDouble()),
    );
    now?.image?.dispose();
  }

  static Future<ui.Image> _decode(CursorImage shape) {
    // The engine takes these bytes as already multiplied by their alpha.
    final pixels = Uint8List.fromList(shape.rgba);
    for (var i = 0; i < pixels.length; i += 4) {
      final alpha = pixels[i + 3];
      for (var c = i; c < i + 3; c++) {
        pixels[c] = pixels[c] * alpha ~/ 255;
      }
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      shape.width,
      shape.height,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }

  void _send(ViewInput input) {
    if (!canControl) return;
    if (!overBluetooth) return sendInput(textureId: texture!.id, input: input);
    final display = this.display!;
    // `crates/core-media/src/ios/broadcast.rs` names it after how far it is turned.
    final turned = int.tryParse(display.name.split(' ').last) ?? 0;
    sendHidInput(
      input: input,
      place: HidPlace(
        turns: turned ~/ 90 % 4,
        width: display.width,
        height: display.height,
        touch: asFinger,
      ),
    );
  }

  void _key(int usage, bool down) =>
      _send(ViewInput.key(usage: usage, down: down));

  void moveBy(ui.Offset pixels) =>
      _send(ViewInput.move(dx: pixels.dx, dy: pixels.dy));

  /// To a place in pixels of the display.
  void moveTo(ui.Offset place) {
    final display = this.display;
    if (display == null) return;
    final (x, y) = _parts(place, display);
    _send(ViewInput.moveTo(display: display.id, x: x, y: y));
  }

  static (int, int) _parts(ui.Offset place, ViewDisplay display) {
    int part(double at, int whole) =>
        (at / whole * 65535).round().clamp(0, 65535);
    return (part(place.dx, display.width), part(place.dy, display.height));
  }

  /// All fingers that are down, by their number below 10. One that is missing was lifted.
  void touch(Map<int, ui.Offset> places) {
    final display = this.display;
    if (display == null || !takesFingers) return;
    _send(
      ViewInput.touch(
        display: display.id,
        fingers: [
          for (final MapEntry(key: id, value: place) in places.entries)
            if (_parts(place, display) case (final x, final y))
              ViewFinger(id: id, x: x, y: y),
        ],
      ),
    );
  }

  /// Null once the pen is away. [at] is in pixels of the display.
  void pen(PointerEvent? event, [ui.Offset at = ui.Offset.zero]) {
    final display = this.display;
    if (display == null || !takesPens) return;
    ViewPen? pen;
    if (event != null) {
      final (x, y) = _parts(at, display);
      final range = event.pressureMax - event.pressureMin;
      final pressure = range > 0
          ? (event.pressure - event.pressureMin) / range
          : 1.0;
      final (tiltX, tiltY) = penTilt(event.tilt, event.orientation);
      pen = ViewPen(
        x: x,
        y: y,
        pressure: event.down ? (pressure * 1024).round().clamp(1, 1024) : 0,
        tiltX: tiltX,
        tiltY: tiltY,
        eraser: event.kind == PointerDeviceKind.invertedStylus,
        button: event.buttons & kPrimaryStylusButton != 0,
      );
    }
    _send(ViewInput.pen(display: display.id, pen: pen));
  }

  /// All of a controller. Null once it is gone.
  void pad(int id, ViewPad? pad) {
    if (takesControllers) _send(ViewInput.pad(id: id, pad: pad));
  }

  void scroll(ui.Offset notches) =>
      _send(ViewInput.scroll(dx: notches.dx, dy: notches.dy));

  /// A button of a real mouse. Letting go of one that is not held any more says nothing.
  void press(MouseButton button, bool down) {
    if (down ? _pressed.add(button) : _pressed.remove(button)) {
      _send(ViewInput.button(button: button, down: down));
    }
  }

  static const _mouseButtons = {
    kPrimaryButton: MouseButton.left,
    kSecondaryButton: MouseButton.right,
    kMiddleMouseButton: MouseButton.middle,
    kBackMouseButton: MouseButton.back,
    kForwardMouseButton: MouseButton.forward,
  };

  /// The buttons of a mouse, as Flutter had them and has them now: of several held ones, only the
  /// first and the last make their own down and up events.
  void changeButtons(int before, int now) {
    for (final MapEntry(key: bit, value: button) in _mouseButtons.entries) {
      if ((before ^ now) & bit != 0) press(button, now & bit != 0);
    }
  }

  void click(MouseButton button) {
    final armed = _pressArmed();
    _send(ViewInput.button(button: button, down: true));
    _send(ViewInput.button(button: button, down: false));
    _releaseArmed(armed);
  }

  void startDrag() {
    _dragging = _pressArmed();
    _send(const ViewInput.button(button: MouseButton.left, down: true));
  }

  void endDrag() {
    _send(const ViewInput.button(button: MouseButton.left, down: false));
    _releaseArmed(_dragging);
  }

  void tapKey(int usage) {
    final armed = _pressArmed();
    _key(usage, true);
    _key(usage, false);
    _releaseArmed(armed);
  }

  /// On Android, which takes Alt+Tab for it.
  void showRecents() {
    _key(Keys.alt, true);
    _key(Keys.tab, true);
    _key(Keys.tab, false);
    _key(Keys.alt, false);
  }

  /// A key of a real keyboard, which tells itself when it is let go. Down again is a repeat, and one
  /// that never went down there, as in a shortcut of this app, is not let go there.
  void pressKey(int usage, bool down) {
    if (down) {
      _heldKeys.add(usage);
    } else if (!_heldKeys.remove(usage)) {
      return;
    }
    _key(usage, down);
  }

  /// When the mouse and keyboard go elsewhere, which then hears of them being let go.
  void releaseHeld() {
    if (_pressed.isNotEmpty || _heldKeys.isNotEmpty) releaseAll();
  }

  /// Finished text. With a modifier it is a shortcut, so it goes as keys.
  void type(String text) {
    final lines = text.split('\n');
    for (final (i, line) in lines.indexed) {
      if (i > 0) tapKey(Keys.enter);
      if (line.isEmpty) continue;
      final key = sticky.isEmpty || line.length > 1 ? null : Keys.of(line);
      if (key != null) {
        tapKey(key);
      } else {
        _send(ViewInput.text(text: line));
      }
    }
  }

  /// One tap holds a modifier for what comes next, a second one until it is tapped again. A second
  /// tap on Win presses it alone, which opens the Start menu.
  void tapModifier(int usage) {
    switch (sticky[usage] ?? Sticky.off) {
      case Sticky.off:
        sticky[usage] = Sticky.once;
      case Sticky.once when usage == Keys.win:
        sticky.remove(usage);
        tapKey(usage);
      case Sticky.once:
        sticky[usage] = Sticky.locked;
        _key(usage, true);
      case Sticky.locked:
        sticky.remove(usage);
        _key(usage, false);
    }
    notifyListeners();
  }

  List<int> _pressArmed() {
    final armed = [
      for (final MapEntry(:key, :value) in sticky.entries)
        if (value == Sticky.once) key,
    ];
    for (final usage in armed) {
      _key(usage, true);
    }
    return armed;
  }

  void _releaseArmed(List<int> armed) {
    if (armed.isEmpty) return;
    for (final usage in armed.reversed) {
      _key(usage, false);
      if (sticky[usage] == Sticky.once) sticky.remove(usage);
    }
    notifyListeners();
  }

  void releaseAll() {
    sticky.clear();
    _pressed.clear();
    _heldKeys.clear();
    _send(const ViewInput.releaseAll());
  }
}

/// Degrees from upright, to the right and towards the user, of a pen that leans by [tilt] to
/// [orientation], both as Flutter has them.
(int, int) penTilt(double tilt, double orientation) {
  int degrees(double side) =>
      (atan2(side * sin(tilt), max(cos(tilt), 1e-6)) * 180 / pi).round().clamp(
        -90,
        90,
      );
  return (degrees(-sin(orientation)), degrees(cos(orientation)));
}
