import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zero_link/src/rust/api/link.dart';

import 'fakes.dart';

void main() {
  useFakes();
  final desk = PeerInfo(fingerprint: fpA, name: 'desk');
  final code = 'zerolink://pair?h=192.168.1.20&p=47800&f=$fpA&t=x&n=desk';

  testWidgets('only paired computers connect by themselves, once', (
    tester,
  ) async {
    rust.paired = [desk];
    rust.failConnect = true;
    await pumpApp(tester, isHost: false);
    expect(find.text('Not found on this network'), findsOneWidget);

    bonsoir.appear('stranger', fpB);
    bonsoir.appear('desk', fpA);
    bonsoir.appear('desk', fpA);
    await settle(tester);
    bonsoir.appear('desk', fpA);
    await settle(tester);
    expect(rust.calls, ['connect a 192.168.1.20:47800']);
    expect(find.text('stranger'), findsOneWidget);
    expect(find.textContaining("No answer from the computer"), findsOneWidget);

    rust.failConnect = false;
    bonsoir.vanish('desk');
    bonsoir.appear('desk', fpA);
    await settle(tester);
    expect(rust.calls.length, 2);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('junk TXT data is ignored', (tester) async {
    rust.paired = [desk];
    await pumpApp(tester, isHost: false);
    bonsoir.appear('evil', '../../etc');
    bonsoir.appear('evil', fpA.toUpperCase());
    await settle(tester);
    expect(find.text('evil'), findsNothing);
    expect(rust.calls, isEmpty);
  });

  testWidgets('a manual disconnect holds until the user connects again', (
    tester,
  ) async {
    rust.paired = [desk];
    await pumpApp(tester, isHost: false);
    bonsoir.appear('desk', fpA);
    await settle(tester);
    await tester.tap(find.text('Disconnect'));
    await settle(tester);
    bonsoir.vanish('desk');
    bonsoir.appear('desk', fpA);
    await settle(tester);
    expect(find.text('Nearby, not connected'), findsOneWidget);
    expect(rust.calls, ['connect a 192.168.1.20:47800', 'disconnect a']);

    await tester.tap(find.text('Connect'));
    await settle(tester);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('coming back to the app reconnects a link that went quiet', (
    tester,
  ) async {
    rust.paired = [desk];
    await pumpApp(tester, isHost: false);
    bonsoir.appear('desk', fpA);
    await settle(tester);
    rust.calls.clear();

    for (final step in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(step);
    }
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(rust.calls, ['disconnect a', 'connect a ']);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('scanning pairs once and ignores other codes', (tester) async {
    await pumpApp(tester, isHost: false);
    await tester.tap(find.text('Add computer'));
    await tester.pumpAndSettle();
    camera.see('https://example.com');
    await settle(tester);
    expect(find.text("That isn't a Zero-Link code."), findsOneWidget);

    camera.see(code, frames: 3);
    await tester.pumpAndSettle();
    expect(rust.calls, ['pair $code']);
    expect(find.text('desk'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('a refused code explains itself and can be scanned again', (
    tester,
  ) async {
    rust.failPair = true;
    await pumpApp(tester, isHost: false);
    await tester.tap(find.text('Add computer'));
    await tester.pumpAndSettle();
    camera.see(code);
    await settle(tester);
    expect(find.text("Couldn't pair"), findsOneWidget);
    expect(find.textContaining('already used or has expired'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Point the camera'), findsOneWidget);
  });

  testWidgets('a link can be pasted when the camera is denied', (tester) async {
    camera.error = const MobileScannerException(
      errorCode: MobileScannerErrorCode.permissionDenied,
    );
    await pumpApp(tester, isHost: false);
    await tester.tap(find.text('Add computer'));
    await tester.pumpAndSettle();
    expect(find.text('Camera access is off'), findsOneWidget);
    await tester.tap(find.text('Paste a link instead'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'https://example.com');
    await tester.tap(find.text('Pair'));
    await tester.pump();
    expect(find.textContaining('It starts with zerolink://'), findsOneWidget);
    expect(rust.calls, isEmpty);

    await tester.enterText(find.byType(TextField), ' $code\n');
    await tester.tap(find.text('Pair'));
    await tester.pumpAndSettle();
    expect(rust.calls, ['pair $code']);
  });

  testWidgets('fits a 360px phone in Thai with doubled text', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = const [Locale('th')];
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    rust.paired = [desk];
    final state = await pumpApp(tester, isHost: false);
    bonsoir.appear('desk', fpA);
    await settle(tester);
    rust.events.add(LinkEvent.rtt(fingerprint: fpA, micros: 128400));
    await tester.pump();
    expect(state.peers.single.rttMicros, 128400);
    expect(find.text('เชื่อมต่อแล้ว'), findsOneWidget);
  });
}
