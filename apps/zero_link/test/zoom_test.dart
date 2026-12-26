import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/screen/input_prefs.dart';
import 'package:zero_link/screen/touch_area.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/api/screen.dart';
import 'package:zl_video/zl_video.dart';

import 'fakes.dart';
import 'screen_test.dart' hide main;

final _onPc = TargetPlatformVariant({
  TargetPlatform.windows,
  TargetPlatform.linux,
});

const _shortcut = [
  LogicalKeyboardKey.controlLeft,
  LogicalKeyboardKey.altLeft,
  LogicalKeyboardKey.shiftLeft,
];

Rect _area(WidgetTester tester) => tester.getRect(find.byType(TouchArea));
Rect _picture(WidgetTester tester) => tester.getRect(find.byType(VideoView));

/// How many times as wide the picture is as at first.
double _zoom(WidgetTester tester) =>
    tester.state<TouchAreaState>(find.byType(TouchArea)).zoom;

Future<void> _zoomTo(WidgetTester tester, double zoom) async {
  tester.state<TouchAreaState>(find.byType(TouchArea)).zoomBy(zoom);
  await tester.pump();
}

/// The thumb that takes the mouse, if one is seen.
Rect? _bar(WidgetTester tester, Axis axis) {
  for (final bar in tester.widgetList<AnimatedOpacity>(
    find.descendant(
      of: find.byType(TouchArea),
      matching: find.byType(AnimatedOpacity),
    ),
  )) {
    final rect = tester.getRect(find.byWidget(bar));
    final along = axis == Axis.horizontal
        ? rect.width > rect.height
        : rect.height > rect.width;
    if (along && bar.opacity == 1) return rect;
  }
  return null;
}

Future<TestGesture> _mouse(WidgetTester tester, Offset at) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(at);
  await tester.pump();
  return mouse;
}

/// That the other device's pointer is at what is under [at].
void _expectUnder(WidgetTester tester, Offset at) {
  final picture = _picture(tester);
  final sent = rust.inputs.whereType<ViewInput_MoveTo>().last;
  int part(double at, double whole) =>
      (at / whole * 65535).round().clamp(0, 65535);
  expect(sent.x, closeTo(part(at.dx - picture.left, picture.width), 2));
  expect(sent.y, closeTo(part(at.dy - picture.top, picture.height), 2));
}

Future<void> _cursorAt(WidgetTester tester, int x, int y) async {
  rust.view.add(ViewEvent.cursor(x: x, y: y, visible: true));
  await tester.pump();
  await tester.pump();
}

/// Where that place of the display is on this screen.
Offset _here(WidgetTester tester, double x, double y) {
  final picture = _picture(tester);
  return picture.topLeft +
      Offset(x / 1920 * picture.width, y / 1080 * picture.height);
}

Future<void> _press(
  WidgetTester tester,
  PhysicalKeyboardKey key,
  LogicalKeyboardKey logical,
) async {
  for (final held in _shortcut) {
    await tester.sendKeyDownEvent(held);
  }
  await tester.sendKeyDownEvent(logical, physicalKey: key);
  // The hand can let go in any order.
  for (final held in _shortcut) {
    await tester.sendKeyUpEvent(held);
  }
  await tester.sendKeyUpEvent(logical, physicalKey: key);
  await tester.pump();
}

