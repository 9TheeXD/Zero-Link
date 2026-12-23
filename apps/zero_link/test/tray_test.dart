import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zero_link/tray.dart';

import 'fakes.dart';

void main() {
  useFakes();

  testWidgets('the tray speaks the language of the app', (tester) async {
    const channel = MethodChannel('zero_link/tray');
    final messenger = tester.binding.defaultBinaryMessenger;
    final menus = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      menus.add(call.arguments);
      return null;
    });
    Future<void> shown(bool value) async {
      final call = channel.codec.encodeMethodCall(MethodCall('shown', value));
      await messenger.handlePlatformMessage(channel.name, call, null);
      await tester.pump();
    }

    final state = await pumpApp(tester, desktop, tray: Tray());
    expect(menus.single, ['Open', 'Quit']);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    // Without an icon there, closing the window ends the app.
    expect(find.text('Stays open in the tray'), findsNothing);
    await shown(true);
    expect(find.text('Stays open in the tray'), findsOneWidget);

    state.setLanguage('th');
    await tester.pumpAndSettle();
    expect(menus.last, ['เปิด', 'ออก']);
    expect(menus, hasLength(2));
    await shown(false);
    expect(find.text('ทำงานต่อใน tray'), findsNothing);
  });
}
