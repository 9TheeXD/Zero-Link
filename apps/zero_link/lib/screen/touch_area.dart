import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zl_video/zl_video.dart';

import '../src/rust/api/link.dart' show DeviceOs;
import '../src/rust/api/screen.dart' show MouseButton;
import 'input_prefs.dart';
import 'remote_screen.dart';

/// Where the picture is in its area: as large as fits, then zoomed and moved.
class Framing {
  Size area = const Size(1, 1);

  /// Of the shared display, in its pixels.
  Size display = const Size(1, 1);
  double zoom = 1;
  Offset _origin = Offset.zero;

  /// How far past its end the zoomed picture goes, so that what is there is not under a [bar].
  double gutter = 0;
  static const barRoom = 24.0;

  double get scale =>
      min(area.width / display.width, area.height / display.height) * zoom;

  Rect get rect {
    final size = display * scale;
    final gap = zoom > 1 ? gutter : 0;
    double place(double at, double side, double room) => side + 2 * gap <= room
        ? (room - side) / 2
        : at.clamp(min(0, room - gap - side), 0);
    return Offset(
          place(_origin.dx, size.width, area.width),
          place(_origin.dy, size.height, area.height),
        ) &
        size;
  }

  Offset toDisplay(Offset local) => (local - rect.topLeft) / scale;
  Offset toArea(Offset pixel) => rect.topLeft + pixel * scale;

  bool shows(Offset place) =>
      rect.intersect(Offset.zero & area).contains(place);

  void move(Offset by) => _origin = rect.topLeft + by;

  /// What is under [focal] stays there.
  void zoomTo(double next, Offset focal) {
    final under = toDisplay(focal);
    zoom = next.clamp(1, 8);
    _origin = focal - under * scale;
  }

  /// Moves so that [pixel] is in sight. False if it was already.
  bool reveal(Offset pixel) {
    final at = toArea(pixel);
    double by(double at, double room) {
      final margin = min(48.0, room / 4);
      return at.clamp(margin, room - margin) - at;
    }

    final before = rect.topLeft;
    move(Offset(by(at.dx, area.width), by(at.dy, area.height)));
    return rect.topLeft != before;
  }

  /// Moves so that [pixel] is in the middle, as far as the picture goes. False if it was already.
  bool centre(Offset pixel) {
    final before = rect.topLeft;
    move(area.center(Offset.zero) - toArea(pixel));
    return rect.topLeft != before;
  }

  /// Moves so that a mouse gets from one border of the picture to the other as it crosses the area.
  /// A mouse that is at a place of its own cannot be kept in the middle: moving the picture under it
  /// would move what it points at, on and on.
  void across(Offset mouse) {
    final size = rect.size;
    double at(double mouse, double room, double side) =>
        (mouse / room).clamp(0, 1) * (room - side);
    _origin = Offset(
      at(mouse.dx, area.width, size.width),
      at(mouse.dy, area.height, size.height),
    );
  }

  /// Which way the picture has to go, and how fast up to 1, for a [mouse] at the border of the area.
  Offset pushed(Offset mouse) {
    double by(double at, double room) {
      final band = min(24.0, room / 8);
      return ((band - at) / band).clamp(0.0, 1.0) -
          ((at - room + band) / band).clamp(0.0, 1.0);
    }

    return Offset(by(mouse.dx, area.width), by(mouse.dy, area.height));
  }

  /// The place along [axis] of the picture, of the area and of the scrollbar in it.
  ({double hidden, double from, double track, double thumb})? _along(
    Axis axis,
  ) {
    final rect = this.rect;
    final gap = zoom > 1 ? gutter : 0;
    final (at, side, room) = axis == Axis.horizontal
        ? (rect.left, rect.width, area.width)
        : (rect.top, rect.height, area.height);
    final hidden = side + gap - room;
    if (zoom == 1 || at > 0 || hidden <= 0) return null;
    // The corner belongs to neither of the two.
    final track = max(room - barRoom, 1.0);
    final thumb = max(track * room / (room + hidden), min(48.0, track / 2));
    return (
      hidden: hidden,
      from: (track - thumb) * -at / hidden,
      track: track,
      thumb: thumb,
    );
  }

