import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/android.dart';
import 'package:zero_link/src/rust/api/link.dart';

import 'fakes.dart';
import 'screen_test.dart' show mayBoth;

void main() {
  useFakes();

  testWidgets('control explains what Android has to allow, until it does', (
    tester,
  ) async {
    var allowed = false;
    var shell = ShellState.missing;
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('zero_link/sharing'),
      (call) async {
        calls.add([call.method, ?call.arguments].join(' '));
        return switch (call.method) {
          'canControl' => allowed,
          'isRestricted' => true,
          'shellState' => shell.name,
          _ => null,
        };
      },
    );
    rust.paired = [peer(fpA, 'desk')];
    await pumpApp(tester, phone);
    await tester.ensureVisible(find.text('desk'));
    await tester.tap(find.text('desk'));
    await tester.pumpAndSettle();
    const accessibility =
        'openSettings android.settings.ACCESSIBILITY_SETTINGS';
    final open = find.text("Open Android's settings");
    expect(open, findsNothing);
    Future<void> flip(String title) async {
      await tester.ensureVisible(find.text(title));
      await tester.tap(find.text(title));
      await settle(tester);
    }

    await flip('See this screen');
    expect(open, findsNothing, reason: 'viewing needs none of it');

    rust.events.add(
      LinkEvent.changed(peer: peer(fpA, 'desk', granted: mayBoth)),
    );
    await settle(tester);
    Future<void> comeBack() async {
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
    }

    expect(open, findsNothing, reason: 'this APK has no such service');
    for (final (state, button) in [
      (ShellState.missing, 'Get Shizuku'),
      (ShellState.stopped, 'Open Shizuku'),
      (ShellState.unasked, 'Allow Zero Link'),
    ]) {
      shell = state;
      await comeBack();
      expect(
        find.textContaining('“Build number” 7 times'),
        state == ShellState.unasked ? findsNothing : findsOneWidget,
      );
      await tester.ensureVisible(find.text(button));
      await tester.tap(find.text(button));
      expect(calls.where((call) => call == 'setUpShell'), hasLength(1));
      calls.clear();
    }

    controllable = true;
    addTearDown(() => controllable = false);
    await comeBack();
    // The switch for the clipboard names it, too.
    expect(find.textContaining('Shizuku lets Zero Link tap'), findsNothing);
    expect(find.textContaining('read the screen'), findsOneWidget);
    expect(find.textContaining('Allow restricted settings'), findsOneWidget);
    await tester.ensureVisible(open);
    // Not before its owner agreed to what it is for.
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.textContaining('reads the text field'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains(accessibility)));
    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agree and open settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Open App info'));
    await tester.tap(find.text('Open App info'));
    expect(calls, containsAllInOrder([accessibility, 'openAppInfo']));

    allowed = true;
    await comeBack();
    expect(open, findsNothing);
  });
}
