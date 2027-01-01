import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/screen/input_prefs.dart';
import 'package:zero_link/screen/touch_area.dart';
import 'package:zero_link/src/rust/api/hid.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/api/screen.dart';

import 'fakes.dart';

const mayView = Grants(
  view: true,
  control: false,
  terminal: false,
  files: false,
  forward: false,
  clipboard: false,
  media: false,
  system: false,
  notices: false,
  camera: false,
);
const mayBoth = Grants(
  view: true,
  control: true,
  terminal: false,
  files: false,
  forward: false,
  clipboard: false,
  media: false,
  system: false,
  notices: false,
  camera: false,
);

const one = ViewDisplay(
  id: 'one',
  name: 'DELL',
  width: 1920,
  height: 1080,
  primary: true,
);
const two = ViewDisplay(
  id: 'two',
  name: 'LG',
  width: 2560,
  height: 1440,
  primary: false,
);

ViewInput key(int usage, bool down) => ViewInput.key(usage: usage, down: down);
ViewInput left(bool down) =>
    ViewInput.button(button: MouseButton.left, down: down);

PeerInfo desk(
  Grants allowed, {
  bool connected = true,
  DeviceOs os = DeviceOs.windows,
}) => peer(fpA, 'desk', connected: connected, allowed: allowed, os: os);