  /// Where the scrollbar can be taken hold of, if that much of the picture is out of sight.
  Rect? bar(Axis axis) {
    final along = _along(axis);
    if (along == null) return null;
    return axis == Axis.horizontal
        ? Rect.fromLTWH(along.from, area.height - barRoom, along.thumb, barRoom)
        : Rect.fromLTWH(area.width - barRoom, along.from, barRoom, along.thumb);
  }

  /// The scrollbar goes [by] from where it was while the picture was at [origin].
  void drag(Axis axis, Offset origin, Offset by) {
    final along = _along(axis);
    if (along == null) return;
    final far = along.hidden / max(along.track - along.thumb, 1);
    final now = rect.topLeft;
    _origin = axis == Axis.horizontal
        ? Offset(origin.dx - by.dx * far, now.dy)
        : Offset(now.dx, origin.dy - by.dy * far);
  }
}

/// How much larger the picture gets at once, with a key, a button or a notch of the wheel.
const zoomStep = 1.25;

/// Logical pixels that one notch of a wheel scrolls in Flutter.
double wheelNotch(BuildContext context) => switch (defaultTargetPlatform) {
  TargetPlatform.windows => 100 / MediaQuery.devicePixelRatioOf(context),
  TargetPlatform.linux => 53,
  _ => 64,
};

enum _Touch { none, waiting, moving, dragging, two, zooming, scrolling, done }

/// The picture with the cursor over it, and the fingers or the mouse on it.
class TouchArea extends StatefulWidget {
  const TouchArea({
    super.key,
    required this.screen,
    required this.direct,
    required this.controls,
    required this.label,
    this.onMouseDown,
  });

  final RemoteScreen screen;

  /// Fingers point at things themselves: the other device gets every one as it is, if it can. Otherwise
  /// the area is a touchpad.
  final bool direct;

  /// Whether fingers, pens and the mouse go to the other device, where it allows that. Otherwise they
  /// only zoom and move the picture.
  final bool controls;
  final String label;
  final VoidCallback? onMouseDown;

  @override
  State<TouchArea> createState() => TouchAreaState();
}

