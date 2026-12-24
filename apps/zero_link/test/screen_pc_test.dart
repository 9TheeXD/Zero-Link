import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/screen/input_prefs.dart';
import 'package:zero_link/screen/touch_area.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/api/screen.dart';
import 'package:zl_video/zl_video.dart';

import 'fakes.dart';
import 'screen_test.dart' hide main;

const _channel = MethodChannel('zl_video');

/// What the plugin was asked to do to the window.
final _window = <String>[];
bool _grants = true;

final _onPc = TargetPlatformVariant({
  TargetPlatform.windows,
  TargetPlatform.linux,
});

Future<AppState> _open(
  WidgetTester tester, {
  Grants allowed = mayBoth,
  DeviceOs os = DeviceOs.windows,
}) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (
    call,
  ) async {
    if (call.arguments is bool) {
      _window.add('${call.method} ${call.arguments}');
    }
    return switch (call.method) {
      'create' => 1,
      'grabKeys' || 'captureMouse' => _grants,
      _ => null,
    };
  });
  return openScreen(tester, allowed: allowed, size: desktop, os: os);
}

/// Over the middle of the picture.
Future<TestGesture> _mouse(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(tester.getCenter(find.byType(VideoView)));
  return mouse;
}

ViewInput _button(MouseButton button, bool down) =>
    ViewInput.button(button: button, down: down);

