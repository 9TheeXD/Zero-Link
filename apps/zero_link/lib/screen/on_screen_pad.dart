import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'controllers.dart';
import 'input_prefs.dart';
import 'pad_layout.dart';

/// A controller for two thumbs over the picture, as its owner arranged it. Between its parts, touches
/// go to the picture.
class OnScreenPad extends StatelessWidget {
  const OnScreenPad(this.controllers, this.prefs, {super.key});

  /// Around it. What arranges the parts has the same.
  static const margin = EdgeInsets.all(6);

  final Controllers controllers;
  final InputPrefs prefs;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: prefs,
    builder: (context, _) => LayoutBuilder(
      builder: (context, room) {
        final layout = prefs.pads.chosen;
        final places = layout.arrange(
          room.biggest,
          prefs[InputPref.controllerSize] / 100,
          isWide: heldSideways(context),
        );
        return Opacity(
          opacity: prefs[InputPref.controllerOpacity] / 100,
          child: Stack(
            children: [
              for (final MapEntry(key: part, value: place) in places.entries)
                Positioned.fromRect(
                  key: ValueKey(part),
                  rect: place,
                  child: PadFace(part, layout.style, controllers.change),
                ),
            ],
          ),
        );
      },
    ),
  );
}

/// Not by the room for the controller, which a keyboard on the screen makes lower.
bool heldSideways(BuildContext context) =>
    MediaQuery.orientationOf(context) == Orientation.landscape;

typedef _Change = void Function(void Function(PadState pad) change);

/// One part, as large as there is room for it.
class PadFace extends StatelessWidget {
  const PadFace(this.part, this.style, this.change, {super.key});

  final PadPart part;
  final PadStyle style;
  final void Function(void Function(PadState pad) change) change;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    _Sign sign(int button) => _signs[style]![button]!;
    Widget press(int button) => _Press(sign(button), button, part.size, change);
    final (left, right) = _triggers[style]!;
    // The letters on it are signs, not text to read, and have their place.
    return MediaQuery.withNoTextScaling(
      child: FittedBox(
        child: SizedBox.fromSize(
          size: part.size,
          child: switch (part) {
            PadPart.leftTrigger => _Trigger(
              left,
              (pad, at) => pad.leftTrigger = at,
              change,
            ),
            PadPart.rightTrigger => _Trigger(
              right,
              (pad, at) => pad.rightTrigger = at,
              change,
            ),
            PadPart.leftBumper => press(PadButton.leftBumper),
            PadPart.rightBumper => press(PadButton.rightBumper),
            PadPart.leftStick => _Stick(
              l10n.leftStick,
              PadButton.leftStick,
              (pad, at) => pad.left = at,
              change,
            ),
            PadPart.rightStick => _Stick(
              l10n.rightStick,
              PadButton.rightStick,
              (pad, at) => pad.right = at,
              change,
            ),
            PadPart.cross => _Cross([
              (PadButton.up, _Sign(l10n.padUp, Icons.arrow_drop_up)),
              (PadButton.right, _Sign(l10n.padRight, Icons.arrow_right)),
              (PadButton.down, _Sign(l10n.padDown, Icons.arrow_drop_down)),
              (PadButton.left, _Sign(l10n.padLeft, Icons.arrow_left)),
            ], change),
            PadPart.buttons => _Cross([
              for (final button in const [
                PadButton.y,
                PadButton.b,
                PadButton.a,
                PadButton.x,
              ])
                (button, sign(button)),
            ], change),
            PadPart.start => press(PadButton.start),
            PadPart.back => press(PadButton.back),
            PadPart.guide => press(PadButton.guide),
            PadPart.a => press(PadButton.a),
            PadPart.b => press(PadButton.b),
            PadPart.x => press(PadButton.x),
            PadPart.y => press(PadButton.y),
            PadPart.leftPress => press(PadButton.leftStick),
            PadPart.rightPress => press(PadButton.rightStick),
          },
        ),
      ),
    );
  }
}

