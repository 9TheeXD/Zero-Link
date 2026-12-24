import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zero_link/tray.dart';

import 'fakes.dart';
import 'screen_test.dart' show mayBoth;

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

  testWidgets('a computer says who sees its screen, and ends it', (
    tester,
  ) async {
    const channel = MethodChannel('zero_link/tray');
    final messenger = tester.binding.defaultBinaryMessenger;
    Object? menu;
    messenger.setMockMethodCallHandler(channel, (call) async {
      menu = call.arguments;
      return null;
    });
    rust.paired = [
      peer(fpA, 'iPad', connected: true, granted: mayBoth),
      peer(fpB, 'phone', connected: true),
    ];
    await pumpApp(tester, desktop, tray: Tray());
    expect(menu, ['Open', 'Quit']);

    rust.viewers.add([fpA]);
    await settle(tester);
    rust.viewers.add([fpA, fpB]);
    await settle(tester);
    const ipad = 'iPad sees this screen and may control it';
    const both = [ipad, 'phone sees this screen'];
    expect(menu, ['Open', 'Quit', 'Stop sharing', ...both]);
    for (final line in both) {
      expect(find.textContaining(line), findsOneWidget);
    }
    // Once for each, as the window may be hidden.
    expect(rust.calls, ['call Zero Link', 'call Zero Link']);
    rust.calls.clear();

    await tester.tap(find.text('Stop sharing').last);
    expect(rust.calls, ['stopViewer b']);
    rust.viewers.add([fpA]);
    await settle(tester);
    expect(menu, ['Open', 'Quit', 'Stop sharing', ipad]);

    rust.calls.clear();
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('stopSharing')),
      null,
    );
    expect(rust.calls, ['stopViewer a']);
    rust.viewers.add([]);
    await settle(tester);
    expect(menu, ['Open', 'Quit']);
    expect(find.text('Stop sharing'), findsNothing);
  });
}
