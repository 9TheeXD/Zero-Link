import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/screen/controllers.dart';
import 'package:zero_link/screen/input_prefs.dart';
import 'package:zero_link/screen/on_screen_pad.dart';
import 'package:zero_link/screen/pad_editor.dart';
import 'package:zero_link/screen/pad_layout.dart';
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
    await setMode(tester, 'Controller');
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

    // Between the halves a thumb moves and clicks nothing.
    rust.inputs.clear();
    final between = tester.getCenter(find.byType(OnScreenPad));
    await tester.tapAt(between);
    await tester.dragFrom(between, const Offset(0, 40));
    await tester.pump(const Duration(seconds: 1));
    expect(rust.inputs, isEmpty);

    await setMode(tester, 'Mouse');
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
    await setMode(tester, 'Controller');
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
    await setMode(tester, 'Controller');
    await settle(tester);
    rust.view.add(const ViewEvent.noController());
    await settle(tester);
    expect(find.text('desk needs a driver for controllers'), findsOneWidget);
    expect(find.textContaining('$controllerDriverPage'), findsOneWidget);
    // It would open here, but belongs on the PC.
    expect(find.text('Open official page'), findsNothing);
    expect(_last.pad, isNull);
    expect(find.byTooltip('Mouse mode'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await settle(tester);
    // Asked again, it may have it.
    await setMode(tester, 'Controller');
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
      final modes = find.byTooltip('Mouse mode');
      expect(modes, minor == 2 ? findsOneWidget : findsNothing);
      if (minor == 2) {
        await tester.tap(modes);
        await tester.pumpAndSettle();
        expect(find.text('View only'), findsOneWidget);
        expect(find.text('Controller'), findsNothing);
        await tester.tapAt(Offset.zero);
        await tester.pumpAndSettle();
      }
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
      final modes = find.byTooltip('โหมดเมาส์');
      await tester.ensureVisible(modes);
      await tester.tap(modes);
      await tester.pumpAndSettle();
      await tester.ensureVisible(modeItem('จอย'));
      await tester.tap(modeItem('จอย'));
      await tester.pumpAndSettle();
      final room = tester.getRect(find.byType(OnScreenPad)).inflate(0.01);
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

  testWidgets('its owner arranges it, and it stays so', (tester) async {
    final state = await openScreen(tester);
    await setMode(tester, 'Controller');
    await settle(tester);
    final before = tester.getCenter(_part('LB'));
    // What is held as the arranging starts is let go over there.
    final held = await tester.startGesture(before);
    expect(_last.pad!.buttons, PadButton.leftBumper);
    Future<void> arrange() async {
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Arrange the controller'));
      await tester.pumpAndSettle();
    }

    await arrange();
    await held.up();
    expect(_last.pad!.buttons, 0);
    rust.inputs.clear();

    Future<void> pick(String now, String wanted) async {
      await tester.tap(find.text(now));
      await tester.pumpAndSettle();
      await tester.tap(find.text(wanted).last);
      await tester.pumpAndSettle();
    }

    await pick('Xbox', 'PlayStation');
    expect(_part('Triangle'), findsNothing, reason: 'it is one part here');
    await tester.dragFrom(
      tester.getCenter(_part('L1')),
      const Offset(20, -160),
    );
    await tester.pumpAndSettle();
    final moved = tester.getCenter(_part('L1').first);
    expect(moved.dy, lessThan(before.dy - 100));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(tester.getCenter(_part('L1').first).dx, closeTo(moved.dx + 8, 0.1));
    await tester.tapAt(tester.getCenter(_part('Right stick')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide this one'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add a button'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Triangle'));
    await tester.pumpAndSettle();
    expect(rust.inputs, isEmpty, reason: 'nothing of it goes there');
    // Esc ends it, and what was done stays.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(PadEditor), findsNothing);
    expect(_part('Right stick'), findsNothing);
    final triangles = [
      for (final e in _part('Triangle').evaluate())
        tester.getCenter(find.byElementPredicate((other) => other == e)),
    ];
    expect(triangles, hasLength(2));
    final pressed = await tester.startGesture(triangles.last);
    expect(_last.pad!.buttons, PadButton.y);
    await pressed.up();

    // Cancel brings back what was there.
    final kept = state.input.pads.save();
    await arrange();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    await pick('PlayStation', 'Retro');
    expect(state.input.pads.save(), isNot(kept));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(state.input.pads.save(), kept);

    // A copy has a name of its own.
    await arrange();
    Future<void> more(String item) async {
      await tester.tap(
        find.descendant(
          of: find.byType(PadEditor),
          matching: find.byTooltip('More'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    await more('Copy as a new layout');
    expect(find.text('PlayStation (copy)'), findsOneWidget);
    await more('Rename');
    await tester.enterText(find.byType(TextField), 'Racing');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await leave(tester);
    await tester.pumpWidget(const SizedBox());
    rust.reset();
    final again = await pumpApp(tester, phone);
    expect(again.input.pads.chosen.name, 'Racing');
    expect(again.input.pads.chosen.tall, contains(PadPart.rightStick));
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in const [Size(360, 640), Size(640, 360)]) {
    testWidgets('it can be arranged on a small phone of $size in large Thai', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final state = await openScreen(tester, size: size);
      state.setLanguage('th');
      await settle(tester);
      Future<void> press(Finder what) async {
        await tester.ensureVisible(what);
        await tester.pumpAndSettle();
        await tester.tap(what);
        await tester.pumpAndSettle();
      }

      await press(find.byTooltip('เพิ่มเติม'));
      await press(find.text('ตัวชี้ ซูม และจอยเกม'));
      await press(find.text('จัดปุ่มจอย'));
      expect(find.byType(PadEditor), findsOneWidget);
      // Folded, it leaves room for what is behind it.
      await press(find.byTooltip('ย่อแผงนี้'));
      await tester.tapAt(tester.getCenter(_part('Start')));
      await tester.pumpAndSettle();
      await press(find.byTooltip('ขยายแผงนี้'));
      await press(find.text('ซ่อนปุ่มนี้'));
      expect(state.input.pads.chosen.spots(size.width > size.height), {
        PadPart.start: null,
      });
      await press(find.text('เสร็จ'));
      expect(find.byType(PadEditor), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('every layout fits, and nothing is under something else', () {
    for (final style in PadStyle.values) {
      for (final room in const [
        Size(348, 580),
        Size(580, 348),
        Size(1200, 800),
      ]) {
        for (final size in [0.6, 1.0, 1.5]) {
          final places = PadLayout(style).arrange(room, size, isWide: true);
          for (final MapEntry(:key, :value) in places.entries) {
            final all = (Offset.zero & room).inflate(0.01);
            expect(all.expandToInclude(value), all, reason: '$style $key');
            for (final other in places.entries) {
              expect(
                other.key != key && other.value.deflate(1).overlaps(value),
                isFalse,
                reason: '$style $room $size: $key and ${other.key}',
              );
            }
          }
        }
      }
    }
  });

  test(
    'a moved part stays on every screen, and a broken file does no harm',
    () {
      final pads = PadLayouts()
        ..read(
          '[{"style":"nintendo","chosen":true,"wide":{"a":[1,1,2.5],"b":[9,-9,99],'
          '"x":"?","rightStick":null,"none":[0,0,1]}},{"style":"?"},7]',
        );
      final layout = pads.chosen;
      expect((layout.style, pads.all.length), (PadStyle.nintendo, 4));
      for (final room in const [Size(100, 60), Size(3000, 2000)]) {
        final places = layout.arrange(room, 1, isWide: true);
        expect(places, isNot(contains(PadPart.rightStick)));
        expect(places, isNot(contains(PadPart.x)));
        for (final part in [PadPart.a, PadPart.b]) {
          final all = (Offset.zero & room).inflate(0.01);
          expect(all.expandToInclude(places[part]!), all);
        }
      }
      expect((PadLayouts()..read(pads.save())).save(), pads.save());
      for (final broken in ['', '{', '{}', 'null', '[[]]']) {
        expect((PadLayouts()..read(broken)).chosen.style, PadStyle.xbox);
      }
    },
  );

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
