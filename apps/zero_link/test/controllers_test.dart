import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/screen/controllers.dart';
import 'package:zero_link/screen/input_prefs.dart';
import 'package:zero_link/screen/on_screen_pad.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/api/screen.dart';

import 'fakes.dart';
import 'screen_test.dart' hide main;

const _gamepads = MethodChannel('xyz.luan/gamepads');

/// How strong the motors of the real controller were asked to run.
final _felt = <(double, double)>[];
String _name = 'Xbox Wireless Controller';

ViewInput_Pad get _last => rust.inputs.last as ViewInput_Pad;

/// What the system says of a real controller.
Future<void> _says(
  WidgetTester tester,
  String method,
  Map<String, Object> what,
) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    _gamepads.name,
    _gamepads.codec.encodeMethodCall(
      MethodCall(method, {'gamepadId': '7', ...what}),
    ),
    null,
  );
  await settle(tester);
}

Future<void> _real(WidgetTester tester, String key, double value) =>
    _says(tester, 'onGamepadEvent', {
      'time': 0,
      'type': key.startsWith('AXIS') ? 'analog' : 'button',
      'key': key,
      'value': value,
    });

Finder _part(String label) => find.bySemanticsLabel(label);

void main() {
  useFakes();
  setUp(() {
    _felt.clear();
    _name = 'Xbox Wireless Controller';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_gamepads, (call) async {
          switch (call.method) {
            case 'listGamepads':
              return [
                {'id': '7', 'name': _name},
              ];
            case 'rumble':
              final asked = call.arguments as Map;
              _felt.add((asked['lowFrequency'], asked['highFrequency']));
              return true;
            case 'stopRumble':
              _felt.add((0, 0));
              return true;
          }
          return null;
        });
  });

  testWidgets('two thumbs on the controller of this screen', (tester) async {
    await openScreen(tester);
    await choose(tester, 'Game controller on this screen');
    await settle(tester);
    expect(_last.id, 0);
    expect(_last.pad!.buttons, 0);

    final stick = tester.getCenter(_part('Left stick'));
    final one = await tester.startGesture(stick);
    await one.moveBy(const Offset(0, -300));
    expect((_last.pad!.leftX, _last.pad!.leftY), (0, 32767));

    // From A to between A and B, which presses both.
    final a = tester.getCenter(_part('A')), b = tester.getCenter(_part('B'));
    final right = await tester.startGesture(a);
    expect(_last.pad!.buttons, PadButton.a);
    await right.moveTo((a + b) / 2);
    expect(_last.pad!.buttons, PadButton.a | PadButton.b);
    expect(_last.pad!.leftY, 32767, reason: 'the other thumb stays');
    await right.up();
    await one.up();
    expect(_last.pad!.buttons, 0);
    expect(_last.pad!.leftY, 0);

    final trigger = await tester.startGesture(tester.getCenter(_part('RT')));
    expect(_last.pad!.rightTrigger, 255);
    await trigger.up();
    // A second tap that stays pushes the stick in.
    await tester.tapAt(stick);
    final pushed = await tester.startGesture(stick);
    expect(_last.pad!.buttons, PadButton.leftStick);
    await pushed.up();
    expect(_last.pad!.buttons, 0);

    // Between the halves the picture is still a touchpad.
    rust.inputs.clear();
    await tester.tapAt(tester.getCenter(find.byType(OnScreenPad)));
    expect(rust.inputs, [left(true), left(false)]);

    await choose(tester, 'Game controller on this screen');
    await settle(tester);
    expect(_last.pad, isNull);
    await leave(tester);
  });

  testWidgets('a real controller goes there, and feels what the game wants', (
    tester,
  ) async {
    await openScreen(tester);
    await _real(tester, 'KEYCODE_BUTTON_A', 1);
    expect((_last.id, _last.pad!.buttons), (0, PadButton.a));
    await _real(tester, 'AXIS_X', 1);
    expect(_last.pad!.leftX, 32767);

    // The one on this screen is another one.
    await choose(tester, 'Game controller on this screen');
    await settle(tester);
    expect(_last.id, 1);

    rust.view.add(const ViewEvent.rumble(pad: 0, heavy: 255, light: 0));
    await settle(tester);
    expect(_felt, [(1.0, 0.0)]);
    rust.view.add(const ViewEvent.rumble(pad: 0, heavy: 0, light: 0));
    await settle(tester);
    expect(_felt.last, (0.0, 0.0));

    // It is another app's while that is in front, and nothing stays held.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    final rest = [
      for (final input in rust.inputs.whereType<ViewInput_Pad>())
        if (input.id == 0) input.pad!,
    ].last;
    expect((rest.buttons, rest.leftX), (0, 0));
    rust.inputs.clear();
    await _real(tester, 'KEYCODE_BUTTON_B', 1);
    expect(rust.inputs, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    final again = rust.inputs.first as ViewInput_Pad;
    expect(again.pad!.buttons, PadButton.a | PadButton.b);

    await _says(tester, 'onGamepadConnectionEvent', {
      'name': _name,
      'type': 'disconnected',
    });
    expect((_last.id, _last.pad), (0, null));
    await leave(tester);
  });

  testWidgets('a controller that is one of ours does not go round', (
    tester,
  ) async {
    _name = 'Zero Link controller';
    await openScreen(tester);
    await _real(tester, 'KEYCODE_BUTTON_A', 1);
    expect(rust.inputs, isEmpty);
    await leave(tester);
  });

  testWidgets('a PC without the driver says what it needs', (tester) async {
    await openScreen(tester);
    await choose(tester, 'Game controller on this screen');
    await settle(tester);
    rust.view.add(const ViewEvent.noController());
    await settle(tester);
    expect(find.text('desk needs a driver for controllers'), findsOneWidget);
    expect(find.textContaining('$controllerDriverPage'), findsOneWidget);
    // It would open here, but belongs on the PC.
    expect(find.text('Open official page'), findsNothing);
    expect(_last.pad, isNull);
    await tester.tap(find.text('Close'));
    await settle(tester);
    // Asked again, it may have it.
    await choose(tester, 'Game controller on this screen');
    await settle(tester);
    expect(_last.pad, isNotNull);
    await leave(tester);
  });

  testWidgets('older and viewed-only devices are offered none of it', (
    tester,
  ) async {
    for (final (allowed, os, minor) in [
      (mayBoth, DeviceOs.windows, 2),
      (mayView, DeviceOs.windows, 3),
      (mayBoth, DeviceOs.ios, 3),
    ]) {
      rust.reset();
      final state = await openScreen(tester, allowed: allowed, os: os);
      state.peers.single.minor = minor;
      rust.view.add(const ViewEvent.resized(width: 1920, height: 1080));
      await settle(tester);
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(find.text('Show speed'), findsOneWidget);
      expect(find.text('Game controller on this screen'), findsNothing);
      expect(find.text('Send every finger'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      await _real(tester, 'KEYCODE_BUTTON_A', 1);
      expect(rust.inputs.whereType<ViewInput_Pad>(), isEmpty);
      await leave(tester);
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final size in const [Size(360, 640), Size(640, 360)]) {
    testWidgets('it fits a small phone of $size in large Thai', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final state = await openScreen(tester, size: size);
      state.setLanguage('th');
      state.input.set(InputPref.controllerSize, 150);
      await settle(tester);
      await tester.ensureVisible(find.byTooltip('เพิ่มเติม'));
      await tester.tap(find.byTooltip('เพิ่มเติม'));
      await tester.pumpAndSettle();
      final item = find.widgetWithText(
        CheckedPopupMenuItem<VoidCallback>,
        'จอยเกมบนหน้าจอนี้',
      );
      await tester.ensureVisible(item);
      await tester.tap(item);
      await tester.pumpAndSettle();
      final room = tester.getRect(find.byType(OnScreenPad));
      final parts = [
        for (final label in [
          'LT',
          'LB',
          'RT',
          'RB',
          'A',
          'B',
          'X',
          'Y',
          'Start',
          'Back',
          'Guide',
          'ก้านจอยซ้าย',
          'ก้านจอยขวา',
          'ขึ้น',
          'ลง',
          'ซ้าย',
          'ขวา',
        ])
          tester.getRect(_part(label)),
      ];
      for (final (i, part) in parts.indexed) {
        expect(room.expandToInclude(part), room);
        for (final other in parts.skip(i + 1)) {
          // The round ones only meet at the corners of their squares.
          expect(part.deflate(8).overlaps(other.deflate(8)), isFalse);
        }
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('its options fit in large Thai, and stay', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final state = await openScreen(tester, size: const Size(360, 740));
    state.setLanguage('th');
    await settle(tester);
    await tester.ensureVisible(find.byTooltip('เพิ่มเติม'));
    await tester.tap(find.byTooltip('เพิ่มเติม'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ตัวชี้ ซูม และจอยเกม'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('เมาส์'));
    await tester.tap(find.text('เมาส์'));
    await tester.pumpAndSettle();
    expect(state.input.gyro, Gyro.mouse);
    await tester.pumpWidget(const SizedBox());
    rust.reset();
    final again = await pumpApp(tester, phone);
    expect(again.input.gyro, Gyro.mouse);
    await tester.pumpWidget(const SizedBox());
  });

  test('turning works however the phone is held', () {
    void turns(
      (double, double, double) spin,
      (double, double, double) up,
      Offset wanted,
    ) {
      expect((turning(spin, up) - wanted).distance, lessThan(1e-9));
    }

    const right = Offset(1, 0), down = Offset(0, 1);
    // Upright, seen from above it goes clockwise to look to the right.
    turns((0, -1, 0), (0, 9.8, 0), right);
    turns((-1, 0, 0), (0, 9.8, 0), down);
    // On either long edge.
    turns((-1, 0, 0), (9.8, 0, 0), right);
    turns((0, 1, 0), (9.8, 0, 0), down);
    turns((1, 0, 0), (-9.8, 0, 0), right);
    turns((0, -1, 0), (-9.8, 0, 0), down);
    // On the table, as on a map.
    turns((0, 0, -1), (0, 0, 9.8), right);
    expect(turning((1, 1, 1), (0, 0, 0)), Offset.zero);
  });

  test('a thumb between two buttons presses both', () {
    const all = [1, 2, 4, 8];
    expect(crossed(const Offset(0, -40), all), 1);
    expect(crossed(const Offset(30, -30), all), 1 | 2);
    expect(crossed(const Offset(40, 5), all), 2);
    expect(crossed(const Offset(-30, 30), all), 4 | 8);
    expect(crossed(const Offset(-30, -30), all), 8 | 1);
    expect(crossed(const Offset(3, 3), all), 0);
  });

  test('a fast hand goes further, a slow one as before', () {
    final saved = <String, String>{};
    final prefs = InputPrefs((key, value) => saved[key] = value);
    Offset pointer(double perMs) {
      final pace = PointerPace(prefs);
      var sum = Offset.zero;
      for (var ms = 1; ms <= 50; ms++) {
        sum += pace.move(Offset(perMs, 0), Duration(milliseconds: ms));
      }
      return sum / (50 * perMs);
    }

    expect(pointer(4).dx, closeTo(1, 1e-9), reason: 'nothing chosen');
    prefs.set(InputPref.acceleration, 200);
    expect(pointer(0.02).dx, closeTo(1, 0.05));
    expect(pointer(4).dx, greaterThan(2));
    expect(pointer(1000).dx, lessThan(3.001), reason: 'it has an end');
    prefs.set(InputPref.speed, 50);
    expect(pointer(4).dx, inExclusiveRange(1, 1.5));
    expect(saved, {'input-acceleration': '200', 'input-speed': '50'});
    final loaded = InputPrefs((_, _) {})
      ..load({'input-speed': '9999', 'input-gyro': 'x'});
    expect(loaded[InputPref.speed], InputPref.speed.max);
    expect(loaded.gyro, Gyro.off);
  });
}