String padPartName(L10n l10n, PadPart part, PadStyle style) {
  String sign(int button) => _signs[style]![button]!.name;
  final (left, right) = _triggers[style]!;
  return switch (part) {
    PadPart.leftTrigger => left,
    PadPart.rightTrigger => right,
    PadPart.leftBumper => sign(PadButton.leftBumper),
    PadPart.rightBumper => sign(PadButton.rightBumper),
    PadPart.leftStick => l10n.leftStick,
    PadPart.rightStick => l10n.rightStick,
    PadPart.cross => l10n.padCross,
    PadPart.buttons => l10n.padButtons,
    PadPart.start => sign(PadButton.start),
    PadPart.back => sign(PadButton.back),
    PadPart.guide => sign(PadButton.guide),
    PadPart.a => sign(PadButton.a),
    PadPart.b => sign(PadButton.b),
    PadPart.x => sign(PadButton.x),
    PadPart.y => sign(PadButton.y),
    PadPart.leftPress => sign(PadButton.leftStick),
    PadPart.rightPress => sign(PadButton.rightStick),
  };
}

/// What is on a button: an icon, or else its name.
class _Sign {
  const _Sign(this.name, [this.icon, this.color]);

  final String name;
  final IconData? icon;
  final Color? color;

  Widget face({double? size}) => icon == null
      ? Text(name, style: TextStyle(color: color))
      : Icon(icon, size: size, color: color);
}

const _green = Color(0xFF8BE08F),
    _red = Color(0xFFFF9A94),
    _blue = Color(0xFF9CC4FF),
    _yellow = Color(0xFFFFE082),
    _pink = Color(0xFFF8A8DC);

const _triggers = {
  PadStyle.xbox: ('LT', 'RT'),
  PadStyle.playstation: ('L2', 'R2'),
  PadStyle.nintendo: ('ZL', 'ZR'),
  PadStyle.retro: ('L2', 'R2'),
};