class TouchAreaState extends State<TouchArea>
    with SingleTickerProviderStateMixin {
  static const _hold = Duration(milliseconds: 400);
  static const _slop = 10.0;
  static const _pinch = 24.0;
  static const _perNotch = 40.0;
  static const _penStays = Duration(milliseconds: 500);

  final _view = Framing();
  final _fingers = <int, Offset>{};
  var _touch = _Touch.none;
  Offset _start = Offset.zero, _focal = Offset.zero;
  double _spread = 0, _zoom = 1;
  Timer? _holding;
  ({Offset at, Duration time})? _lastTap;

  /// Where a mouse is on the picture, in the area. The cursor goes along at once, without waiting
  /// for the other device to say so.
  final _mouse = ValueNotifier<Offset?>(null);
  int _buttons = 0;
  bool _hasShape = false;
  late final _pace = PointerPace(_screen.state.input);

  /// The numbers under which the other device knows the fingers.
  final _numbers = <int, int>{};

  /// Set while a pen is near. The hand that holds it is not a finger then.
  Timer? _pen;
  bool _penDown = false;

  /// The fingers of a touchpad: how far they were apart when it was clear that they zoom, or that
  /// they scroll.
  double? _padFrom;
  bool _padScrolls = false;

  /// Where the other device's pointer was.
  Offset? _seen;

  /// Moves the picture while a mouse is at the border.
  late final _pushing = createTicker(_push);
  Duration _pushed = Duration.zero;

  /// Scrollbars that do not stay are seen while this runs.
  Timer? _bars;

  /// The scrollbar that is held, by which pointer, and how it was at first.
  ({int pointer, Axis axis, Offset at, Offset origin})? _held;

  RemoteScreen get _screen => widget.screen;
  InputPrefs get _prefs => _screen.state.input;

  bool get _controls => widget.controls && _screen.canControl;
  bool get _every => widget.direct && _controls && _screen.takesFingers;

  void _moveTo(Offset pixel) {
    if (_controls) _screen.moveTo(pixel);
  }

  /// Whether a finger was here last, not a mouse, which moves the picture at the border.
  bool _byFinger = !const {
    TargetPlatform.windows,
    TargetPlatform.linux,
  }.contains(defaultTargetPlatform);

  /// There is no other way to all of the picture then, or none that is easy to find.
  bool get _barsStay =>
      _prefs.follow == Follow.off || _every && _byFinger && zoom > 1;

  /// Whether moves go to the other device's pointer in steps, wherever that is.
  bool get _bySteps => !widget.direct && _controls;

  double get zoom => _view.zoom;

  /// Android shows no pointer and does not say where one is, so as a touchpad this device keeps and
  /// draws it, and names its place.
  bool get _pointsHere => _bySteps && _screen.peer.os == DeviceOs.android;
  final _point = ValueNotifier<Offset?>(null);

  Offset get _pointer => _point.value ?? _view.display.center(Offset.zero);

  void _slide(Offset pixels) {
    if (!_pointsHere) return _screen.moveBy(pixels);
    final to = _pointer + pixels;
    final at = _point.value = Offset(
      to.dx.clamp(0, _view.display.width - 1),
      to.dy.clamp(0, _view.display.height - 1),
    );
    _moveTo(at);
    if (_view.zoom > 1 && _view.reveal(at)) _moved();
  }

  /// Around the pointer. 0 brings the whole screen back.
  void zoomBy(double factor) {
    final cursor = _screen.cursor.value;
    _zoomTo(
      _view.zoom * factor,
      _mouse.value ??
          (_bySteps && cursor != null && cursor.visible
              ? _view.toArea(cursor.position)
              : _view.area.center(Offset.zero)),
    );
  }

  void _zoomTo(double next, Offset focal) {
    final mouse = _mouse.value;
    final before = mouse == null ? null : _view.toDisplay(mouse);
    _view.zoomTo(next, focal);
    _keepCentred();
    _moved();
    // At the end of the picture something else can be under the mouse now.
    if (mouse != null && (_view.toDisplay(mouse) - before!).distance > 1) {
      _moveTo(_view.toDisplay(mouse));
    }
  }

  void _keepCentred() {
    if (_prefs.follow != Follow.centre) return;
    final cursor = _screen.cursor.value;
    if (_mouse.value case final mouse?) {
      _view.across(mouse);
    } else if (_bySteps && cursor != null && cursor.visible) {
      _view.centre(cursor.position);
    }
  }

  /// The picture is somewhere else now.
  void _moved() => setState(() {
    _bars?.cancel();
    _bars = Timer(const Duration(seconds: 1), () => setState(() {}));
  });

  void _push(Duration now) {
    final passed = min((now - _pushed).inMicroseconds / 1e6, 0.1);
    _pushed = now;
    if (passed == 0) return;
    final at = _mouse.value;
    final before = _view.rect.topLeft;
    if (at != null && _held == null && _prefs.follow == Follow.edge) {
      final by = _view.pushed(at) * passed * 1.2;
      _view.move(Offset(by.dx * _view.area.width, by.dy * _view.area.height));
    }
    if (_view.rect.topLeft == before) return _pushing.stop();
    _moved();
    _moveTo(_view.toDisplay(at!));
  }

  /// Whether [event] takes hold of a scrollbar. One that comes and goes never takes what is meant
  /// for the other device.
  bool _grabs(PointerDownEvent event) {
    if (_held != null) return true;
    final mouse = event.kind == PointerDeviceKind.mouse;
    if (!_barsStay && (_controls || !mouse || !(_bars?.isActive ?? false))) {
      return false;
    }
    final at = _place(event);
    for (final axis in Axis.values) {
      if (_view.bar(axis)?.contains(at) ?? false) {
        _held = (
          pointer: event.pointer,
          axis: axis,
          at: at,
          origin: _view.rect.topLeft,
        );
        return true;
      }
    }
    return false;
  }

  /// In the area. An event knows it as it was at the last frame, and the picture can have moved.
  Offset _place(PointerEvent event) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(event.position);

  @override
  void initState() {
    super.initState();
    _pushing;
    _screen.cursor.addListener(_follow);
    _prefs.addListener(_moved);
  }

  @override
  void didUpdateWidget(TouchArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.direct != widget.direct ||
        oldWidget.controls != widget.controls) {
      _dropFingers();
      _setButtons(0);
    }
    // A captured mouse is nowhere here.
    if (oldWidget.direct && !widget.direct) _mouse.value = null;
  }

  @override
  void dispose() {
    _pen?.cancel();
    _holding?.cancel();
    _bars?.cancel();
    _pushing.dispose();
    _prefs.removeListener(_moved);
    _screen.cursor.removeListener(_follow);
    _mouse.dispose();
    _point.dispose();
    super.dispose();
  }

  /// Goes along with a pointer that is moved in steps, or by whoever is at the other device. Never
  /// with one that is where a mouse, a pen or a finger is here: what that points at would run away.
  void _follow() {
    final cursor = _screen.cursor.value;
    final hasShape = cursor?.image != null;
    if (hasShape != _hasShape) setState(() => _hasShape = hasShape);
    final seen = _seen;
    _seen = cursor?.position;
    if (cursor == null ||
        !cursor.visible ||
        _view.zoom == 1 ||
        _mouse.value != null ||
        _pen != null) {
      return;
    }
    if (_controls
        ? widget.direct || _touch == _Touch.zooming
        : _fingers.isNotEmpty) {
      return;
    }
    final moved = switch (_prefs.follow) {
      // Somebody who only looks can have moved on from there.
      Follow.edge
          when _controls || seen != null && _view.shows(_view.toArea(seen)) =>
        _view.reveal(cursor.position),
      Follow.centre => _view.centre(cursor.position),
      _ => false,
    };
    if (moved) _moved();
  }

  Offset get _middle =>
      _fingers.values.reduce((a, b) => a + b) / _fingers.length.toDouble();
  double get _distance =>
      (_fingers.values.first - _fingers.values.elementAt(1)).distance;

  void _mouseAt(PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse || _held != null) return;
    final at = _mouse.value = _place(event);
    _isFinger(false);
    if (_view.zoom > 1) {
      if (_prefs.follow == Follow.centre) {
        _keepCentred();
        _moved();
      } else if (!_controls) {
        _moved();
      }
      if (_prefs.follow == Follow.edge &&
          !_pushing.isActive &&
          _view.pushed(at) != Offset.zero) {
        _pushed = Duration.zero;
        _pushing.start();
      }
    }
    _moveTo(_view.toDisplay(at));
    _setButtons(event.buttons);
    if (!_view.shows(at)) _mouseGone();
  }

  void _setButtons(int buttons) {
    if (widget.controls || buttons == 0) {
      _screen.changeButtons(_buttons, buttons);
      _buttons = buttons;
    }
  }

  void _isFinger(bool finger) {
    if (_byFinger == finger) return;
    _byFinger = finger;
    if (_every && _view.zoom > 1) _moved();
  }

  /// While a button is held it stays, wherever it goes.
  void _mouseGone() {
    if (_buttons == 0) _mouse.value = null;
  }

  /// Whether [event] is about a pen, which goes there as one.
  bool _penAt(PointerEvent event) {
    if (!_controls || !_screen.takesPens || _screen.protected != 0) {
      if (_pen != null) _screen.pen(null);
      _pen?.cancel();
      _pen = null;
      _penDown = false;
      return false;
    }
    if (event.kind != PointerDeviceKind.stylus &&
        event.kind != PointerDeviceKind.invertedStylus) {
      return false;
    }
    final on = _view.rect.contains(event.localPosition);
    if (event is PointerDownEvent) _penDown = on;
    // One that went down on the picture goes on outside, as a mouse does.
    if (!on && !_penDown) return true;
    if (_pen == null) _dropFingers();
    _pen?.cancel();
    // Not every system says that a pen went away, but one in a hand never keeps quite still.
    _pen = Timer(
      _penDown && event.down ? const Duration(days: 1) : _penStays,
      () {
        _pen = null;
        _screen.pen(null);
      },
    );
    if (!event.down) _penDown = false;
    _screen.pen(event, _view.toDisplay(event.localPosition));
    return true;
  }

  /// What they did ends here, also over there.
  void _dropFingers() {
    if (_numbers.isNotEmpty) _screen.touch(const {});
    if (_touch == _Touch.dragging) _screen.endDrag();
    _holding?.cancel();
    _numbers.clear();
    _fingers.clear();
    _touch = _Touch.none;
  }

  void _sendFingers() => _screen.touch({
    for (final MapEntry(key: pointer, value: number) in _numbers.entries)
      number: _view.toDisplay(_fingers[pointer]!),
  });

  void _down(PointerDownEvent event) {
    if (_buttons == 0 && _grabs(event) ||
        event.kind == PointerDeviceKind.mouse ||
        _penAt(event) ||
        _pen != null) {
      return;
    }
    _mouse.value = null;
    _isFinger(true);
    // A protected screen takes only what a mouse and a keyboard do.
    if (_every && _screen.protected == 0) {
      if (_numbers.length == 10 || !_view.rect.contains(event.localPosition)) {
        return;
      }
      var number = 0;
      while (_numbers.containsValue(number)) {
        number++;
      }
      _fingers[event.pointer] = event.localPosition;
      _numbers[event.pointer] = number;
      return _sendFingers();
    }
    _fingers[event.pointer] = event.localPosition;
    if (_fingers.length == 1) {
      _touch = _Touch.waiting;
      _start = event.localPosition;
      _holding = Timer(_hold, _longPress);
    } else if (_fingers.length == 2 &&
        (_touch == _Touch.waiting || _touch == _Touch.moving)) {
      _holding?.cancel();
      _touch = _Touch.two;
      _start = _focal = _middle;
      _spread = _distance;
      _zoom = _view.zoom;
      _holding = Timer(_hold, () {});
    }
  }

  void _longPress() {
    if (!_controls) return;
    _touch = _Touch.dragging;
    HapticFeedback.mediumImpact();
    if (widget.direct) _moveTo(_view.toDisplay(_start));
    if (_pointsHere) _slide(Offset.zero);
    _screen.startDrag();
  }

  void _move(PointerMoveEvent event) {
    if (_held case final held? when held.pointer == event.pointer) {
      _view.drag(held.axis, held.origin, event.localPosition - held.at);
      return _moved();
    }
    if (_penAt(event)) return;
    final before = _fingers[event.pointer];
    if (before == null) return;
    final at = _fingers[event.pointer] = event.localPosition;
    if (_numbers.containsKey(event.pointer)) return _sendFingers();
    void moveBy() =>
        _slide(_pace.move(at - before, event.timeStamp) / _view.scale);
    switch (_touch) {
      case _Touch.waiting when (at - _start).distance > _slop:
        _holding?.cancel();
        _touch = _Touch.moving;
      case _Touch.moving when widget.direct || !_controls:
        _view.move(at - before);
        _moved();
      case _Touch.moving:
        moveBy();
      case _Touch.dragging when widget.direct:
        _moveTo(_view.toDisplay(at));
      case _Touch.dragging:
        moveBy();
      case _Touch.two when (_distance - _spread).abs() > _pinch:
        _touch = _Touch.zooming;
        _spread = _distance;
      // With one finger kept still, the middle goes half as far as the other finger.
      case _Touch.two
          when (_middle - _start).distance >
              max(_slop, (_distance - _spread).abs()):
        _touch = _controls ? _Touch.scrolling : _Touch.zooming;
        _focal = _middle;
      case _Touch.zooming when _fingers.length == 2:
        _view.move(_middle - _focal);
        _zoomTo(_zoom * _distance / max(_spread, 1), _middle);
        _focal = _middle;
      case _Touch.scrolling when _fingers.length == 2:
        // What is under the fingers goes with them.
        _screen.scroll((_focal - _middle) / _perNotch);
        _focal = _middle;
      default:
    }
  }

  void _up(PointerEvent event, {bool cancelled = false}) {
    if (_held?.pointer == event.pointer) {
      _held = null;
      return;
    }
    if (_penAt(event) || _fingers.remove(event.pointer) == null) return;
    if (_numbers.remove(event.pointer) != null) return _sendFingers();
    final touch = _touch;
    if (touch == _Touch.dragging) {
      _screen.endDrag();
      _touch = _Touch.done;
    }
    if (_fingers.isNotEmpty) return;
    final quick = _holding?.isActive ?? false;
    _holding?.cancel();
    _touch = _Touch.none;
    if (cancelled || !quick) return;
    if (touch == _Touch.waiting) _tap(MouseButton.left, event.timeStamp);
    if (touch == _Touch.two) _tap(MouseButton.right, event.timeStamp);
  }

  void _tap(MouseButton button, Duration time) {
    if (widget.direct) {
      // A finger never hits the same pixel twice, which a double click has to.
      final last = _lastTap;
      final again =
          last != null &&
          time - last.time < const Duration(milliseconds: 400) &&
          (last.at - _start).distance < 24;
      final at = again ? last.at : _start;
      _lastTap = (at: at, time: time);
      if (!_view.rect.contains(at)) return;
      _moveTo(_view.toDisplay(at));
    }
    // It may not have been anywhere yet.
    if (_pointsHere) _slide(Offset.zero);
    if (_controls) _screen.click(button);
  }

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final notches = event.scrollDelta / wheelNotch(context);
    final keys = HardwareKeyboard.instance;
    final controls = _controls;
    // Ctrl and the wheel alone zoom in the programs there.
    if (keys.isControlPressed &&
        (!controls || keys.isAltPressed && keys.isShiftPressed)) {
      _zoomTo(
        _view.zoom * pow(zoomStep, -notches.dx - notches.dy),
        event.localPosition,
      );
    } else {
      _scroll(notches, event.scrollDelta);
    }
  }

  void _scroll(Offset notches, Offset pixels) {
    if (_controls) return _screen.scroll(notches);
    _view.move(-pixels);
    _moved();
  }

  void _touchpad(PointerPanZoomUpdateEvent event) {
    final apart = log(max(event.scale, 0.01)).abs();
    if (_padFrom == null && apart > (_padScrolls ? 0.2 : 0.05)) {
      _padFrom = event.scale;
      _zoom = _view.zoom;
    }
    if (_padFrom case final from?) {
      return _zoomTo(_zoom * event.scale / from, event.localPosition);
    }
    var by = event.localPanDelta;
    if (!_padScrolls) {
      // On Windows a pinch also slides, by as much as keeps what is under the pointer in its place:
      // thousands of pixels for a scale of 2. What is not clear yet goes nowhere.
      final slid = event.localPan.distance;
      if (slid <= _slop || apart > slid / 5000) return;
      _padScrolls = true;
      by = event.localPan;
    }
    _scroll(-by / _perNotch, -by);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final display = _screen.display;
      final size = _screen.size;
      final texture = _screen.texture;
      _view
        ..area = constraints.biggest
        ..gutter = _barsStay ? Framing.barRoom : 0;
      if (display != null && display.width > 0 && display.height > 0) {
        _view.display = Size(
          display.width.toDouble(),
          display.height.toDouble(),
        );
      }
      return Semantics(
        label: widget.label,
        image: true,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerSignal: _wheel,
          onPointerPanZoomStart: (_) {
            _padFrom = null;
            _padScrolls = false;
          },
          onPointerPanZoomUpdate: _touchpad,
          onPointerDown: _down,
          onPointerHover: _penAt,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: (event) => _up(event, cancelled: true),
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (texture != null && size != null)
                  Positioned.fromRect(
                    rect: _view.rect,
                    child: MouseRegion(
                      cursor: _hasShape && _controls
                          ? SystemMouseCursors.none
                          : MouseCursor.defer,
                      onExit: (_) => _mouseGone(),
                      child: Listener(
                        onPointerHover: _mouseAt,
                        onPointerDown: (event) {
                          if (event.kind != PointerDeviceKind.mouse ||
                              _grabs(event)) {
                            return;
                          }
                          widget.onMouseDown?.call();
                          _mouseAt(event);
                        },
                        onPointerMove: _mouseAt,
                        onPointerUp: _mouseAt,
                        onPointerCancel: _mouseAt,
                        child: VideoView(texture: texture, size: size),
                      ),
                    ),
                  ),
                if (_screen.phase == ViewPhase.showing)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _CursorPainter(
                        _screen.cursor,
                        _controls ? _mouse : null,
                        _view,
                      ),
                    ),
                  ),
                if (_screen.phase == ViewPhase.showing && _pointsHere)
                  ValueListenableBuilder(
                    valueListenable: _point,
                    builder: (context, _, _) {
                      final at = _view.toArea(_pointer);
                      return Positioned(
                        left: at.dx,
                        top: at.dy,
                        child: const IgnorePointer(child: _Arrow()),
                      );
                    },
                  ),
                for (final axis in Axis.values)
                  if (_view.bar(axis) case final bar?)
                    Positioned.fromRect(
                      rect: bar,
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: _barsStay || (_bars?.isActive ?? false)
                              ? 1
                              : 0,
                          duration: const Duration(milliseconds: 200),
                          child: _Bar(axis),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// A pointer, with its tip at the top left.
class _Arrow extends StatelessWidget {
  const _Arrow();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(14, 22), painter: _ArrowPainter());
}

