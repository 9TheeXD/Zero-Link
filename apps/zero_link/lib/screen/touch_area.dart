import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zl_video/zl_video.dart';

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

  double get scale =>
      min(area.width / display.width, area.height / display.height) * zoom;

  Rect get rect {
    final size = display * scale;
    double place(double at, double side, double room) =>
        side <= room ? (room - side) / 2 : at.clamp(room - side, 0);
    return Offset(
          place(_origin.dx, size.width, area.width),
          place(_origin.dy, size.height, area.height),
        ) &
        size;
  }

  Offset toDisplay(Offset local) => (local - rect.topLeft) / scale;
  Offset toArea(Offset pixel) => rect.topLeft + pixel * scale;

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
}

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
    required this.every,
    required this.label,
    this.onMouseDown,
  });

  final RemoteScreen screen;

  /// Fingers point at things themselves. Otherwise the area is a touchpad.
  final bool direct;

  /// The other device gets every finger as it is.
  final bool every;
  final String label;
  final VoidCallback? onMouseDown;

  @override
  State<TouchArea> createState() => _TouchAreaState();
}

class _TouchAreaState extends State<TouchArea> {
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

  RemoteScreen get _screen => widget.screen;

  @override
  void initState() {
    super.initState();
    _screen.cursor.addListener(_follow);
  }

  @override
  void didUpdateWidget(TouchArea old) {
    super.didUpdateWidget(old);
    if (old.every != widget.every) _dropFingers();
  }

  @override
  void dispose() {
    _pen?.cancel();
    _holding?.cancel();
    _screen.cursor.removeListener(_follow);
    _mouse.dispose();
    super.dispose();
  }

  /// Zoomed in, a touchpad's pointer would leave the area.
  void _follow() {
    final cursor = _screen.cursor.value;
    final hasShape = cursor?.image != null;
    if (hasShape != _hasShape) setState(() => _hasShape = hasShape);
    if (cursor != null &&
        !widget.direct &&
        _touch != _Touch.zooming &&
        _screen.canControl &&
        _view.zoom > 1 &&
        _view.reveal(cursor.position)) {
      setState(() {});
    }
  }

  Offset get _middle =>
      _fingers.values.reduce((a, b) => a + b) / _fingers.length.toDouble();
  double get _distance =>
      (_fingers.values.first - _fingers.values.elementAt(1)).distance;

  void _mouseAt(PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    final at = _mouse.value = event.localPosition + _view.rect.topLeft;
    _screen.moveTo(_view.toDisplay(at));
    _screen.changeButtons(_buttons, event.buttons);
    _buttons = event.buttons;
    _mouseGone(at);
  }

  /// While a button is held it stays, wherever it goes.
  void _mouseGone(Offset at) {
    if (_buttons == 0 && !_view.rect.contains(at)) _mouse.value = null;
  }

  /// Whether [event] is about a pen, which goes there as one.
  bool _penAt(PointerEvent event) {
    if (!_screen.takesPens || _screen.protected != 0) {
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
    if (event.kind == PointerDeviceKind.mouse ||
        _penAt(event) ||
        _pen != null) {
      return;
    }
    _mouse.value = null;
    // A protected screen takes only what a mouse and a keyboard do.
    if (widget.every && _screen.takesFingers && _screen.protected == 0) {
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
      _holding = Timer(_hold, _held);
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

  void _held() {
    if (!_screen.canControl) return;
    _touch = _Touch.dragging;
    HapticFeedback.mediumImpact();
    if (widget.direct) _screen.moveTo(_view.toDisplay(_start));
    _screen.startDrag();
  }

  void _move(PointerMoveEvent event) {
    if (_penAt(event)) return;
    final before = _fingers[event.pointer];
    if (before == null) return;
    final at = _fingers[event.pointer] = event.localPosition;
    if (_numbers.containsKey(event.pointer)) return _sendFingers();
    void moveBy() =>
        _screen.moveBy(_pace.move(at - before, event.timeStamp) / _view.scale);
    switch (_touch) {
      case _Touch.waiting when (at - _start).distance > _slop:
        _holding?.cancel();
        _touch = _Touch.moving;
      case _Touch.moving when widget.direct || !_screen.canControl:
        setState(() => _view.move(at - before));
      case _Touch.moving:
        moveBy();
      case _Touch.dragging when widget.direct:
        _screen.moveTo(_view.toDisplay(at));
      case _Touch.dragging:
        moveBy();
      case _Touch.two when (_distance - _spread).abs() > _pinch:
        _touch = _Touch.zooming;
        _spread = _distance;
      case _Touch.two when (_middle - _start).distance > _slop:
        _touch = _screen.canControl ? _Touch.scrolling : _Touch.zooming;
        _focal = _middle;
      case _Touch.zooming when _fingers.length == 2:
        setState(() {
          _view
            ..move(_middle - _focal)
            ..zoomTo(_zoom * _distance / max(_spread, 1), _middle);
        });
        _focal = _middle;
      case _Touch.scrolling when _fingers.length == 2:
        // What is under the fingers goes with them.
        _screen.scroll((_focal - _middle) / _perNotch);
        _focal = _middle;
      default:
    }
  }

  void _up(PointerEvent event, {bool cancelled = false}) {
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
      _screen.moveTo(_view.toDisplay(at));
    }
    _screen.click(button);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final display = _screen.display;
      final size = _screen.size;
      final texture = _screen.texture;
      _view.area = constraints.biggest;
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
          onPointerSignal: (event) {
            if (event is! PointerScrollEvent) return;
            _screen.scroll(event.scrollDelta / wheelNotch(context));
          },
          onPointerPanZoomUpdate: (event) =>
              _screen.scroll(-event.localPanDelta / _perNotch),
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
                      cursor: _hasShape && _screen.canControl
                          ? SystemMouseCursors.none
                          : MouseCursor.defer,
                      onExit: (event) =>
                          _mouseGone(event.localPosition + _view.rect.topLeft),
                      child: Listener(
                        onPointerHover: _mouseAt,
                        onPointerDown: (event) {
                          if (event.kind != PointerDeviceKind.mouse) return;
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
                        _screen.canControl ? _mouse : null,
                        _view,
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
