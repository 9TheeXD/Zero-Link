import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'controllers.dart';
import 'input_prefs.dart';

/// A controller for two thumbs over the lower corners of the picture. Between its parts, touches go
/// to the picture.
class OnScreenPad extends StatelessWidget {
  const OnScreenPad(this.controllers, this.prefs, {super.key});

  final Controllers controllers;
  final InputPrefs prefs;

  /// Of one half, at 100 percent.
  static const _half = Size(152, 312);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: prefs,
    builder: (context, _) => LayoutBuilder(
      builder: (context, room) {
        final scale = [
          prefs[InputPref.controllerSize] / 100,
          // Between the halves there are the two small buttons.
          (room.maxWidth - 52) / 2 / _half.width,
          room.maxHeight / _half.height,
        ].reduce(min);
        final l10n = L10n.of(context);
        // The letters on it are signs, not text to read, and have their place.
        return MediaQuery.withNoTextScaling(
          child: Stack(
            children: [
              Align(
                alignment: Alignment.bottomLeft,
                child: _scaled(scale, [
                  Positioned(
                    left: 0,
                    top: 0,
                    child: _Trigger('LT', (pad, at) => pad.leftTrigger = at),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: _Press('LB', PadButton.leftBumper),
                  ),
                  Positioned(
                    left: 0,
                    top: 52,
                    child: _Stick(
                      l10n.leftStick,
                      PadButton.leftStick,
                      (pad, at) => pad.left = at,
                    ),
                  ),
                  const Positioned(
                    right: 0,
                    bottom: 0,
                    child: _Cross([
                      (PadButton.up, Icons.arrow_drop_up, null),
                      (PadButton.right, Icons.arrow_right, null),
                      (PadButton.down, Icons.arrow_drop_down, null),
                      (PadButton.left, Icons.arrow_left, null),
                    ]),
                  ),
                ]),
              ),
              Align(
                alignment: Alignment.bottomRight,
                child: _scaled(scale, [
                  Positioned(
                    left: 0,
                    top: 0,
                    child: _Press('RB', PadButton.rightBumper),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: _Trigger('RT', (pad, at) => pad.rightTrigger = at),
                  ),
                  const Positioned(
                    right: 0,
                    top: 52,
                    child: _Cross([
                      (PadButton.y, null, 'Y'),
                      (PadButton.b, null, 'B'),
                      (PadButton.a, null, 'A'),
                      (PadButton.x, null, 'X'),
                    ]),
                  ),
                  Positioned(
                    left: 0,
                    bottom: 0,
                    child: _Stick(
                      l10n.rightStick,
                      PadButton.rightStick,
                      (pad, at) => pad.right = at,
                    ),
                  ),
                ]),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Press('Start', PadButton.start, icon: Icons.menu),
                    const SizedBox(height: 4),
                    _Press('Back', PadButton.back, icon: Icons.filter_none),
                    const SizedBox(height: 4),
                    _Press('Guide', PadButton.guide, icon: Icons.home),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );

  Widget _scaled(double scale, List<Widget> children) => SizedBox.fromSize(
    size: _half * scale,
    child: FittedBox(
      child: SizedBox.fromSize(
        size: _half,
        child: Stack(children: children),
      ),
    ),
  );
}

void _change(BuildContext context, void Function(PadState pad) change) =>
    context.findAncestorWidgetOfExactType<OnScreenPad>()!.controllers.change(
      change,
    );

/// See-through, so that the picture under it can be guessed.
class _Face extends StatelessWidget {
  const _Face({
    required this.size,
    required this.pressed,
    this.radius = 24,
    this.child,
  });

  final Size size;
  final bool pressed;
  final double radius;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox.fromSize(
      size: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: pressed
              ? colors.primary.withValues(alpha: 0.7)
              : colors.surface.withValues(alpha: 0.45),
          border: Border.all(color: colors.onSurface.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Center(
          child: DefaultTextStyle.merge(
            style: TextStyle(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
            child: child ?? const SizedBox(),
          ),
        ),
      ),
    );
  }
}

/// What is under one finger, from down to up. A second finger on the same part does nothing.
abstract class _HeldState<T extends StatefulWidget> extends State<T> {
  int? _finger;
  bool get held => _finger != null;

  void down(Offset at);
  void move(Offset at) {}
  void up();

  void _end(PointerEvent event) {
    if (event.pointer != _finger) return;
    setState(() => _finger = null);
    up();
  }

  Widget listen(Widget child) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (event) {
      if (held) return;
      setState(() => _finger = event.pointer);
      down(event.localPosition);
    },
    onPointerMove: (event) {
      if (event.pointer == _finger) move(event.localPosition);
    },
    onPointerUp: _end,
    onPointerCancel: _end,
    child: child,
  );
}

/// For a screen reader, which presses without holding.
void _tap(BuildContext context, void Function(PadState pad, bool down) press) {
  _change(context, (pad) => press(pad, true));
  Future.delayed(const Duration(milliseconds: 100), () {
    if (context.mounted) _change(context, (pad) => press(pad, false));
  });
}

class _Press extends StatefulWidget {
  const _Press(this.name, this.button, {this.icon});

  final String name;
  final int button;
  final IconData? icon;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends _HeldState<_Press> {
  @override
  void down(Offset at) =>
      _change(context, (pad) => pad.press(widget.button, true));

  @override
  void up() => _change(context, (pad) => pad.press(widget.button, false));

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.name,
    excludeSemantics: true,
    onTap: () => _tap(context, (pad, down) => pad.press(widget.button, down)),
    child: listen(
      _Face(
        size: Size(widget.icon == null ? 74 : 48, 48),
        pressed: held,
        radius: 14,
        child: widget.icon == null ? Text(widget.name) : Icon(widget.icon),
      ),
    ),
  );
}

/// shortcut: a finger on glass only presses it fully; let it slide when a game needs half a trigger.
class _Trigger extends StatefulWidget {
  const _Trigger(this.name, this.set);

  final String name;
  final void Function(PadState pad, double at) set;

  @override
  State<_Trigger> createState() => _TriggerState();
}

class _TriggerState extends _HeldState<_Trigger> {
  @override
  void down(Offset at) => _change(context, (pad) => widget.set(pad, 1));

  @override
  void up() => _change(context, (pad) => widget.set(pad, 0));

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.name,
    excludeSemantics: true,
    onTap: () => _tap(context, (pad, down) => widget.set(pad, down ? 1 : 0)),
    child: listen(
      _Face(
        size: const Size(74, 48),
        pressed: held,
        radius: 14,
        child: Text(widget.name),
      ),
    ),
  );
}

/// Pressed by a second tap that stays, as real ones are by pushing them in.
class _Stick extends StatefulWidget {
  const _Stick(this.name, this.button, this.set);

  final String name;
  final int button;
  final void Function(PadState pad, Offset at) set;

  static const side = 104.0;

  @override
  State<_Stick> createState() => _StickState();
}

class _StickState extends _HeldState<_Stick> {
  static const _middle = Offset(_Stick.side / 2, _Stick.side / 2);
  static const _reach = 38.0;

  Offset _at = Offset.zero;
  final _since = Stopwatch();

  @override
  void down(Offset at) {
    if (_since.isRunning && _since.elapsedMilliseconds < 300) {
      _change(context, (pad) => pad.press(widget.button, true));
    }
    _since
      ..reset()
      ..start();
    move(at);
  }

  @override
  void move(Offset at) {
    final by = (at - _middle) / _reach;
    setState(() => _at = by.distance > 1 ? by / by.distance : by);
    _change(context, (pad) => widget.set(pad, _at));
  }

  @override
  void up() {
    setState(() => _at = Offset.zero);
    _change(
      context,
      (pad) => widget.set(pad..press(widget.button, false), Offset.zero),
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.name,
    child: listen(
      Stack(
        alignment: Alignment.center,
        children: [
          const _Face(
            size: Size.square(_Stick.side),
            pressed: false,
            radius: _Stick.side,
          ),
          Transform.translate(
            offset: _at * (_reach * 0.8),
            child: _Face(size: const Size.square(48), pressed: held),
          ),
        ],
      ),
    ),
  );
}

/// Four buttons around a middle, for one thumb: between two of them it presses both, and it can slide
/// from one to the next. In the order up, right, down, left.
class _Cross extends StatefulWidget {
  const _Cross(this.buttons);

  final List<(int, IconData?, String?)> buttons;

  static const side = 144.0;

  @override
  State<_Cross> createState() => _CrossState();
}

class _CrossState extends State<_Cross> {
  static const _middle = Offset(_Cross.side / 2, _Cross.side / 2);

  /// Two thumbs, or a thumb and a finger, press two of them.
  final _fingers = <int, Offset>{};
  int _pressed = 0;

  void _set(PointerEvent event, bool down) {
    down
        ? _fingers[event.pointer] = event.localPosition - _middle
        : _fingers.remove(event.pointer);
    _press(
      _fingers.values
          .map(
            (at) =>
                crossed(at, [for (final (bit, _, _) in widget.buttons) bit]),
          )
          .fold(0, (all, bits) => all | bits),
    );
  }

  void _press(int pressed) {
    if (pressed == _pressed) return;
    final all = widget.buttons.fold(0, (all, button) => all | button.$1);
    _change(context, (pad) => pad.buttons = pad.buttons & ~all | pressed);
    setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (event) => _set(event, true),
    onPointerMove: (event) => _set(event, true),
    onPointerUp: (event) => _set(event, false),
    onPointerCancel: (event) => _set(event, false),
    child: SizedBox.square(
      dimension: _Cross.side,
      child: Stack(
        children: [
          for (final (i, (bit, icon, letter)) in widget.buttons.indexed)
            Align(
              alignment: const [
                Alignment.topCenter,
                Alignment.centerRight,
                Alignment.bottomCenter,
                Alignment.centerLeft,
              ][i],
              child: Semantics(
                button: true,
                label: letter ?? _direction(context, i),
                excludeSemantics: true,
                onTap: () => _tap(context, (pad, down) => pad.press(bit, down)),
                child: _Face(
                  size: const Size.square(48),
                  pressed: _pressed & bit != 0,
                  child: icon == null ? Text(letter!) : Icon(icon, size: 36),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  static String _direction(BuildContext context, int i) {
    final l10n = L10n.of(context);
    return [l10n.padUp, l10n.padRight, l10n.padDown, l10n.padLeft][i];
  }
}

/// The ones of [buttons], in the order up, right, down, left, that a finger presses at [at] from
/// their middle: one, or two when it is between them.
int crossed(Offset at, List<int> buttons) {
  if (at.distance < 12) return 0;
  // In eighths of a turn from the upper one, clockwise.
  final eighth = (atan2(at.dx, -at.dy) / (pi / 4)).round() % 8;
  return buttons[eighth ~/ 2] |
      (eighth.isOdd ? buttons[(eighth ~/ 2 + 1) % 4] : 0);
}
