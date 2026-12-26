import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import 'pad_layout.dart';

/// How this device's fingers, mouse, controllers and toolbar work on a viewed screen, mostly in percent.
enum InputPref {
  /// Of the pointer, for a hand that moves slowly.
  speed(25, 300, 100),

  /// How much faster than that a fast hand can get.
  acceleration(0, 300, 0),

  /// Of the controller on this screen.
  controllerSize(60, 150, 100),

  /// How much of it can be seen over the picture.
  controllerOpacity(20, 100, 100),

  /// The index of a [Gyro].
  gyro(0, 2, 0),
  gyroSpeed(25, 300, 100),

  /// The index of a [Follow].
  follow(0, 2, 0),

  /// The index of a [BarSide].
  bar(0, 4, 0),
  barHidden(0, 1, 0);

  const InputPref(this.min, this.max, this.usual);

  final int min, max, usual;
}

/// What turning this device does while a controller is in use.
enum Gyro { off, stick, mouse }

/// When a zoomed picture goes along with the pointer: as it gets to the edge of what is seen, always
/// so that it stays in the middle, or never.
enum Follow { edge, centre, off }

/// Where the toolbar is. By itself it goes where the picture leaves room.
enum BarSide { automatic, left, top, right, bottom }

class InputPrefs extends ChangeNotifier {
  InputPrefs(this._write);

  final void Function(String key, String value) _write;
  final _set = <InputPref, int>{};

  /// The controllers for this screen.
  PadLayouts pads = PadLayouts();

  /// [pads] were changed. Not saved while a finger still moves something.
  void padsChanged({bool save = true}) {
    if (save) _write('pads', pads.save());
    notifyListeners();
  }

  int operator [](InputPref pref) => _set[pref] ?? pref.usual;
  Gyro get gyro => Gyro.values[this[InputPref.gyro]];
  Follow get follow => Follow.values[this[InputPref.follow]];
  BarSide get bar => BarSide.values[this[InputPref.bar]];
  bool get barHidden => this[InputPref.barHidden] == 1;

  void load(Map<String, dynamic> saved) {
    for (final pref in InputPref.values) {
      final value = int.tryParse('${saved['input-${pref.name}']}');
      if (value != null) _set[pref] = value.clamp(pref.min, pref.max);
    }
    if (saved['pads'] case final String layouts) pads.read(layouts);
  }

  /// Not saved while a slider still moves.
  void set(InputPref pref, int value, {bool save = true}) {
    _set[pref] = value;
    if (save) _write('input-${pref.name}', '$value');
    notifyListeners();
  }

  /// How many times as far the pointer goes as the hand, at [pace] in pixels of the hand per
  /// millisecond.
  double curve(double pace) =>
      this[InputPref.speed] /
      100 *
      (1 + this[InputPref.acceleration] / 100 * pace / (pace + 1));
}

/// Turns the moves of a hand into those of the pointer.
class PointerPace {
  PointerPace(this._prefs);

  final InputPrefs _prefs;
  double _pace = 0;
  Duration _last = Duration.zero;

  Offset move(Offset by, Duration at) {
    final passed = (at - _last).inMicroseconds / 1000;
    _last = at;
    // After a rest it starts slowly again. Single steps of a mouse come unevenly, so they are smoothed.
    if (passed > 100 || passed < 0) _pace = 0;
    _pace += (by.distance / passed.clamp(1, 100) - _pace) * 0.3;
    return by * _prefs.curve(_pace);
  }
}
