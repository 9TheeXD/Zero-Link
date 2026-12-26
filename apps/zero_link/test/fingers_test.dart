import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zero_link/screen/remote_screen.dart';
import 'package:zero_link/screen/touch_area.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/api/screen.dart';

import 'fakes.dart';
import 'screen_test.dart' hide main;

/// The number and place of each finger in the last message.
Map<int, (int, int)> get _down => {
  for (final finger in (rust.inputs.last as ViewInput_Touch).fingers)
    finger.id: (finger.x, finger.y),
};

ViewPen? get _pen => (rust.inputs.last as ViewInput_Pen).pen;

Future<void> _touchscreen(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Use as a touchscreen'));
  await tester.pump();
}

void main() {
  useFakes();

  for (final os in [DeviceOs.windows, DeviceOs.android]) {
    testWidgets('every finger goes to $os as it is', (tester) async {
      await openScreen(tester, os: os);
      // A phone has no pointer, and so no other way.
      if (os != DeviceOs.android) await _touchscreen(tester);
      final area = tester.getRect(find.byType(TouchArea));
      final a = await tester.startGesture(area.center);
      expect(_down.keys, [0]);
      expect(_down[0]!.$1, closeTo(32768, 2));
      final b = await tester.startGesture(area.center + const Offset(39, 0));
      expect(_down.keys, [0, 1]);
      expect(_down[1]!.$1, closeTo(32768 + 6554, 2));
      await b.moveBy(const Offset(39, 0));
      expect(_down[0]!.$1, closeTo(32768, 2));
      expect(_down[1]!.$1, closeTo(32768 + 13107, 2));
      await a.up();
      expect(_down.keys, [1], reason: 'the other one keeps its number');
      final c = await tester.startGesture(area.center);
      expect(_down.keys, unorderedEquals([0, 1]));
      // Beside the picture there is nothing to touch.
      rust.inputs.clear();
      final beside = await tester.startGesture(
        area.topCenter + const Offset(0, 5),
      );
      await beside.up();
      expect(rust.inputs, isEmpty);

      if (os == DeviceOs.android) {
        await b.cancel();
        await c.cancel();
        await leave(tester);
        return;
      }
      await tester.tap(find.byTooltip('Use as a touchpad'));
      await tester.pump();
      expect(_down, isEmpty, reason: 'nothing stays held');
      rust.inputs.clear();
      await b.up();
      await c.cancel();
      expect(rust.inputs, isEmpty);
      await leave(tester);
    });
  }

  testWidgets('a protected screen gets what a mouse does', (tester) async {
    await openScreen(tester);
    await _touchscreen(tester);
    final at = tester.getCenter(find.byType(TouchArea));
    final finger = await tester.startGesture(at);
    expect(_down.keys, [0]);
    rust.view.add(const ViewEvent.protected(number: 1));
    await settle(tester);
    await finger.up();
    expect(_down, isEmpty, reason: 'nothing stays held');
    await tester.tap(find.text('Use this screen'));
    await settle(tester);
    rust.inputs.clear();
    await tester.tapAt(at);
    await tester.pump(const Duration(seconds: 1));
    expect(rust.inputs, containsAllInOrder([left(true), left(false)]));
    expect(rust.inputs.whereType<ViewInput_Touch>(), isEmpty);
    await leave(tester);
  });

  testWidgets('a pen draws with its pressure, and the hand under it does not', (
    tester,
  ) async {
    await openScreen(tester);
    final at = tester.getCenter(find.byType(TouchArea));
    void send(PointerEvent event) => tester.binding.handlePointerEvent(event);
    const stylus = PointerDeviceKind.stylus;

    send(PointerAddedEvent(kind: stylus, position: at));
    send(
      PointerHoverEvent(
        kind: stylus,
        position: at,
        pressureMin: 0,
        pressureMax: 4,
        tilt: pi / 6,
      ),
    );
    expect((_pen!.pressure, _pen!.tiltX, _pen!.tiltY), (0, 0, 30));
    send(
      PointerDownEvent(
        kind: stylus,
        pointer: 90,
        position: at,
        pressure: 2,
        pressureMin: 0,
        pressureMax: 4,
        buttons: kPrimaryButton | kPrimaryStylusButton,
      ),
    );
    expect((_pen!.pressure, _pen!.button, _pen!.eraser), (512, true, false));
    // The palm, also when the pen has not moved for long.
    await tester.pump(const Duration(seconds: 3));
    rust.inputs.clear();
    final palm = await tester.startGesture(at + const Offset(20, 40));
    await palm.up();
    expect(rust.inputs, isEmpty);
    // The softest touch is still one.
    send(
      PointerMoveEvent(
        kind: stylus,
        pointer: 90,
        position: at,
        pressure: 0,
        pressureMin: 0,
        pressureMax: 4,
      ),
    );
    expect(_pen!.pressure, 1);
    send(PointerUpEvent(kind: stylus, pointer: 90, position: at));
    expect(_pen!.pressure, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(_pen, isNull, reason: 'it is away');

    send(
      PointerDownEvent(
        kind: PointerDeviceKind.invertedStylus,
        pointer: 91,
        position: at,
        pressure: 1,
      ),
    );
    expect(_pen!.eraser, isTrue);
    send(
      PointerUpEvent(
        kind: PointerDeviceKind.invertedStylus,
        pointer: 91,
        position: at,
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    // And then fingers are fingers again.
    rust.inputs.clear();
    await tester.tapAt(at);
    expect(rust.inputs, [left(true), left(false)]);
    await leave(tester);
  });

  testWidgets('for an older device a pen is a finger', (tester) async {
    final state = await openScreen(tester);
    state.peers.single.minor = 2;
    final at = tester.getCenter(find.byType(TouchArea));
    final pen = await tester.startGesture(at, kind: PointerDeviceKind.stylus);
    await pen.up();
    expect(rust.inputs, [left(true), left(false)]);
    await leave(tester);
  });

  test('how a pen leans', () {
    // It points up: its end is towards the user.
    expect(penTilt(pi / 4, 0), (0, 45));
    // It points to the left: its end is on the right.
    expect(penTilt(pi / 4, -pi / 2), (45, 0));
    expect(penTilt(pi / 2, pi), (0, -90));
    expect(penTilt(0, 1), (0, 0));
  });
}