PaintPattern _drawnAt(Offset at) => paints
  ..translate(x: at.dx, y: at.dy)
  ..something((method, _) => method == #drawImage);

List<ViewInput> _withoutMoves() => [
  for (final input in rust.inputs)
    if (input is! ViewInput_MoveTo) input,
];

void main() {
  useFakes();
  setUp(() {
    _window.clear();
    _grants = true;
  });

  testWidgets('a mouse points without a click and has five buttons', (
    tester,
  ) async {
    await _open(tester);
    final picture = tester.getRect(find.byType(VideoView));
    final mouse = await _mouse(tester);
    final middle = rust.inputs.single as ViewInput_MoveTo;
    expect((middle.display, middle.x, middle.y), ('one', 32768, 32768));

    for (final (bit, button) in const [
      (kPrimaryButton, MouseButton.left),
      (kSecondaryButton, MouseButton.right),
      (kMiddleMouseButton, MouseButton.middle),
      (kBackMouseButton, MouseButton.back),
      (kForwardMouseButton, MouseButton.forward),
    ]) {
      rust.inputs.clear();
      final press = await tester.startGesture(
        picture.center,
        kind: PointerDeviceKind.mouse,
        buttons: bit,
      );
      await press.up();
      expect(_withoutMoves(), [_button(button, true), _button(button, false)]);
    }

    // A drag goes on outside the picture and stops at the display's edge.
    rust.inputs.clear();
    await mouse.down(picture.center);
    await mouse.moveTo(picture.centerLeft);
    await mouse.moveTo(Offset(picture.center.dx, picture.bottom + 5000));
    final edge = rust.inputs.last as ViewInput_MoveTo;
    expect((edge.x, edge.y), (32768, 65535));
    await mouse.up();
    expect(_withoutMoves(), [
      _button(MouseButton.left, true),
      _button(MouseButton.left, false),
    ]);
    await mouse.removePointer();
    await leave(tester);
  }, variant: _onPc);

  testWidgets('typing goes to an Android phone as text, shortcuts as keys', (
    tester,
  ) async {
    await _open(tester, os: DeviceOs.android);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD, character: 'ก');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC, character: 'c');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter, character: '\r');
    expect(rust.inputs, [
      const ViewInput.text(text: 'ก'),
      key(0xe0, true),
      key(0x06, true),
      key(0x28, true),
    ]);
    for (final held in [
      LogicalKeyboardKey.keyD,
      LogicalKeyboardKey.keyC,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.controlLeft,
    ]) {
      await tester.sendKeyUpEvent(held);
    }
    await leave(tester);
  }, variant: _onPc);

  testWidgets('a second button counts while the first is held', (tester) async {
    await _open(tester);
    final at = tester.getCenter(find.byType(VideoView));
    void send(PointerEvent event) => tester.binding.handlePointerEvent(event);
    const mouse = PointerDeviceKind.mouse;
    send(PointerAddedEvent(kind: mouse, position: at));
    send(PointerDownEvent(kind: mouse, position: at, buttons: 1));
    send(PointerMoveEvent(kind: mouse, position: at, buttons: 3));
    send(PointerMoveEvent(kind: mouse, position: at, buttons: 2));
    send(PointerUpEvent(kind: mouse, position: at));
    send(PointerRemovedEvent(kind: mouse, position: at));
    expect(_withoutMoves(), [
      _button(MouseButton.left, true),
      _button(MouseButton.right, true),
      _button(MouseButton.left, false),
      _button(MouseButton.right, false),
    ]);
    await leave(tester);
  }, variant: _onPc);

  testWidgets('the wheel scrolls a notch at a time, a touchpad smoothly', (
    tester,
  ) async {
    await _open(tester);
    final at = tester.getCenter(find.byType(VideoView));
    final notch = defaultTargetPlatform == TargetPlatform.windows
        ? 100.0
        : 53.0;
    await tester.sendEventToBinding(
      PointerScrollEvent(position: at, scrollDelta: Offset(0, -notch)),
    );
    expect(rust.inputs, [const ViewInput.scroll(dx: 0, dy: -1)]);
    rust.inputs.clear();
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await pad.panZoomStart(at);
    await pad.panZoomUpdate(at, pan: const Offset(0, 20));
    await pad.panZoomEnd();
    expect(rust.inputs, [const ViewInput.scroll(dx: 0, dy: -.5)]);
    await leave(tester);
  }, variant: _onPc);

  testWidgets("the other device's cursor goes with the mouse", (tester) async {
    await _open(tester);
    MouseCursor cursor() => tester
        .widget<MouseRegion>(
          find
              .descendant(
                of: find.byType(TouchArea),
                matching: find.byType(MouseRegion),
              )
              .first,
        )
        .cursor;
    expect(cursor(), MouseCursor.defer, reason: 'nothing to show instead yet');
    rust.view.add(
      ViewEvent.cursor(
        x: 0,
        y: 0,
        visible: true,
        image: CursorImage(
          width: 32,
          height: 32,
          hotspotX: 0,
          hotspotY: 0,
          rgba: Uint8List(32 * 32 * 4),
        ),
      ),
    );
    await decoded(tester);
    expect(cursor(), SystemMouseCursors.none);
    final mouse = await _mouse(tester);
    await tester.pump();
    final area = tester.getRect(find.byType(TouchArea));
    final at = tester.getCenter(find.byType(VideoView)) - area.topLeft;
    final paint = find.descendant(
      of: find.byType(TouchArea),
      matching: find.byType(CustomPaint),
    );
    expect(paint.last, _drawnAt(at));
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    final corner = tester.getTopLeft(find.byType(VideoView)) - area.topLeft;
    expect(paint.last, _drawnAt(corner));
    await mouse.removePointer();
    await leave(tester);
  }, variant: _onPc);

  testWidgets('keys go by their place, repeat, and are let go with the focus', (
    tester,
  ) async {
    await _open(tester);
    rust.inputs.clear();
    const z = LogicalKeyboardKey.keyZ;
    // A German Z is where the Y of a US keyboard is.
    await tester.sendKeyDownEvent(z, physicalKey: PhysicalKeyboardKey.keyY);
    await tester.sendKeyRepeatEvent(z, physicalKey: PhysicalKeyboardKey.keyY);
    expect(rust.inputs, [key(0x1c, true), key(0x1c, true)]);
    final mouse = await _mouse(tester);
    await mouse.down(tester.getCenter(find.byType(VideoView)));
    rust.inputs.clear();

    // Another window comes to the front.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(rust.inputs, [const ViewInput.releaseAll()]);
    await mouse.up();
    await tester.sendKeyUpEvent(z, physicalKey: PhysicalKeyboardKey.keyY);
    expect(_withoutMoves(), [const ViewInput.releaseAll()]);
    rust.inputs.clear();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(rust.inputs, [key(0x2b, true), key(0x2b, false)]);
    await mouse.removePointer();
    await leave(tester);
  }, variant: _onPc);

  testWidgets('system keys go along only while the picture has the focus', (
    tester,
  ) async {
    await _open(tester);
    expect(_window, isEmpty);
    await tester.tap(find.byTooltip('Send Alt+Tab and the Windows key too'));
    await tester.pump();
    expect(_window, ['grabKeys true']);
    expect(find.textContaining('Ctrl+Alt+Shift+Q'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    expect(find.textContaining('Ctrl+Alt+Shift+Q'), findsNothing);

    rust.inputs.clear();
    for (final down in [true, false]) {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        _channel.name,
        _channel.codec.encodeMethodCall(
          MethodCall('key', {'usage': 0xe3, 'down': down}),
        ),
        null,
      );
    }
    expect(rust.inputs, [key(0xe3, true), key(0xe3, false)]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(_window.last, 'grabKeys false');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(_window.last, 'grabKeys true');
    // Control is taken away.
    rust.events.add(LinkEvent.changed(peer: desk(mayView)));
    await settle(tester);
    expect(_window.last, 'grabKeys false');
    await leave(tester);

    _grants = false;
    await tester.pumpWidget(const SizedBox());
  }, variant: _onPc);

  testWidgets('a refused grab does not pretend', (tester) async {
    await _open(tester);
    _grants = false;
    await tester.tap(find.byTooltip('Send Alt+Tab and the Windows key too'));
    await settle(tester);
    expect(
      find.byTooltip('Send Alt+Tab and the Windows key too'),
      findsOneWidget,
    );
    await leave(tester);
  }, variant: _onPc);

  testWidgets('full screen keeps a way out for the mouse and the keyboard', (
    tester,
  ) async {
    await _open(tester);
    await tester.tap(find.byTooltip('Full screen'));
    await tester.pump();
    expect(_window, ['fullScreen true']);
    expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Leave full screen'));
    await tester.pump();
    expect(_window.last, 'fullScreen false');

    await tester.tap(find.byTooltip('Full screen'));
    await tester.tap(find.byTooltip('Send Alt+Tab and the Windows key too'));
    await tester.pump();
    for (final held in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.shiftLeft,
    ]) {
      await tester.sendKeyDownEvent(held);
    }
    rust.inputs.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await settle(tester);
    expect(_window.sublist(4), ['fullScreen false', 'grabKeys false']);
    expect(rust.inputs, contains(const ViewInput.releaseAll()));
    expect(rust.inputs, isNot(contains(key(0x14, true))));
    for (final held in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.shiftLeft,
    ]) {
      await tester.sendKeyUpEvent(held);
    }
    // The keyboard is at the button that leaves the page.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TouchArea), findsNothing);
  }, variant: _onPc);

  testWidgets('a captured mouse goes by its own steps, until it is let go', (
    tester,
  ) async {
    final state = await _open(tester);
    state.input.set(InputPref.speed, 200);
    await tester.tap(find.byTooltip('Capture the mouse, for games'));
    await tester.pump();
    expect(_window, ['captureMouse true']);
    expect(find.textContaining('Ctrl+Alt+Shift+Q'), findsOneWidget);
    rust.inputs.clear();
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(
        MethodCall('moved', Float64List.fromList([3, -4])),
      ),
      null,
    );
    expect(rust.inputs, [const ViewInput.move(dx: 6, dy: -8)]);
    rust.inputs.clear();
    // The pointer stopped where the button is, which must not be pressed again.
    final at = tester.getCenter(find.byTooltip('Capture the mouse, for games'));
    final press = await tester.startGesture(
      at,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await press.up();
    expect(rust.inputs, [
      _button(MouseButton.right, true),
      _button(MouseButton.right, false),
    ]);
    // Another window comes to the front, and this one again.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(_window.last, 'captureMouse false');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(_window.last, 'captureMouse true');

    for (final held in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.keyQ,
    ]) {
      await tester.sendKeyDownEvent(held);
    }
    await settle(tester);
    expect(_window.last, 'captureMouse false');
    for (final held in [
      LogicalKeyboardKey.keyQ,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.controlLeft,
    ]) {
      await tester.sendKeyUpEvent(held);
    }

    _grants = false;
    await tester.tap(find.byTooltip('Capture the mouse, for games'));
    await settle(tester);
    expect(find.textContaining('does not let apps capture'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await settle(tester);
    await leave(tester);
  }, variant: _onPc);

  testWidgets('without permission the mouse and keyboard do nothing', (
    tester,
  ) async {
    await _open(tester, allowed: mayView);
    final mouse = await _mouse(tester);
    await mouse.down(tester.getCenter(find.byType(VideoView)));
    await mouse.up();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    expect(rust.inputs, isEmpty);
    expect(find.byTooltip('View only'), findsOneWidget);
    await mouse.removePointer();
    await leave(tester);
  }, variant: _onPc);

  testWidgets('a tablet with a mouse and a keyboard works the same', (
    tester,
  ) async {
    await openScreen(tester);
    final mouse = await _mouse(tester);
    expect(rust.inputs.single, isA<ViewInput_MoveTo>());
    rust.inputs.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    expect(rust.inputs, [key(0x04, true), key(0x04, false)]);
    await mouse.removePointer();
    await leave(tester);
  });
}
