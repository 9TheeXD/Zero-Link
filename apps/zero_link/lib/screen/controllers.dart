import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:gamepads/gamepads.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../android.dart' show fromPlay, hasGitHub;
import '../src/rust/api/screen.dart' show ViewPad;
import 'input_prefs.dart';
import 'remote_screen.dart';

/// Where the owner of a Windows PC gets the driver that a controller needs there. This app does not
/// bring it: its maker has ended it. BSD-3-Clause. Null in the app from Google Play, which shows no way
/// to downloads.
final controllerDriverPage = hasGitHub && !fromPlay
    ? Uri.parse('https://github.com/nefarius/ViGEmBus/releases/latest')
    : null;

/// The bits of XInput.
abstract final class PadButton {
  static const up = 1, down = 2, left = 4, right = 8;
  static const start = 0x10, back = 0x20;
  static const leftStick = 0x40, rightStick = 0x80;
  static const leftBumper = 0x100, rightBumper = 0x200, guide = 0x400;
  static const a = 0x1000, b = 0x2000, x = 0x4000, y = 0x8000;
}

/// What is held on a controller. Sticks go from -1 to 1 with down as positive, as on a screen.
class PadState {
  PadState([this.gamepad]);

  /// Its id in this system. Null for the one on this screen.
  final String? gamepad;

  int buttons = 0;
  double leftTrigger = 0, rightTrigger = 0;
  Offset left = Offset.zero, right = Offset.zero;

  /// Some controllers say of a trigger only whether it is pressed. The others say both, and then how
  /// far counts.
  bool _analog = false;

  void press(int button, bool down) =>
      buttons = down ? buttons | button : buttons & ~button;

  static const _buttons = {
    GamepadButton.a: PadButton.a,
    GamepadButton.b: PadButton.b,
    GamepadButton.x: PadButton.x,
    GamepadButton.y: PadButton.y,
    GamepadButton.leftBumper: PadButton.leftBumper,
    GamepadButton.rightBumper: PadButton.rightBumper,
    GamepadButton.back: PadButton.back,
    GamepadButton.start: PadButton.start,
    GamepadButton.home: PadButton.guide,
    GamepadButton.leftStick: PadButton.leftStick,
    GamepadButton.rightStick: PadButton.rightStick,
    GamepadButton.dpadUp: PadButton.up,
    GamepadButton.dpadDown: PadButton.down,
    GamepadButton.dpadLeft: PadButton.left,
    GamepadButton.dpadRight: PadButton.right,
  };

  void update(NormalizedGamepadEvent event) {
    final value = event.value;
    switch (event.axis) {
      case GamepadAxis.leftStickX:
        left = Offset(value, left.dy);
      case GamepadAxis.leftStickY:
        left = Offset(left.dx, -value);
      case GamepadAxis.rightStickX:
        right = Offset(value, right.dy);
      case GamepadAxis.rightStickY:
        right = Offset(right.dx, -value);
      case GamepadAxis.leftTrigger:
        _analog = true;
        leftTrigger = value;
      case GamepadAxis.rightTrigger:
        _analog = true;
        rightTrigger = value;
      case null:
        switch (event.button!) {
          case GamepadButton.leftTrigger:
            if (!_analog) leftTrigger = value;
          case GamepadButton.rightTrigger:
            if (!_analog) rightTrigger = value;
          case final button:
            press(_buttons[button] ?? 0, value != 0);
        }
    }
  }

  /// [turn] is what turning this device adds to the right stick.
  ViewPad view(Offset turn) {
    int stick(double at) => (at.clamp(-1, 1) * 32767).round();
    int trigger(double at) => (at.clamp(0, 1) * 255).round();
    return ViewPad(
      buttons: buttons,
      leftTrigger: trigger(leftTrigger),
      rightTrigger: trigger(rightTrigger),
      leftX: stick(left.dx),
      leftY: stick(-left.dy),
      rightX: stick(right.dx + turn.dx),
      rightY: stick(-right.dy - turn.dy),
    );
  }
}

