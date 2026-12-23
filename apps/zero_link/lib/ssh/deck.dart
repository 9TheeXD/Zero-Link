import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'terminal.dart';
import 'terminal_prefs.dart';

enum Below { nothing, keyboard, keys }

/// The place below a terminal on phones and tablets, where the keyboard and the panel of keys take
/// turns. It gets its full height at once and keeps it while they do: each new size of a terminal
/// makes the shell draw its screen again.
class Deck extends ChangeNotifier with WidgetsBindingObserver {
  Deck() {
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  /// A terminal that opens brings the keyboard with it.
  Below below = Below.keyboard;

  /// The panel shows the saved commands instead of the keys.
  bool commands = false;

  /// From the bottom of the window.
  double height = 0;

  /// The keyboard of the terminal that has the focus.
  ({VoidCallback open, VoidCallback close})? keyboard;

  /// A dialog has the focus for a while, and gives it back.
  bool _covered = false;
  set covered(bool covered) {
    if (_covered && !covered) _settle(_patience);
    _covered = covered;
  }

  /// A keyboard can take this long to start.
  static const _patience = Duration(milliseconds: 1200);

  final _view = WidgetsBinding.instance.platformDispatcher.implicitView!;
  late Size _size = _view.physicalSize;
  double _inset = 0;
  Timer? _timer;

  /// What the keyboard and the system's own bar leave of the place.
  double get free => max(
    0,
    height -
        max(_view.viewInsets.bottom, _view.viewPadding.bottom) /
            _view.devicePixelRatio,
  );

  double get _remembered {
    final size = _view.physicalSize / _view.devicePixelRatio;
    final wide = size.width > size.height;
    return terminalPrefs.keyboardHeight(wide: wide) ??
        size.height *
            switch (wide) {
              true => 0.5,
              false => size.width < 600 ? 0.38 : 0.28,
            };
  }

  @override
  void didChangeMetrics() {
    final inset = _view.viewInsets.bottom / _view.devicePixelRatio;
    final turned = _view.physicalSize != _size;
    if (inset == _inset && !turned) return;
    final rises = inset > _inset;
    _size = _view.physicalSize;
    _inset = inset;
    if (turned) height = 0;
    if (inset > 0) {
      if (rises && keyboard != null && below == Below.nothing) {
        below = Below.keyboard;
      }
      _grow(max(inset, height == 0 ? _remembered : height));
      _settle(const Duration(milliseconds: 250));
    } else if (below == Below.keys) {
      _grow(height == 0 ? _remembered : height);
    } else if (!_covered) {
      if (keyboard != null && !turned) below = Below.nothing;
      _grow(0);
    }
  }

  void _grow(double to) {
    height = to;
    notifyListeners();
  }

  void _settle(Duration after) {
    _timer?.cancel();
    _timer = Timer(after, () {
      if (below == Below.keys) {
        if (_inset == 0) _grow(_remembered);
      } else if (_inset > 0) {
        // A real keyboard brings only a low bar, which is not worth remembering.
        if (keyboard != null && _inset > 150) {
          final size = _view.physicalSize;
          terminalPrefs.setKeyboardHeight(
            _inset,
            wide: size.width > size.height,
          );
        }
        _grow(_inset);
      } else if (!_covered) {
        _grow(0);
      }
    });
  }

  void showKeyboard(LiveTerminal live) {
    below = Below.keyboard;
    final open = keyboard?.open;
    open == null ? live.focus.requestFocus() : open();
    if (_inset == 0) _settle(_patience);
    notifyListeners();
  }

  void showKeys({bool commands = false}) {
    below = Below.keys;
    this.commands = commands;
    keyboard?.close();
    _grow(height == 0 ? _remembered : height);
  }

  void hide() {
    below = Below.nothing;
    keyboard?.close();
    _grow(_inset == 0 ? 0 : height);
  }
}