class _ArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..lineTo(0, 18)
      ..lineTo(4.5, 14)
      ..lineTo(8, 21)
      ..lineTo(11, 19.5)
      ..lineTo(7.5, 13)
      ..lineTo(13, 13)
      ..close();
    // Seen on a white picture as well as on a black one.
    canvas
      ..drawPath(path, Paint()..color = Colors.white)
      ..drawPath(
        path,
        Paint()
          ..color = Colors.black
          ..style = PaintingStyle.stroke,
      );
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => false;
}

class _Bar extends StatelessWidget {
  const _Bar(this.axis);

  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: axis == Axis.horizontal
          ? const EdgeInsets.fromLTRB(2, Framing.barRoom - 9, 2, 3)
          : const EdgeInsets.fromLTRB(Framing.barRoom - 9, 2, 3, 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.onSurface.withValues(alpha: 0.7),
          // Seen on a white picture as well as on a black one.
          border: Border.all(color: colors.surface),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

class _CursorPainter extends CustomPainter {
  _CursorPainter(this.cursor, this.mouse, this.view)
    : super(repaint: Listenable.merge([cursor, mouse]));

  final ValueNotifier<RemoteCursor?> cursor;

  /// Where a mouse of this device is, which is ahead of what the other one says.
  final ValueNotifier<Offset?>? mouse;
  final Framing view;

  @override
  void paint(Canvas canvas, Size size) {
    final cursor = this.cursor.value;
    final image = cursor?.image;
    if (cursor == null || image == null || !cursor.visible) return;
    final at = mouse?.value ?? view.toArea(cursor.position);
    // On a phone it would shrink to a dot with the picture.
    final scale = max(view.scale, 24 / image.height);
    canvas
      ..translate(at.dx, at.dy)
      ..scale(scale)
      ..drawImage(
        image,
        -cursor.hotspot,
        Paint()..filterQuality = FilterQuality.medium,
      );
  }

  @override
  bool shouldRepaint(_CursorPainter old) => true;
}