/// By the button of an Xbox controller at the same place.
const _signs = {
  PadStyle.xbox: {
    PadButton.y: _Sign('Y', null, _yellow),
    PadButton.b: _Sign('B', null, _red),
    PadButton.a: _Sign('A', null, _green),
    PadButton.x: _Sign('X', null, _blue),
    PadButton.leftBumper: _Sign('LB'),
    PadButton.rightBumper: _Sign('RB'),
    PadButton.leftStick: _Sign('LS'),
    PadButton.rightStick: _Sign('RS'),
    PadButton.start: _Sign('Start', Icons.menu),
    PadButton.back: _Sign('Back', Icons.filter_none),
    PadButton.guide: _Sign('Guide', Icons.home),
  },
  PadStyle.playstation: {
    PadButton.y: _Sign('Triangle', Icons.change_history, _green),
    PadButton.b: _Sign('Circle', Icons.circle_outlined, _red),
    PadButton.a: _Sign('Cross', Icons.close, _blue),
    PadButton.x: _Sign('Square', Icons.crop_square, _pink),
    PadButton.leftBumper: _Sign('L1'),
    PadButton.rightBumper: _Sign('R1'),
    PadButton.leftStick: _Sign('L3'),
    PadButton.rightStick: _Sign('R3'),
    PadButton.start: _Sign('Options', Icons.menu),
    PadButton.back: _Sign('Share', Icons.ios_share),
    PadButton.guide: _Sign('Home', Icons.home),
  },
  PadStyle.nintendo: {
    PadButton.y: _Sign('X'),
    PadButton.b: _Sign('A'),
    PadButton.a: _Sign('B'),
    PadButton.x: _Sign('Y'),
    PadButton.leftBumper: _Sign('L'),
    PadButton.rightBumper: _Sign('R'),
    PadButton.leftStick: _Sign('LS'),
    PadButton.rightStick: _Sign('RS'),
    PadButton.start: _Sign('Plus', Icons.add),
    PadButton.back: _Sign('Minus', Icons.remove),
    PadButton.guide: _Sign('Home', Icons.home),
  },
  PadStyle.retro: {
    PadButton.y: _Sign('X', null, _blue),
    PadButton.b: _Sign('A', null, _red),
    PadButton.a: _Sign('B', null, _yellow),
    PadButton.x: _Sign('Y', null, _green),
    PadButton.leftBumper: _Sign('L'),
    PadButton.rightBumper: _Sign('R'),
    PadButton.leftStick: _Sign('L3'),
    PadButton.rightStick: _Sign('R3'),
    PadButton.start: _Sign('Start', Icons.play_arrow),
    PadButton.back: _Sign('Select', Icons.crop_16_9),
    PadButton.guide: _Sign('Home', Icons.home),
  },
};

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

  /// Also as it goes away.
  void up();

  void _end(PointerEvent event) {
    if (event.pointer != _finger) return;
    setState(() {
      _finger = null;
      up();
    });
  }

  /// A part that goes away, as when the device is turned, does not stay held over there.
  @override
  void dispose() {
    if (held) up();
    super.dispose();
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
void _tap(
  BuildContext context,
  _Change change,
  void Function(PadState pad, bool down) press,
) {
  change((pad) => press(pad, true));
  Future.delayed(const Duration(milliseconds: 100), () {
    if (context.mounted) change((pad) => press(pad, false));
  });
}

class _Press extends StatefulWidget {
  const _Press(this.sign, this.button, this.size, this.change);

  final _Sign sign;
  final int button;
  final Size size;
  final _Change change;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends _HeldState<_Press> {
  @override
  void down(Offset at) =>
      widget.change((pad) => pad.press(widget.button, true));

  @override
  void up() => widget.change((pad) => pad.press(widget.button, false));

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.sign.name,
    excludeSemantics: true,
    onTap: () => _tap(
      context,
      widget.change,
      (pad, down) => pad.press(widget.button, down),
    ),
    child: listen(
      _Face(
        size: widget.size,
        pressed: held,
        // The ones that belong to the thumb are round.
        radius: widget.size.height > 48 ? widget.size.height : 14,
        child: widget.sign.face(),
      ),
    ),
  );
}

/// shortcut: a finger on glass only presses it fully; let it slide when a game needs half a trigger.
class _Trigger extends StatefulWidget {
  const _Trigger(this.name, this.set, this.change);

  final String name;
  final void Function(PadState pad, double at) set;
  final _Change change;

  @override
  State<_Trigger> createState() => _TriggerState();
}

class _TriggerState extends _HeldState<_Trigger> {
  @override
  void down(Offset at) => widget.change((pad) => widget.set(pad, 1));

  @override
  void up() => widget.change((pad) => widget.set(pad, 0));

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.name,
    excludeSemantics: true,
    onTap: () => _tap(
      context,
      widget.change,
      (pad, down) => widget.set(pad, down ? 1 : 0),
    ),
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
  const _Stick(this.name, this.button, this.set, this.change);

  final String name;
  final int button;
  final void Function(PadState pad, Offset at) set;
  final _Change change;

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
      widget.change((pad) => pad.press(widget.button, true));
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
    widget.change((pad) => widget.set(pad, _at));
  }

  @override
  void up() {
    _at = Offset.zero;
    widget.change(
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
  const _Cross(this.buttons, this.change);

  final List<(int, _Sign)> buttons;
  final _Change change;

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
            (at) => crossed(at, [for (final (bit, _) in widget.buttons) bit]),
          )
          .fold(0, (all, bits) => all | bits),
    );
  }

  void _press(int pressed) {
    if (pressed == _pressed) return;
    _tell(pressed);
    setState(() => _pressed = pressed);
  }

  void _tell(int pressed) {
    final all = widget.buttons.fold(0, (all, button) => all | button.$1);
    widget.change((pad) => pad.buttons = pad.buttons & ~all | pressed);
  }

  @override
  void dispose() {
    if (_pressed != 0) _tell(0);
    super.dispose();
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
          for (final (i, (bit, sign)) in widget.buttons.indexed)
            Align(
              alignment: const [
                Alignment.topCenter,
                Alignment.centerRight,
                Alignment.bottomCenter,
                Alignment.centerLeft,
              ][i],
              child: Semantics(
                button: true,
                label: sign.name,
                excludeSemantics: true,
                onTap: () => _tap(
                  context,
                  widget.change,
                  (pad, down) => pad.press(bit, down),
                ),
                child: _Face(
                  size: const Size.square(48),
                  pressed: _pressed & bit != 0,
                  child: sign.face(size: sign.color == null ? 36 : 24),
                ),
              ),
            ),
        ],
      ),
    ),
  );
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
