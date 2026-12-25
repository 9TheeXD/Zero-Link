import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/background.dart';
import 'package:zero_link/camera/camera_page.dart';
import 'package:zero_link/src/rust/api/camera.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/api/screen.dart';

import 'fakes.dart';

final _mayCamera = noGrants.set(Permission.camera, true);
const _open = 'Use its camera and microphone';

PeerInfo _phone({Grants? allowed}) => peer(
  fpA,
  'Pixel',
  os: DeviceOs.android,
  kind: DeviceKind.phone,
  connected: true,
  allowed: allowed ?? _mayCamera,
);

void _has(List<String> sources) => rust.camera.add(
  CameraEvent.view(
    event: ViewEvent.displays(
      displays: [
        for (final id in sources)
          ViewDisplay(
            id: id,
            name: '',
            width: 1920,
            height: 1080,
            primary: false,
          ),
      ],
    ),
  ),
);

void _view(ViewEvent event) => rust.camera.add(CameraEvent.view(event: event));

Future<void> _start(WidgetTester tester) async {
  _has(['front', 'back', 'back torch', 'microphone']);
  await settle(tester);
  _view(const ViewEvent.resized(width: 1280, height: 720));
  await settle(tester);
}

/// Bars that wait never settle.
Future<void> _turnPage(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await settle(tester);
}

Future<AppState> _computer(WidgetTester tester) async {
  rust.paired = [_phone()];
  final state = await pumpApp(tester, desktop);
  await tester.tap(find.text('Pixel').first);
  await tester.pumpAndSettle();
  rust.calls.clear();
  await tester.tap(find.text(_open));
  await _turnPage(tester);
  return state;
}

Finder _switch(String title) => find.widgetWithText(SwitchListTile, title);