/// How fast this device turns to the right and downwards in radians per second, however it is held:
/// [spin] is what its gyroscope says, and [up] what its accelerometer does while it rests.
Offset turning((double, double, double) spin, (double, double, double) up) {
  final (x, y, z) = up;
  final whole = sqrt(x * x + y * y + z * z), flat = sqrt(x * x + y * y);
  if (whole == 0) return Offset.zero;
  final yaw = (spin.$1 * x + spin.$2 * y + spin.$3 * z) / whole;
  // Lying on its back it has no upper edge, so it counts as held upright.
  final (rightX, rightY) = flat < whole * 0.2
      ? (1.0, 0.0)
      : (y / flat, -x / flat);
  return Offset(-yaw, -(spin.$1 * rightX + spin.$2 * rightY));
}

/// The controllers of this device, for the other one: those connected here and the one on this
/// screen. They stay plugged in there until the view ends.
class Controllers extends ChangeNotifier {
  Controllers(this._screen) {
    _screen
      ..addListener(_onScreen)
      ..onRumble = _rumble
      ..onNoController = _missing;
    _prefs.addListener(_onPrefs);
    _lifecycle;
    _events = Gamepads.normalizedEvents.listen(_onEvent);
    _gone = Gamepads.onDisconnected.listen((event) => _unplug(event.gamepadId));
  }

  /// What the Linux half of core-input calls the ones it makes. One that this device is given by a
  /// third one must not go on from here.
  /// shortcut: on Windows such a one looks like any Xbox controller; tell them apart when somebody
  /// views on from a device that is being viewed.
  static const _ours = 'Zero Link controller';

  final RemoteScreen _screen;
  InputPrefs get _prefs => _screen.state.input;

  /// By their id over there.
  final _pads = List<PadState?>.filled(4, null);
  final _names = <String, Future<GamepadController?>>{};
  late final StreamSubscription<void> _events, _gone;
  late final _lifecycle = AppLifecycleListener(
    onInactive: () => _setAway(true),
    onResume: () => _setAway(false),
  );
  StreamSubscription<void>? _spins, _ups;
  Timer? _pulse;
  bool _away = false, _could = false;

  /// The other device cannot have one yet, and its owner has to do something about it.
  bool missing = false;
  VoidCallback? onMissing;

  /// Whether turning this device may move the pointer, where its owner chose that.
  bool mayPoint = true;

  /// Turning this device is wanted, but it cannot tell.
  bool noGyro = false;
  Offset _turn = Offset.zero;

  PadState? _own;
  bool get shown => _own != null;

  /// The one on this screen.
  void show(bool on) {
    if (on == shown) return;
    if (on) {
      final pad = PadState();
      if (!_plug(pad)) return;
      _own = pad;
      _sendAll();
    } else {
      final id = _pads.indexOf(_own);
      _own = null;
      _pads[id] = null;
      _screen.pad(id, null);
      _rumble(id, 0, 0);
    }
    _onPrefs();
    notifyListeners();
  }

  void change(void Function(PadState pad) change) {
    final own = _own;
    if (own == null) return;
    change(own);
    _send(own);
  }

  bool _plug(PadState pad) {
    final free = _pads.indexOf(null);
    if (free < 0) return false;
    if (missing) {
      // Its owner may have done it by now, so all are asked for again.
      missing = false;
      for (final (id, other) in _pads.indexed) {
        if (other != null) _screen.pad(id, null);
      }
    }
    _pads[free] = pad;
    return true;
  }

  Future<void> _onEvent(NormalizedGamepadEvent event) async {
    if (!_screen.takesControllers) return;
    final id = event.gamepadId;
    var pad = _pads.where((pad) => pad?.gamepad == id).firstOrNull;
    if (pad == null) {
      pad = PadState(id);
      if (!_plug(pad)) return;
      _onPrefs();
    }
    pad.update(event);
    if ((await (_names[id] ??= _find(id)))?.name == _ours) return;
    if (_pads.contains(pad)) _send(pad);
  }