void main() {
  useFakes();

  testWidgets('a pinch on a touchpad zooms, a scroll never does', (
    tester,
  ) async {
    await openScreen(tester, size: desktop);
    final at = _area(tester).center + const Offset(100, 50);
    final under = (at - _picture(tester).topLeft) / _picture(tester).width;
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);

    await pad.panZoomStart(at);
    // Windows says that a pinch slides, too.
    await pad.panZoomUpdate(at, scale: 1.02, pan: const Offset(-18, -9));
    await pad.panZoomUpdate(at, scale: 1.1, pan: const Offset(-90, -45));
    await pad.panZoomUpdate(at, scale: 2.2, pan: const Offset(-990, -495));
    await pad.panZoomEnd();
    await tester.pump();
    expect(_zoom(tester), closeTo(2, 0.001));
    final now = (at - _picture(tester).topLeft) / _picture(tester).width;
    expect((now - under).distance, lessThan(0.001));
    expect(rust.inputs, isEmpty, reason: 'nothing of it goes there');

    // Fingers never keep the same distance.
    await pad.panZoomStart(at);
    for (var i = 1; i <= 10; i++) {
      await pad.panZoomUpdate(
        at,
        scale: i.isEven ? 1.03 : 0.98,
        pan: Offset(0, i * 40),
      );
    }
    await pad.panZoomEnd();
    await tester.pump();
    expect(_zoom(tester), closeTo(2, 0.001));
    final scrolled = rust.inputs.cast<ViewInput_Scroll>().map((s) => s.dy);
    expect(scrolled.reduce((a, b) => a + b), closeTo(-10, 0.01));
    await leave(tester);
  }, variant: _onPc);

  testWidgets('one finger that stays zooms with the other one', (tester) async {
    await openScreen(tester);
    final at = _area(tester).center;
    final still = await tester.startGesture(at);
    final other = await tester.startGesture(at + const Offset(60, 0));
    for (var i = 0; i < 12; i++) {
      await other.moveBy(const Offset(8, 0));
    }
    await other.up();
    await still.up();
    await tester.pump();
    expect(_zoom(tester), greaterThan(1.5));
    expect(rust.inputs, isEmpty);
    await leave(tester);
  });

  testWidgets('keys zoom, and Ctrl and the wheel go to the other device', (
    tester,
  ) async {
    await openScreen(tester, size: desktop);
    await _press(tester, PhysicalKeyboardKey.equal, LogicalKeyboardKey.equal);
    expect(_zoom(tester), 1.25);
    expect(rust.inputs, isNot(contains(key(0x2e, true))));
    expect(rust.inputs, isNot(contains(key(0x2e, false))));
    await _press(tester, PhysicalKeyboardKey.minus, LogicalKeyboardKey.minus);
    expect(_zoom(tester), 1);
    await _zoomTo(tester, 3);
    await _press(tester, PhysicalKeyboardKey.digit0, LogicalKeyboardKey.digit0);
    expect(_zoom(tester), 1);

    final wheel = PointerScrollEvent(
      position: _area(tester).center,
      scrollDelta: const Offset(0, -100),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    rust.inputs.clear();
    await tester.sendEventToBinding(wheel);
    expect(rust.inputs.single, isA<ViewInput_Scroll>());
    expect(_zoom(tester), 1);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    rust.inputs.clear();
    await tester.sendEventToBinding(wheel);
    expect(rust.inputs, isEmpty);
    expect(_zoom(tester), greaterThan(1.2));
    for (final held in _shortcut) {
      await tester.sendKeyUpEvent(held);
    }
    await leave(tester);
  }, variant: _onPc);

  testWidgets('who only looks zooms with Ctrl and the wheel', (tester) async {
    await openScreen(tester, allowed: mayView, size: desktop);
    final at = _area(tester).center;
    void wheel(double by) => tester.binding.handlePointerEvent(
      PointerScrollEvent(position: at, scrollDelta: Offset(0, by)),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    for (var i = 0; i < 5; i++) {
      wheel(-100);
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(_zoom(tester), greaterThan(2));
    final before = _picture(tester).top;
    wheel(50);
    await tester.pump();
    expect(_picture(tester).top, closeTo(before - 50, 0.01));
    await leave(tester);
  }, variant: _onPc);

  testWidgets('a mouse at the edge takes the picture along, to its end', (
    tester,
  ) async {
    await openScreen(tester, size: desktop);
    final area = _area(tester);
    final mouse = await _mouse(tester, area.center);
    await _zoomTo(tester, 2);
    _expectUnder(tester, area.center);

    // Away from the edge nothing moves.
    final before = _picture(tester);
    await mouse.moveTo(area.center + const Offset(200, 0));
    await tester.pump(const Duration(seconds: 1));
    expect(_picture(tester), before);
    _expectUnder(tester, area.center + const Offset(200, 0));

    final edge = Offset(area.right - 1, area.center.dy);
    await mouse.moveTo(edge);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final along = _picture(tester);
    expect(along.left, inExclusiveRange(area.right - along.width, before.left));
    expect(along.top, before.top);
    _expectUnder(tester, edge);

    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(_picture(tester).right, closeTo(area.right, 0.01));
    _expectUnder(tester, edge);
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'it is over');

    // What is at the edge there can be clicked at once.
    rust.inputs.clear();
    await mouse.down(edge);
    await mouse.up();
    expect(rust.inputs, containsAllInOrder([left(true), left(false)]));

    // Away from the picture it stops.
    await mouse.moveTo(Offset(area.left + 1, area.center.dy));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await mouse.moveTo(tester.getCenter(find.byTooltip('More')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final left0 = _picture(tester).left;
    await tester.pump(const Duration(milliseconds: 500));
    expect(_picture(tester).left, left0);
    await mouse.removePointer();
    await leave(tester);
  }, variant: _onPc);

  testWidgets('a mouse that keeps the middle gets everywhere', (tester) async {
    final state = await openScreen(tester, size: desktop);
    state.input.set(InputPref.follow, Follow.centre.index);
    final area = _area(tester);
    final mouse = await _mouse(tester, area.center);
    await _zoomTo(tester, 4);
    expect((_picture(tester).center - area.center).distance, lessThan(0.01));
    for (final at in [
      area.topLeft + const Offset(1, 1),
      area.bottomRight - const Offset(1, 1),
      area.center + const Offset(37, 21),
    ]) {
      // Two in one frame: the second must not count from where the picture was at the first.
      await mouse.moveTo(area.center);
      await mouse.moveTo(at);
      await tester.pump();
      _expectUnder(tester, at);
      final still = _picture(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(_picture(tester), still);
    }
    await mouse.moveTo(area.bottomRight - const Offset(1, 1));
    await tester.pump();
    expect(
      (_picture(tester).bottomRight - area.bottomRight).distance,
      lessThan(8),
    );
    await mouse.removePointer();
    await leave(tester);
  }, variant: _onPc);

  testWidgets('the picture goes with a pointer that moves in steps', (
    tester,
  ) async {
    final state = await openScreen(tester);
    final area = _area(tester);
    await _cursorAt(tester, 960, 540);
    await _zoomTo(tester, 4);
    final first = _picture(tester);
    await _cursorAt(tester, 980, 540);
    expect(_picture(tester), first, reason: 'it is well in sight');
    await _cursorAt(tester, 1500, 540);
    final edge = _here(tester, 1500, 540);
    expect(edge.dx, closeTo(area.right - 48, 0.01));
    await _cursorAt(tester, 1919, 540);
    expect(_picture(tester).right, closeTo(area.right, 0.01));

    state.input.set(InputPref.follow, Follow.centre.index);
    await _cursorAt(tester, 900, 540);
    expect(_here(tester, 900, 540).dx, closeTo(area.center.dx, 0.01));
    await _cursorAt(tester, 3, 540);
    expect(_picture(tester).left, closeTo(area.left, 0.01));
    // Zooming keeps it there.
    await _cursorAt(tester, 900, 540);
    await _zoomTo(tester, 1.5);
    expect(_here(tester, 900, 540).dx, closeTo(area.center.dx, 0.01));

    state.input.set(InputPref.follow, Follow.off.index);
    await tester.pump();
    final off = _picture(tester);
    await _cursorAt(tester, 1900, 1000);
    expect(_picture(tester), off);
    await leave(tester);
  });

  testWidgets('a captured mouse takes the picture along', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('zl_video'),
      (call) async => switch (call.method) {
        'create' => 1,
        'captureMouse' => true,
        _ => null,
      },
    );
    await openScreen(tester, size: desktop);
    final area = _area(tester);
    final mouse = await _mouse(tester, area.center);
    await _zoomTo(tester, 4);
    final before = _picture(tester);
    // The mouse says itself where it is.
    await _cursorAt(tester, 1900, 540);
    expect(_picture(tester), before);
    await tester.tap(find.byTooltip('Capture the mouse, for games'));
    await tester.pump();
    await _cursorAt(tester, 1919, 541);
    expect(_picture(tester).right, closeTo(area.right, 0.01));
    await mouse.removePointer();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    for (final held in _shortcut) {
      await tester.sendKeyUpEvent(held);
    }
    await settle(tester);
    await leave(tester);
  }, variant: _onPc);

  testWidgets('it does not run away from a pen', (tester) async {
    await openScreen(tester);
    await _zoomTo(tester, 4);
    final before = _picture(tester);
    final pen = await tester.startGesture(
      _area(tester).center,
      kind: PointerDeviceKind.stylus,
    );
    await _cursorAt(tester, 1900, 1000);
    expect(_picture(tester), before);
    await pen.up();
    await tester.pump(const Duration(seconds: 1));
    await leave(tester);
  });

  testWidgets('it does not run away from a finger that points', (tester) async {
    await openScreen(tester);
    await tester.tap(find.byTooltip('Use as a touchscreen'));
    await tester.pump();
    await _zoomTo(tester, 4);
    final before = _picture(tester);
    await _cursorAt(tester, 1900, 1000);
    expect(_picture(tester), before);
    await leave(tester);
  });

  testWidgets('who only looks sees where the pointer goes, unless they moved '
      'on', (tester) async {
    await openScreen(tester, allowed: mayView);
    await _cursorAt(tester, 960, 540);
    await _zoomTo(tester, 4);
    final before = _picture(tester);
    await _cursorAt(tester, 1300, 540);
    expect(_picture(tester).left, lessThan(before.left));
    await tester.dragFrom(_area(tester).center, const Offset(300, 0));
    await tester.pump();
    final moved = _picture(tester);
    await _cursorAt(tester, 1310, 540);
    expect(_picture(tester), moved);
    await leave(tester);
  });

  testWidgets('scrollbars stay where nothing follows, and a mouse drags them', (
    tester,
  ) async {
    final state = await openScreen(tester, size: desktop);
    state.input.set(InputPref.follow, Follow.off.index);
    await tester.pump(const Duration(seconds: 2));
    expect(_bar(tester, Axis.horizontal), isNull, reason: 'nothing is hidden');
    await _zoomTo(tester, 2);
    await tester.pump(const Duration(seconds: 2));
    final area = _area(tester);
    final before = _picture(tester);
    final bar = _bar(tester, Axis.horizontal)!;
    final mouse = await _mouse(tester, bar.center);
    rust.inputs.clear();
    await mouse.down(bar.center);
    await mouse.moveTo(bar.center + const Offset(30, 200));
    await tester.pump();
    expect(_bar(tester, Axis.horizontal)!.left, closeTo(bar.left + 30, 0.01));
    expect(_picture(tester).left, lessThan(before.left - 30));
    expect(_picture(tester).top, before.top);

    // As far as it goes. Then the edge of the picture is beside the other bar, not under it.
    await mouse.moveTo(bar.center + const Offset(5000, 0));
    await tester.pump();
    expect(_picture(tester).right, closeTo(area.right - Framing.barRoom, 0.01));
    await mouse.moveTo(bar.center);
    await tester.pump();
    expect((_picture(tester).topLeft - before.topLeft).distance, lessThan(.01));
    await mouse.up();
    expect(
      rust.inputs.where((i) => i is! ViewInput_MoveTo),
      isEmpty,
      reason: 'the other device is not clicked',
    );

    // Beside the bar it is.
    rust.inputs.clear();
    await mouse.down(area.center);
    await mouse.up();
    expect(rust.inputs, containsAllInOrder([left(true), left(false)]));
    await mouse.removePointer();
    await leave(tester);
  }, variant: _onPc);

  testWidgets('scrollbars that come and go never take a click', (tester) async {
    await openScreen(tester, size: desktop);
    await _zoomTo(tester, 2);
    final bar = _bar(tester, Axis.vertical)!;
    await tester.tapAt(bar.center, kind: PointerDeviceKind.mouse);
    expect(rust.inputs, containsAllInOrder([left(true), left(false)]));
    await tester.pump(const Duration(seconds: 2));
    expect(_bar(tester, Axis.vertical), isNull);
    await leave(tester);
  }, variant: _onPc);

  testWidgets('as a touchscreen, the menu zooms and the bars move', (
    tester,
  ) async {
    await openScreen(tester);
    await tester.tap(find.byTooltip('Use as a touchscreen'));
    await tester.pump();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pump();
    }
    expect(find.text('244%'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    final before = _picture(tester);
    final bar = _bar(tester, Axis.horizontal)!;
    rust.inputs.clear();
    await tester.dragFrom(bar.center, const Offset(60, 0));
    await tester.pump();
    expect(_picture(tester).left, lessThan(before.left));
    expect(rust.inputs, isEmpty);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Whole screen'));
    await tester.pump();
    expect(find.text('100%'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await leave(tester);
  });

  for (final os in [DeviceOs.windows, DeviceOs.android]) {
    testWidgets('how the picture follows is chosen for $os, and kept', (
      tester,
    ) async {
      final state = await openScreen(
        tester,
        os: os,
        size: const Size(360, 740),
      );
      state.setLanguage('th');
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('เพิ่มเติม'));
      await tester.tap(find.byTooltip('เพิ่มเติม'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ตัวชี้ ซูม และจอยเกม'));
      await tester.pumpAndSettle();
      expect(state.input.follow, Follow.edge);
      final off = find.text('ไม่ตาม เลื่อนเองหรือใช้แถบเลื่อน');
      await tester.ensureVisible(off);
      await tester.pumpAndSettle();
      await tester.tap(off);
      await tester.pump();
      expect(state.input.follow, Follow.off);
      await tester.tap(find.text('ปิด'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  test('a saved choice comes back', () {
    final saved = <String, String>{};
    InputPrefs((key, value) => saved[key] = value)
        .set(InputPref.follow, Follow.centre.index);
    expect((InputPrefs((_, _) {})..load(saved)).follow, Follow.centre);
  });
}