/// The page with a picture on it.
Future<AppState> openScreen(
  WidgetTester tester, {
  Grants allowed = mayBoth,
  Size size = phone,
  List<ViewDisplay> displays = const [one],
  DeviceOs os = DeviceOs.windows,
}) async {
  rust.paired = [desk(allowed, os: os)];
  final state = await pumpApp(tester, size);
  await tester.ensureVisible(find.text('View screen'));
  await tester.tap(find.text('View screen'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await showPicture(tester, displays: displays);
  return state;
}

Future<void> showPicture(
  WidgetTester tester, {
  List<ViewDisplay> displays = const [one],
}) async {
  rust.view
    ..add(ViewEvent.displays(displays: displays))
    ..add(const ViewEvent.resized(width: 1920, height: 1080));
  await settle(tester);
}

Future<void> end(WidgetTester tester, ViewEnd reason) async {
  rust.view.add(ViewEvent.ended(reason: reason, detail: ''));
  await settle(tester);
}

/// Decoding an image takes several turns of the real clock.
Future<void> decoded(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

/// Leaves the page, so that no timer outlives the test.
Future<void> leave(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Back'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Turns something on or off that is behind the last button.
Future<void> choose(WidgetTester tester, String item) async {
  await tester.ensureVisible(find.byTooltip('More'));
  await tester.tap(find.byTooltip('More'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.widgetWithText(CheckedPopupMenuItem<VoidCallback>, item),
  );
  await tester.pumpAndSettle();
}

Finder modeItem(String mode) => find.ancestor(
  of: find.text(mode),
  matching: find.byWidgetPredicate((item) => item is CheckedPopupMenuItem),
);

/// What fingers do on the picture, from the toolbar.
Future<void> setMode(WidgetTester tester, String mode) async {
  final button = find.byTooltip(
    RegExp(r'^(Mouse|Touch|Controller|View only) mode$'),
  );
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
  await tester.tap(modeItem(mode));
  await tester.pumpAndSettle();
}

void main() {
  useFakes();

  testWidgets('who only looks touches nothing there, but still types', (
    tester,
  ) async {
    final said = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('zero_link/screen'),
      (call) async {
        if (call.method == 'say') said.add(call.arguments);
        return null;
      },
    );
    await openScreen(tester);
    await setMode(tester, 'View only');
    expect(said, ['View only mode']);
    rust.inputs.clear();
    final area = tester.getCenter(find.byType(TouchArea));
    await tester.tapAt(area);
    await tester.dragFrom(area, const Offset(40, 40));
    final a = await tester.startGesture(area);
    final b = await tester.startGesture(area + const Offset(30, 0));
    await b.moveBy(const Offset(60, 0));
    await b.up();
    await a.up();
    final pen = await tester.startGesture(area, kind: PointerDeviceKind.stylus);
    await pen.moveBy(const Offset(20, 0));
    await pen.up();
    final mouse = await tester.startGesture(
      area,
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(const Offset(20, 0));
    await mouse.up();
    await tester.pump(const Duration(seconds: 1));
    expect(rust.inputs, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(rust.inputs, [key(0x28, true), key(0x28, false)]);
    await leave(tester);
  });

  testWidgets('iOS has no toasts, so the picture says the mode', (
    tester,
  ) async {
    await openScreen(tester);
    await setMode(tester, 'Touch');
    expect(find.text('Touch mode'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Touch mode'), findsNothing);
    await leave(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('an Android phone is touched, and has its own buttons', (
    tester,
  ) async {
    await openScreen(tester, os: DeviceOs.android);
    await tester.tap(find.byTooltip('Touch mode'));
    await tester.pumpAndSettle();
    expect(find.text('View only'), findsOneWidget);
    expect(find.text('Mouse'), findsOneWidget);
    expect(find.text('Controller'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back on desk'));
    await tester.tap(find.byTooltip('Home on desk'));
    await tester.tap(find.byTooltip('Recent apps on desk'));
    expect(rust.inputs, [
      key(0x29, true),
      key(0x29, false),
      key(0xe3, true),
      key(0xe3, false),
      key(0xe2, true),
      key(0x2b, true),
      key(0x2b, false),
      key(0xe2, false),
    ]);
    rust.view.add(const ViewEvent.inputBlocked());
    await settle(tester);
    expect(find.textContaining('desk only shows its screen'), findsOneWidget);
    await end(tester, ViewEnd.notInFront);
    expect(find.text('desk has to ask its owner first'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await leave(tester);
  });

  testWidgets('an iPhone is controlled over Bluetooth only', (tester) async {
    ViewDisplay turned(int by) => ViewDisplay(
      id: 'screen',
      name: 'Screen $by',
      width: 1200,
      height: 2400,
      primary: true,
    );
    await openScreen(tester, os: DeviceOs.ios, displays: [turned(0)]);
    // The first size may be only a guess.
    expect(rust.calls, contains('listDisplays'));
    await tester.tapAt(tester.getCenter(find.byType(TouchArea)));
    expect(find.byTooltip('Keyboard'), findsNothing);

    await tester.tap(find.byTooltip('Control desk over Bluetooth'));
    await tester.pumpAndSettle();
    expect(rust.calls.last, 'startHid');
    rust.hid.add(const HidEvent.waiting(name: 'my pc'));
    await settle(tester);
    expect(find.textContaining('tap “my pc”'), findsOneWidget);
    rust.hid.add(const HidEvent.asks(code: '012345'));
    await settle(tester);
    expect(find.text('012345'), findsOneWidget);
    // Not by Enter, which may be meant for something else.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(rust.calls.last, 'startHid');
    await tester.tap(find.text('Pair'));
    expect(rust.calls.last, 'answerHid true');
    rust.hid.add(const HidEvent.connected(name: 'iPhone'));
    await settle(tester);
    expect(find.textContaining('Connected to “iPhone”'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    rust.view.add(ViewEvent.displays(displays: [turned(90)]));
    await settle(tester);
    await tester.tapAt(tester.getCenter(find.byType(TouchArea)));
    final (tap, place) = rust.taps.last;
    expect(tap, left(false));
    const there = HidPlace(turns: 1, width: 1200, height: 2400, touch: true);
    expect(place, there);
    rust.taps.clear();
    await tester.tap(find.byTooltip('Home on desk'));
    expect(rust.taps.map((t) => t.$1), [key(0xe3, true), key(0xe3, false)]);
    await tester.tap(find.byTooltip('Use as a mouse'));
    await tester.pump();
    rust.taps.clear();
    await tester.tapAt(tester.getCenter(find.byType(TouchArea)));
    expect(rust.taps.every((t) => !t.$2.touch), isTrue);
    expect(rust.inputs, isEmpty);

    // Without it nothing goes there.
    rust.hid.add(
      const HidEvent.failed(why: HidTrouble.off, detail: 'org.bluez'),
    );
    rust.taps.clear();
    await settle(tester);
    await tester.tapAt(tester.getCenter(find.byType(TouchArea)));
    expect(rust.taps, isEmpty);
    await leave(tester);
    expect(rust.calls, contains('stopHid'));
  });

  testWidgets('a card offers the screen only when it is allowed', (
    tester,
  ) async {
    rust.paired = [
      desk(noGrants),
      // Of 0.2, which showed no screen.
      peer(fpB, 'tab', connected: true, os: DeviceOs.ios, minor: 2),
    ];
    await pumpApp(tester, phone);
    expect(find.text('View screen'), findsNothing);
    await tester.ensureVisible(find.text('desk'));
    await tester.tap(find.text('desk'));
    await tester.pumpAndSettle();
    expect(find.textContaining('turn on “See this screen”'), findsOneWidget);
    expect(find.text('View screen'), findsNothing);
    rust.events.add(LinkEvent.changed(peer: desk(mayView)));
    await settle(tester);
    expect(find.text('View screen'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('View screen'), findsOneWidget);

    await tester.tap(find.text('tab'));
    await tester.pumpAndSettle();
    expect(find.textContaining('cannot show its screen'), findsOneWidget);
  });

  testWidgets('a refused view opens once it is allowed', (tester) async {
    await openScreen(tester);
    await end(tester, ViewEnd.notAllowed);
    // The other device told this first, as it does.
    rust.events.add(LinkEvent.changed(peer: desk(noGrants)));
    await settle(tester);
    rust.calls.clear();
    expect(rust.calls, isEmpty);
    expect(find.textContaining('does not let this device'), findsOneWidget);
    rust.events.add(LinkEvent.changed(peer: desk(mayView)));
    await settle(tester);
    expect(rust.calls, ['openView a']);
    await showPicture(tester);
    expect(find.textContaining('does not let this device'), findsNothing);
    expect(find.byTooltip('Keyboard'), findsNothing);
    expect(find.byTooltip('View only'), findsOneWidget);
    await tester.tap(find.byType(TouchArea));
    expect(rust.inputs, isEmpty);
    await leave(tester);
  });

  for (final language in ['en', 'th']) {
    testWidgets('every end is explained in $language', (tester) async {
      final state = await openScreen(tester);
      state.setLanguage(language);
      await tester.pumpAndSettle();
      final titles = <String>{};
      final reasons = [...ViewEnd.values]..remove(ViewEnd.unsupported);
      for (final reason in [...reasons, ViewEnd.unsupported]) {
        await end(tester, reason);
        final page = find.descendant(
          of: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true,
          ),
          matching: find.byType(Text),
        );
        titles.add(tester.widget<Text>(page.first).data!);
        if (reason == ViewEnd.linkLost) {
          await tester.pump(const Duration(seconds: 1));
        } else if (reason == ViewEnd.unsupported) {
          expect(find.byType(FilledButton), findsNothing);
          break;
        } else {
          await tester.tap(find.byType(FilledButton));
        }
        await settle(tester);
        await showPicture(tester);
      }
      expect(titles, hasLength(ViewEnd.values.length));
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a mouse on an Android phone is kept and drawn here', (
    tester,
  ) async {
    await openScreen(tester, os: DeviceOs.android);
    await setMode(tester, 'Mouse');
    rust.inputs.clear();
    final pad = tester.getCenter(find.byType(TouchArea));
    await tester.tapAt(pad);
    expect(rust.inputs, [isA<ViewInput_MoveTo>(), left(true), left(false)]);
    final middle = rust.inputs.first as ViewInput_MoveTo;
    rust.inputs.clear();
    final finger = await tester.startGesture(pad);
    await finger.moveBy(const Offset(11, 0));
    await finger.moveBy(const Offset(39, 0));
    await finger.up();
    final moved = rust.inputs.single as ViewInput_MoveTo;
    expect(moved.x, greaterThan(middle.x));
    expect(moved.y, middle.y);
    await leave(tester);
  });

  testWidgets('fingers on a touchpad', (tester) async {
    await openScreen(tester);
    final pad = tester.getCenter(find.byType(TouchArea));
    await tester.tapAt(pad);
    expect(rust.inputs, [left(true), left(false)]);
    rust.inputs.clear();

    // 390 px show 1920, so the pointer goes as far as the finger does.
    final finger = await tester.startGesture(pad);
    await finger.moveBy(const Offset(11, 0));
    await finger.moveBy(const Offset(39, 0));
    await finger.up();
    final moved = rust.inputs.single as ViewInput_Move;
    expect(moved.dx, closeTo(192, 0.01));
    expect(moved.dy, 0);
    rust.inputs.clear();

    final a = await tester.startGesture(pad);
    final b = await tester.startGesture(pad + const Offset(60, 0));
    await a.up();
    await b.up();
    expect(rust.inputs, const [
      ViewInput.button(button: MouseButton.right, down: true),
      ViewInput.button(button: MouseButton.right, down: false),
    ]);
    rust.inputs.clear();

    final drag = await tester.startGesture(pad);
    await tester.pump(const Duration(milliseconds: 450));
    await drag.moveBy(const Offset(39, 0));
    await drag.cancel();
    expect(rust.inputs, [left(true), isA<ViewInput_Move>(), left(false)]);
    rust.inputs.clear();

    final c = await tester.startGesture(pad);
    final d = await tester.startGesture(pad + const Offset(60, 0));
    for (var i = 0; i < 2; i++) {
      await c.moveBy(const Offset(0, -40));
      await d.moveBy(const Offset(0, -40));
    }
    await c.up();
    await d.up();
    expect(rust.inputs, everyElement(isA<ViewInput_Scroll>()));
    final down = rust.inputs.cast<ViewInput_Scroll>().map((s) => s.dy);
    expect(down.reduce((a, b) => a + b), closeTo(1.5, 0.01));
    await leave(tester);
  });

  test('the place under the fingers stays there while zooming', () {
    final view = Framing()
      ..area = const Size(390, 700)
      ..display = const Size(1920, 1080);
    expect(view.rect.center, const Offset(195, 350));
    const focal = Offset(100, 330);
    final under = view.toDisplay(focal);
    view.zoomTo(4, focal);
    expect((view.toDisplay(focal) - under).distance, lessThan(0.001));
    expect((view.toArea(under) - focal).distance, lessThan(0.001));
    view.move(const Offset(5000, 0));
    expect(view.rect.left, 0);
    view.zoomTo(0.1, focal);
    expect(view.zoom, 1);
    expect(view.rect.center, const Offset(195, 350));
    view.zoomTo(8, focal);
    view.reveal(const Offset(1919, 1079));
    final corner = view.toArea(const Offset(1919, 1079));
    expect((Offset.zero & view.area).contains(corner), isTrue);
  });

  testWidgets('direct touch hits what is under it, also zoomed in', (
    tester,
  ) async {
    // An older device, which cannot have every finger as it is.
    (await openScreen(tester)).peers.single.minor = 2;
    await setMode(tester, 'Touch');
    final area = tester.getRect(find.byType(TouchArea));
    ViewInput_MoveTo tapped() {
      expect(rust.inputs, [isA<ViewInput_MoveTo>(), left(true), left(false)]);
      final at = rust.inputs.first as ViewInput_MoveTo;
      rust.inputs.clear();
      return at;
    }

    await tester.tapAt(area.center);
    final middle = tapped();
    expect(middle.display, 'one');
    expect(middle.x, closeTo(32768, 2));
    expect(middle.y, closeTo(32768, 2));
    // Outside the picture there is nothing to click.
    await tester.tapAt(area.topCenter + const Offset(0, 5));
    expect(rust.inputs, isEmpty);

    final a = await tester.startGesture(area.center - const Offset(30, 0));
    final b = await tester.startGesture(area.center + const Offset(30, 0));
    for (var i = 0; i < 3; i++) {
      await a.moveBy(const Offset(-15, 0));
      await b.moveBy(const Offset(15, 0));
    }
    await a.up();
    await b.up();
    await tester.pump();
    expect(rust.inputs, isEmpty);
    final picture = tester.getRect(find.byType(Texture));
    expect(picture.width, greaterThan(500));
    await tester.tapAt(area.center + const Offset(100, 0));
    final right = tapped();
    final from = area.center.dx + 100 - picture.left;
    expect(right.x, closeTo(from / picture.width * 65535, 2));
    await leave(tester);
  });

  testWidgets('modifiers hold for one key, or until let go', (tester) async {
    await openScreen(tester, size: const Size(834, 1112));
    await tester.tap(find.byTooltip('Keyboard'));
    await tester.pump();
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pump(const Duration(milliseconds: 50));
    }

    await tap('Ctrl');
    expect(rust.inputs, isEmpty);
    tester.testTextInput.enterText('\u200b\u200bc');
    await tester.pump();
    final copy = [key(0xe0, true), key(6, true), key(6, false)];
    expect(rust.inputs, [...copy, key(0xe0, false)]);
    rust.inputs.clear();

    await tap('Ctrl');
    tester.testTextInput.enterText('\u200b\u200bแ');
    await tester.pump();
    expect(rust.inputs, [...copy, key(0xe0, false)], reason: 'a Thai C');
    rust.inputs.clear();

    await tap('Alt');
    await tap('Alt');
    await tap('Tab');
    await tap('Tab');
    final tab = [key(0x2b, true), key(0x2b, false)];
    expect(rust.inputs, [key(0xe2, true), ...tab, ...tab]);
    rust.inputs.clear();
    await tap('Alt');
    expect(rust.inputs, [key(0xe2, false)]);
    rust.inputs.clear();

    await tap('Win');
    await tap('Win');
    await tap('Esc');
    final esc = [key(0x29, true), key(0x29, false)];
    expect(rust.inputs, [
      key(0xe3, true),
      key(0xe3, false),
      ...esc,
    ], reason: 'Win alone, and nothing held for Esc');
    rust.inputs.clear();

    await tap('Shift');
    await tap('Shift');
    await leave(tester);
    expect(rust.inputs, [key(0xe1, true), const ViewInput.releaseAll()]);
    expect(rust.calls.last, 'closeView');
  });

  testWidgets('the sound can be turned off, and stays off', (tester) async {
    await openScreen(tester, allowed: mayView);
    expect(rust.calls.last, 'setSound 128000');
    await tester.tap(find.byTooltip('Turn sound off'));
    await tester.pump();
    expect(rust.calls.last, 'setSound null');
    await leave(tester);
    await tester.pumpWidget(const SizedBox());

    rust.reset();
    await openScreen(tester, allowed: mayView);
    expect(rust.calls, contains('setSound null'));
    expect(rust.calls, isNot(contains('setSound 128000')));
    await tester.tap(find.byTooltip('Turn sound on'));
    await tester.pump();
    expect(rust.calls.last, 'setSound 128000');
    expect(find.byTooltip('Turn sound off'), findsOneWidget);
    await end(tester, ViewEnd.stopped);
    expect(find.byTooltip('Turn sound off'), findsNothing);
    await leave(tester);
  });

  testWidgets('only finished text is typed', (tester) async {
    await openScreen(tester);
    await tester.tap(find.byTooltip('Keyboard'));
    await tester.pump();
    void ime(String text, {TextRange composing = TextRange.empty}) =>
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
            composing: composing,
          ),
        );
    ime('\u200b\u200bสวัส', composing: const TextRange(start: 2, end: 6));
    await tester.pump();
    expect(rust.inputs, isEmpty);
    ime('\u200b\u200bสวัสดี');
    await tester.pump();
    ime('\u200b\u200b👍🏽');
    await tester.pump();
    // iOS tells of Enter this way too, and it still counts once.
    await tester.testTextInput.receiveAction(TextInputAction.newline);
    ime('\u200b\u200bok\n');
    await tester.pump();
    ime('\u200b');
    await tester.pump();
    ime('\u200b');
    await tester.pump();
    final back = [key(0x2a, true), key(0x2a, false)];
    expect(rust.inputs, [
      const ViewInput.text(text: 'สวัสดี'),
      const ViewInput.text(text: '👍🏽'),
      const ViewInput.text(text: 'ok'),
      key(0x28, true),
      key(0x28, false),
      ...back,
      ...back,
    ]);
    rust.inputs.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    expect(rust.inputs, [key(0x14, true), key(0x14, false)]);
    await leave(tester);
  });

  testWidgets('a lost link comes back by itself', (tester) async {
    await openScreen(tester);
    await tester.tap(find.byTooltip('Keyboard'));
    await tester.pump();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Ctrl'));
      await tester.pump(const Duration(milliseconds: 50));
    }
    rust.calls.clear();
    rust.failConnect = true;
    rust.events.add(LinkEvent.disconnected(fingerprint: fpA, lost: true));
    await end(tester, ViewEnd.linkLost);
    expect(find.text('The link to desk is gone'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
    expect(rust.calls, ['connect a ']);
    expect(find.textContaining('reconnects by itself'), findsOneWidget);
    rust.failConnect = false;
    rust.paired = [desk(mayBoth)];
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(rust.calls, ['connect a ', 'connect a ', 'openView a']);
    await showPicture(tester);
    expect(find.text('The link to desk is gone'), findsNothing);
    rust.inputs.clear();
    await tester.tap(find.text('Esc'));
    expect(rust.inputs, [
      key(0x29, true),
      key(0x29, false),
    ], reason: 'the lock on Ctrl went with the link');
    await leave(tester);
  });

  testWidgets('nothing runs in the background', (tester) async {
    await openScreen(tester);
    rust.calls.clear();
    hideAndShow(
      tester,
      whileHidden: () {
        expect(rust.inputs, [const ViewInput.releaseAll()]);
        expect(rust.calls, contains('closeView'));
        expect(rust.calls, isNot(contains('openView a')));
      },
    );
    await settle(tester);
    expect(rust.calls, contains('openView a'));
    await leave(tester);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('displays, speed and blocked input', (tester) async {
    await openScreen(tester, displays: [one, two]);
    expect(rust.calls, contains('showDisplay one 1920 60 15'));
    await tester.tap(find.byTooltip('Choose a display'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('LG'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(rust.calls.last, 'showDisplay two 1920 60 15');

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show speed'), warnIfMissed: false);
    await tester.pumpAndSettle();
    rust.events.add(LinkEvent.rtt(fingerprint: fpA, micros: 4000));
    rust.view.add(
      const ViewEvent.stats(
        fps: 59.7,
        bitsPerSecond: 12400000,
        transferMicros: 3000,
        decodeMicros: 6000,
        hevc: true,
        worstRoundTripMicros: 85000,
        soundLost: 0.05,
      ),
    );
    await settle(tester);
    expect(
      find.textContaining('up to 85.0 ms · sound lost 5%'),
      findsOneWidget,
    );
    expect(
      find.textContaining('HEVC · 60 pictures/s · 12.4 Mbit/s'),
      findsOneWidget,
    );

    rust.view.add(const ViewEvent.inputBlocked());
    await settle(tester);
    expect(find.textContaining('run as administrator'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(find.textContaining('run as administrator'), findsNothing);
    rust.view.add(
      ViewEvent.cursor(
        x: 5,
        y: 5,
        visible: true,
        image: CursorImage(
          width: 1,
          height: 1,
          hotspotX: 0,
          hotspotY: 0,
          rgba: Uint8List(4),
        ),
      ),
    );
    await decoded(tester);
    final cursor = find.descendant(
      of: find.byType(TouchArea),
      matching: find.byType(CustomPaint),
    );
    expect(cursor.last, paints..something((method, _) => method == #drawImage));
    await leave(tester);
  });

  for (final size in const [Size(360, 740), Size(740, 360), Size(834, 1112)]) {
    testWidgets('fits $size in Thai with doubled text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final state = await openScreen(tester, size: size, displays: [one, two]);
      state.setLanguage('th');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('คีย์บอร์ด'));
      await tester.pump();
      rust.view.add(const ViewEvent.inputBlocked());
      await settle(tester);
      rust.view.add(const ViewEvent.protected(number: 1));
      await settle(tester);
      expect(find.textContaining('ป้องกัน'), findsOneWidget);
      for (final button in tester.widgetList(find.byType(IconButton))) {
        expect(
          tester.getSize(find.byWidget(button)).shortestSide,
          greaterThanOrEqualTo(48),
        );
      }
      await end(tester, ViewEnd.notAllowed);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final size in const [Size(360, 740), Size(740, 360)]) {
    testWidgets('pairing with an iPhone fits $size in Thai with doubled text', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final state = await openScreen(tester, size: size, os: DeviceOs.ios);
      state.setLanguage('th');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byIcon(Icons.bluetooth));
      await tester.tap(find.byIcon(Icons.bluetooth));
      await tester.pumpAndSettle();
      for (final now in [
        const HidEvent.waiting(name: 'คอมพิวเตอร์ในห้องทำงานของฉัน'),
        const HidEvent.asks(code: '012345'),
        for (final why in HidTrouble.values)
          HidEvent.failed(why: why, detail: 'org.bluez.Error.Failed'),
        const HidEvent.connected(name: 'iPhone'),
      ]) {
        rust.hid.add(now);
        await settle(tester);
      }
      await tester.tap(find.text('ปิด'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('an iPhone says when it cannot show its screen', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('zero_link/screen'),
      (call) async => call.method == 'shares' ? false : null,
    );
    rust.paired = [
      peer(fpA, 'desk', connected: true, granted: mayView),
      peer(fpB, 'tab', connected: true),
    ];
    await pumpApp(tester, phone);
    await tester.tap(find.text('tab'));
    await tester.pumpAndSettle();
    expect(find.textContaining('iOS asks you'), findsOneWidget);
    expect(find.textContaining('Keep App Extensions'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('desk'));
    await tester.tap(find.text('desk'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Keep App Extensions'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('quality is chosen here, and kept', (tester) async {
    await openScreen(tester, allowed: mayView);
    Future<void> choose(String label, String value) async {
      await tester.tap(find.widgetWithText(InputDecorator, label));
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(value).last);
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
    }

    await tester.tap(find.byTooltip('Picture, sound and display'));
    await settle(tester);
    expect(find.text('Display size'), findsNothing, reason: 'an older device');
    await choose('Picture size', 'Up to 2560 pixels');
    await choose('Pictures per second', '120 Hz');
    await choose('Picture quality', 'High · 40 Mbps');
    expect(rust.calls.last, 'showDisplay one 2560 120 40');
    await choose('Video format', 'H.264');
    expect(rust.calls.last, 'showDisplay one 2560 120 40 h264');
    await choose('Sound quality', 'High · 256 kbps');
    expect(rust.calls.last, 'setSound 256000');
    await tester.tap(find.text('Close'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    await leave(tester);
    await tester.pumpWidget(const SizedBox());

    rust.reset();
    await openScreen(tester, allowed: mayView);
    expect(rust.calls, contains('showDisplay one 2560 120 40 h264'));
    expect(rust.calls, contains('setSound 256000'));
    await leave(tester);
  });

  testWidgets('an extra display stays as it is on the other device', (
    tester,
  ) async {
    const extra = ViewDisplay(
      id: 'extra',
      name: 'VDD',
      width: 2048,
      height: 1536,
      primary: false,
    );
    rust.arrange = (display, size) => DisplayState(
      display: display,
      extras: const ['extra'],
      sizes: const [
        DisplaySize(width: 2360, height: 1640, hz: 60),
        DisplaySize(width: 2048, height: 1536, hz: 60),
      ],
      current: size ?? const DisplaySize(width: 2048, height: 1536, hz: 60),
      error: '',
    );
    Iterable<String> asked() =>
        rust.calls.where((c) => c.startsWith('arrange'));
    Future<void> tap(Finder what) async {
      await tester.ensureVisible(what);
      await tester.tap(what);
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
    }

    await openScreen(tester, displays: const [one, extra]);
    await tap(find.byTooltip('Choose a display'));
    expect(find.byType(CheckedPopupMenuItem<VoidCallback>), findsNWidgets(2));
    await tap(find.text('VDD\n2048 × 1536'));
    await tap(find.byTooltip('Picture, sound and display'));
    expect(find.textContaining('It keeps this size'), findsOneWidget);
    await tap(find.text('2048 × 1536').last);
    await tap(find.text('2360 × 1640').last);
    await tap(find.text('Close'));
    expect(asked(), ['arrange extra 2360x1640@60']);

    // The other device has kept it, or its owner has chosen another one since.
    rust.calls.clear();
    await end(tester, ViewEnd.linkLost);
    await tester.pump(const Duration(seconds: 1));
    await showPicture(tester, displays: const [one, extra]);
    await tester.pump(const Duration(seconds: 1));
    expect(asked(), isEmpty);
    await leave(tester);
  });

  testWidgets('the toolbar goes to any side, hides and comes back', (
    tester,
  ) async {
    const tablet = Size(1180, 820);
    var state = await openScreen(tester, size: tablet);
    Offset bar() => tester.getCenter(find.byTooltip('More'));
    expect(bar().dx, greaterThan(1100), reason: 'where there is room');
    final area = tester.state(find.byType(TouchArea));
    for (final (side, there) in [
      ('on the left', (Offset at) => at.dx < 80),
      ('at the top', (Offset at) => at.dy < 80),
      ('at the bottom', (Offset at) => at.dy > 740),
      ('on the right', (Offset at) => at.dx > 1100),
    ]) {
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Toolbar $side'));
      await tester.tapAt(const Offset(590, 5));
      await tester.pumpAndSettle();
      expect(there(bar()), isTrue, reason: side);

      final before = tester.getSize(find.byType(TouchArea));
      await tester.tap(find.byTooltip('Hide the toolbar'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('More'), findsNothing);
      final after = tester.getSize(find.byType(TouchArea));
      expect(
        after.width * after.height,
        greaterThan(before.width * before.height),
      );
      final handle = find.byTooltip('Show the toolbar');
      expect(there(tester.getCenter(handle)), isTrue, reason: side);
      rust.inputs.clear();
      await tester.tap(handle);
      await tester.pumpAndSettle();
      expect(rust.inputs, isEmpty, reason: 'it is not a tap over there');
      expect(there(bar()), isTrue, reason: side);
    }
    expect(tester.state(find.byType(TouchArea)), same(area));

    // It has the only way out once there is no picture.
    await tester.tap(find.byTooltip('Hide the toolbar'));
    await tester.pumpAndSettle();
    await end(tester, ViewEnd.notInFront);
    expect(find.byTooltip('More'), findsNothing);
    await leave(tester);
    await tester.pumpWidget(const SizedBox());

    // The next time it is as it was left.
    rust.reset();
    state = await openScreen(tester, size: tablet);
    expect(state.input.bar, BarSide.right);
    expect(find.byTooltip('Show the toolbar'), findsOneWidget);
    await tester.tap(find.byTooltip('Show the toolbar'));
    await tester.pumpAndSettle();
    await leave(tester);
  });

  testWidgets('a display gets another size and rate', (tester) async {
    rust.arrange = (display, size) => DisplayState(
      display: display,
      sizes: const [
        DisplaySize(width: 1920, height: 1080, hz: 144),
        DisplaySize(width: 1920, height: 1080, hz: 60),
        DisplaySize(width: 1280, height: 720, hz: 60),
      ],
      current: size ?? const DisplaySize(width: 1920, height: 1080, hz: 60),
      extras: const [],
      error: size?.width == 1280 ? 'Windows said no' : '',
    );
    await openScreen(tester);
    await tester.tap(find.byTooltip('Picture, sound and display'));
    await settle(tester);
    Future<void> choose(String now, String value) async {
      await tester.ensureVisible(find.text(now).last);
      await tester.tap(find.text(now).last);
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(value).last);
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
    }

    await choose('60 Hz', '144 Hz');
    expect(rust.calls, contains('arrange one 1920x1080@144'));
    await choose('1920 × 1080', '1280 × 720');
    expect(rust.calls, contains('arrange one 1280x720@144'));
    expect(find.textContaining('Windows said no'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    await leave(tester);
  });
}