  static Future<GamepadController?> _find(String id) async {
    try {
      return (await Gamepads.list()).where((pad) => pad.id == id).firstOrNull;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  void _unplug(String gamepad) {
    _names.remove(gamepad)?.then((controller) => controller?.dispose());
    final id = _pads.indexWhere((pad) => pad?.gamepad == gamepad);
    if (id < 0) return;
    _pads[id] = null;
    _screen.pad(id, null);
    _onPrefs();
  }

  void _send(PadState pad) {
    if (_away || missing) return;
    final turns = _pads.nonNulls.first == pad;
    _screen.pad(_pads.indexOf(pad), pad.view(turns ? _turn : Offset.zero));
  }

  void _sendAll() => _pads.nonNulls.forEach(_send);

  /// While another app is in front, it is that one's controller.
  void _setAway(bool away) {
    if (away) {
      _turn = Offset.zero;
      for (final (id, pad) in _pads.indexed) {
        if (pad != null && !missing) _screen.pad(id, PadState().view(_turn));
      }
    }
    _away = away;
    _onPrefs();
    if (!away) _sendAll();
  }

  /// Another view there starts without any.
  void _onScreen() {
    final can = _screen.takesControllers;
    if (can && !_could) {
      missing = false;
      _sendAll();
    }
    _could = can;
    _onPrefs();
  }

  void _missing() {
    if (missing) return;
    missing = true;
    show(false);
    onMissing?.call();
  }

  // Turning this device

  void _onPrefs() {
    final wanted =
        _prefs.gyro != Gyro.off &&
        !_away &&
        !missing &&
        _screen.takesControllers &&
        _pads.any((pad) => pad != null);
    if (wanted == (_spins != null)) return;
    if (!wanted) return _stopTurning();
    const often = Duration(milliseconds: 10);
    var up = (0.0, 1.0, 0.0);
    final time = Stopwatch()..start();
    // Slowly, so that a shake does not turn the world.
    double toward(double from, double to) => from + (to - from) * 0.05;
    _ups = accelerometerEventStream(samplingPeriod: often).listen(
      (event) => up = (
        toward(up.$1, event.x / 9.8),
        toward(up.$2, event.y / 9.8),
        toward(up.$3, event.z / 9.8),
      ),
      onError: _noGyro,
      cancelOnError: true,
    );
    _spins = gyroscopeEventStream(samplingPeriod: often).listen(
      (event) {
        final passed = time.elapsedMicroseconds / 1e6;
        time.reset();
        _turned(turning((event.x, event.y, event.z), up), min(passed, 0.1));
      },
      onError: _noGyro,
      cancelOnError: true,
    );
  }

  void _turned(Offset by, double seconds) {
    // A hand that holds still trembles.
    if (by.distance < 0.02) by = Offset.zero;
    by *= _prefs[InputPref.gyroSpeed] / 100;
    if (_prefs.gyro == Gyro.mouse) {
      // A quarter turn goes over a large display.
      if (by != Offset.zero && mayPoint) _screen.moveBy(by * seconds * 1500);
      by = Offset.zero;
    }
    // A third of a turn in a second is all that the stick has.
    by /= 2;
    if (by == _turn) return;
    _turn = by;
    if (_pads.nonNulls.firstOrNull case final pad?) _send(pad);
  }

  void _noGyro(Object _) {
    noGyro = true;
    notifyListeners();
  }

  void _stopTurning() {
    _spins?.cancel();
    _ups?.cancel();
    _spins = _ups = null;
    _turn = Offset.zero;
    noGyro = false;
  }

  // What the game wants to be felt

  Future<void> _rumble(int id, int heavy, int light) async {
    final gamepad = id < _pads.length ? _pads[id]?.gamepad : null;
    if (gamepad != null) {
      final controller = await _names[gamepad];
      // The longest there is. The other device says when it ends.
      final felt = await controller?.rumble(
        lowFrequency: heavy / 255,
        highFrequency: light / 255,
        duration: const Duration(seconds: 30),
      );
      if (felt ?? false) return;
    }
    // One without motors leaves it to the phone that it is on.
    _pulse?.cancel();
    if (heavy == 0 && light == 0 || !_screen.state.isMobile) return;
    final feel = switch (max(heavy, light)) {
      < 85 => HapticFeedback.lightImpact,
      < 170 => HapticFeedback.mediumImpact,
      _ => HapticFeedback.heavyImpact,
    };
    feel();
    _pulse = Timer.periodic(const Duration(milliseconds: 90), (_) => feel());
  }

  @override
  void dispose() {
    _screen
      ..removeListener(_onScreen)
      ..onRumble = null
      ..onNoController = null;
    _prefs.removeListener(_onPrefs);
    _events.cancel();
    _gone.cancel();
    _lifecycle.dispose();
    _stopTurning();
    _pulse?.cancel();
    for (final controller in _names.values) {
      controller.then((found) {
        found?.stopRumble();
        found?.dispose();
      });
    }
    super.dispose();
  }
}