void main() {
  useFakes();

  testWidgets('a computer uses the camera of a phone, and goes on with it', (
    tester,
  ) async {
    await _computer(tester);
    expect(find.textContaining('Waiting for Pixel'), findsOneWidget);
    await _start(tester);
    // The microphone only once it is wanted.
    expect(rust.calls, ['openCamera a', 'camera back 0']);
    expect(find.textContaining('Waiting'), findsNothing);
    expect(find.textContaining('choose “Zero Link”'), findsOneWidget);

    rust.calls.clear();
    await tester.tap(find.byTooltip('Light'));
    await tester.tap(find.byTooltip('Turn the picture'));
    await settle(tester);
    await tester.tap(find.byTooltip('Front or back camera'));
    await settle(tester);
    expect(find.byTooltip('Light'), findsNothing);
    await tester.tap(_switch('Microphone'));
    await settle(tester);
    await tester.tap(_switch('Camera'));
    await settle(tester);
    expect(rust.calls, [
      'camera back torch 0',
      'camera back torch 1',
      'camera front 1',
      'camera front 1 sound',
      'camera sound',
    ]);
    expect(find.text('The camera is off'), findsOneWidget);
    rust.camera.add(const CameraEvent.microphone(error: 'no server'));
    await settle(tester);
    expect(find.textContaining('do not get it: no server'), findsOneWidget);

    // Neither is wanted: the phone is left alone.
    rust.calls.clear();
    await tester.tap(_switch('Microphone'));
    await settle(tester);
    expect(rust.calls, ['closeCamera']);
    await tester.tap(_switch('Camera'));
    await settle(tester);
    await _start(tester);
    expect(rust.calls, ['closeCamera', 'openCamera a', 'camera front 1']);

    rust.calls.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _turnPage(tester);
    expect(find.byType(CameraPage), findsNothing);
    expect(rust.calls, isEmpty);
    expect(find.textContaining('Pixel is the camera of this'), findsOneWidget);
    await tester.tap(find.text('Stop camera and microphone'));
    await settle(tester);
    expect(rust.calls, ['closeCamera']);
    expect(find.textContaining('Pixel is the camera of this'), findsNothing);
  });

  testWidgets('a lost link comes back, an end stays one', (tester) async {
    await _computer(tester);
    await _start(tester);
    rust.calls.clear();
    _view(const ViewEvent.ended(reason: ViewEnd.linkLost, detail: ''));
    await settle(tester);
    expect(find.text('The link to Pixel is gone'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    await _start(tester);
    expect(rust.calls, ['closeCamera', 'openCamera a', 'camera back 0']);

    rust.calls.clear();
    _view(const ViewEvent.ended(reason: ViewEnd.stopped, detail: ''));
    await settle(tester);
    expect(
      find.text('Pixel stopped its camera and microphone'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    expect(rust.calls, ['closeCamera']);
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(rust.calls.last, 'openCamera a');
  });

  testWidgets('a camera without a picture is not waited for in silence', (
    tester,
  ) async {
    await _computer(tester);
    _has(['front', 'back', 'microphone']);
    await settle(tester);
    expect(find.textContaining('Waiting for Pixel'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    expect(find.textContaining('No picture from Pixel yet'), findsOneWidget);
    // It may still come.
    _view(const ViewEvent.resized(width: 1280, height: 720));
    await settle(tester);
    expect(find.textContaining('No picture from'), findsNothing);

    for (final (said, shown) in [
      ('only an app in full screen gets the camera', 'only to an app in full'),
      ('another app uses the camera', 'Another app there uses the camera'),
      ('the app may not use the camera', 'may not use the camera there'),
      ('the camera gives no pictures', 'No picture came from its camera'),
      ('camera error 3', 'camera error 3'),
    ]) {
      _view(ViewEvent.ended(reason: ViewEnd.failed, detail: said));
      await settle(tester);
      expect(find.text('The camera of Pixel does not work'), findsOneWidget);
      expect(find.textContaining(shown), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await settle(tester);
    }
  });

  testWidgets('a phone offers itself, and its owner here decides', (
    tester,
  ) async {
    rust.paired = [_phone()];
    await pumpApp(tester, desktop);
    rust.calls.clear();
    // Of a device that is not paired.
    rust.cameraOffers.add(fpB);
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    rust.cameraOffers.add(fpA);
    await tester.pumpAndSettle();
    expect(
      find.text('Pixel offers to be the camera of this computer'),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(rust.calls, isEmpty);

    rust.cameraOffers.add(fpA);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use as camera'));
    await _turnPage(tester);
    expect(find.byType(CameraPage), findsOneWidget);
    expect(rust.calls, ['openCamera a']);
  });

  testWidgets('a phone says who has its camera, and stops it', (tester) async {
    Map<Object?, Object?>? notice;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('zero_link/background'),
      (call) async {
        if (call.method == 'update') notice = call.arguments as Map;
        return null;
      },
    );
    rust.paired = [peer(fpA, 'desk', os: DeviceOs.linux, connected: true)];
    await pumpApp(tester, phone, background: Background());
    await tester.ensureVisible(find.text('desk').first);
    await tester.tap(find.text('desk').first);
    await tester.pumpAndSettle();
    rust.calls.clear();
    await tester.ensureVisible(find.text('Be the camera of desk'));
    await tester.tap(find.text('Be the camera of desk'));
    await settle(tester);
    expect(rust.calls, ['grant a camera', 'offerCamera a']);
    await tester.pageBack();
    await tester.pumpAndSettle();

    rust.cameraUsers.add([fpA]);
    await settle(tester);
    const used = 'desk uses the camera or microphone of this device';
    expect(find.textContaining(used), findsOneWidget);
    expect(notice!['title'], used);
    expect(notice!['stopSharing'], 'Stop camera and microphone');
    rust.calls.clear();
    await tester.tap(find.text('Stop camera and microphone'));
    expect(rust.calls, ['stopCamera a']);
    rust.cameraUsers.add([]);
    await settle(tester);
    expect(find.textContaining(used), findsNothing);
    expect(notice!['stopSharing'], 'Stop sharing');
  });

  testWidgets('only for devices that can', (tester) async {
    rust.paired = [_phone(allowed: noGrants)];
    await pumpApp(tester, desktop);
    await tester.tap(find.text('Pixel').first);
    await tester.pumpAndSettle();
    expect(find.text(_open), findsNothing);
    // What a phone could not use is not offered to it.
    expect(_switch('Camera and microphone'), findsNothing);
  });

  testWidgets('iOS has the camera only in front', (tester) async {
    await pumpApp(tester, phone);
    rust.calls.clear();
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(rust.calls, contains('inFront false'));
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(rust.calls, contains('inFront true'));
    await tester.pump(const Duration(seconds: 5));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('the page fits a narrow window, in Thai, with large text', (
    tester,
  ) async {
    rust.outlets = const CameraOutlets(
      camera: false,
      loopback: false,
      microphone: false,
    );
    final state = await _computer(tester);
    tester.view.physicalSize = const Size(360, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    state.setLanguage('th');
    await _turnPage(tester);
    await _start(tester);
    for (final error in ['', 'v4l2sink: no element, and a long reason']) {
      rust.camera.add(CameraEvent.camera(error: error));
      await settle(tester);
    }
    await tester.scrollUntilVisible(
      find.text('ตรวจเครื่องนี้'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    for (final reason in ViewEnd.values) {
      _view(ViewEvent.ended(reason: reason, detail: 'ก' * 200));
      await settle(tester);
      if (reason == ViewEnd.linkLost) {
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
        continue;
      }
      await tester.ensureVisible(find.text('ลองอีกครั้ง'));
      await tester.tap(find.text('ลองอีกครั้ง'));
      await settle(tester);
    }
    expect(tester.takeException(), isNull);
  });
}
