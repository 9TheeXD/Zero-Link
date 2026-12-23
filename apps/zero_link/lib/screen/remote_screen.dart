import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:zl_video/zl_video.dart';

import '../app_state.dart';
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
  RemoteScreen(this.state, this.peer) : _allowed = peer.allowed.view {
    state.addListener(_onState);
    _start();
  }

  // shortcut: every phone decodes this size, but text on larger displays is a little soft when
  // zoomed in or on a large monitor; ask the decoder for its limit when that bothers someone.
  static const _settings = ViewSettings(
    maxSize: 1920,
    fps: 60,
    bitsPerSecond: 15000000,
  );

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

  /// The system there just kept input from Zero Link.
  bool inputBlocked = false;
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
  bool _allowed;

  bool get canControl => phase == ViewPhase.showing && peer.allowed.control;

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
        final next = displays.firstWhere(
          (d) => d.id == display?.id,
          orElse: () => displays.firstWhere(
            (d) => d.primary,
            orElse: () => displays.first,
          ),
        );
        if (!_asked || next.id != display?.id) return show(next);
        display = next;
      case ViewEvent_Resized(:final width, :final height):
        // The display may have a new resolution, which places the cursor.
        if (phase == ViewPhase.showing) listDisplays(textureId: texture!.id);
        size = ui.Size(width.toDouble(), height.toDouble());
        phase = ViewPhase.showing;
        setSound(textureId: texture!.id, wanted: state.sound);
      case ViewEvent_Cursor():
        unawaited(_moveCursor(event));
        return;
      case ViewEvent_Stats():
        stats = event;
      case ViewEvent_InputBlocked():
        inputBlocked = true;
        _unblock?.cancel();
        _unblock = Timer(const Duration(seconds: 6), () {
          inputBlocked = false;
          notifyListeners();
        });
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
    showDisplay(textureId: texture!.id, display: next.id, settings: _settings);
    notifyListeners();
  }

  void toggleSound() {
    state.setSound(!state.sound);
    setSound(textureId: texture!.id, wanted: state.sound);
  }

  void _stop() {
    _events?.cancel();
    _events = null;
    sticky.clear();
    stats = null;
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
      notifyListeners();
    }
  }

  /// Nothing is sent to a phone in a pocket.
  void onHide() {
    _hidden = true;
    _retry?.cancel();
    releaseAll();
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
    if (canControl) sendInput(textureId: texture!.id, input: input);
  }

  void _key(int usage, bool down) =>
      _send(ViewInput.key(usage: usage, down: down));

  void moveBy(ui.Offset pixels) =>
      _send(ViewInput.move(dx: pixels.dx, dy: pixels.dy));

  /// To a place in pixels of the display.
  void moveTo(ui.Offset place) {
    final display = this.display;
    if (display == null) return;
    int part(double at, int whole) =>
        (at / whole * 65535).round().clamp(0, 65535);
    _send(
      ViewInput.moveTo(
        display: display.id,
        x: part(place.dx, display.width),
        y: part(place.dy, display.height),
      ),
    );
  }

  void scroll(ui.Offset notches) =>
      _send(ViewInput.scroll(dx: notches.dx, dy: notches.dy));

  /// A button of a real mouse. Letting go of one that is not held any more says nothing.
  void press(MouseButton button, bool down) {
    if (down ? _pressed.add(button) : _pressed.remove(button)) {
      _send(ViewInput.button(button: button, down: down));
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

  /// A key of a real keyboard, which tells itself when it is let go. Down again is a repeat.
  void pressKey(int usage, bool down) {
    down ? _heldKeys.add(usage) : _heldKeys.remove(usage);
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
