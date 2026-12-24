import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'remote_screen.dart';
import 'touch_area.dart' show wheelNotch;

/// Lies over the whole page while the mouse is captured: its buttons and wheel go to the other
/// device, wherever the pointer stopped here.
class CapturedMouse extends StatefulWidget {
  const CapturedMouse(this.screen, {super.key});

  final RemoteScreen screen;

  @override
  State<CapturedMouse> createState() => _CapturedMouseState();
}

class _CapturedMouseState extends State<CapturedMouse> {
  int _buttons = 0;

  void _onButtons(PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    widget.screen.changeButtons(_buttons, event.buttons);
    _buttons = event.buttons;
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.none,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onButtons,
      onPointerMove: _onButtons,
      onPointerUp: _onButtons,
      onPointerCancel: _onButtons,
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent) return;
        widget.screen.scroll(event.scrollDelta / wheelNotch(context));
      },
    ),
  );
}
