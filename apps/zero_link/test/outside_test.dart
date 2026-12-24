import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/firewall.dart';
import 'package:zero_link/src/rust/api/link.dart';

import 'fakes.dart';

final _switch = find.descendant(
  of: find.ancestor(
    of: find.textContaining('over the internet while'),
    matching: find.byType(SwitchListTile),
  ),
  matching: find.byType(Switch),
);

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.tap(what);
  await tester.pumpAndSettle();
}

Future<void> _say(WidgetTester tester, OutsideState state) async {
  rust.events.add(LinkEvent.outside(state: state));
  await tester.pumpAndSettle();
}

void main() {
  useFakes();

  testWidgets('links from outside are off until their owner wants them', (
    tester,
  ) async {
    final firewall = FakeFirewall()..allowed = true;
    await pumpApp(tester, desktop, firewall: firewall);
    await _tap(tester, find.text('Settings'));
    expect(tester.widget<Switch>(_switch).value, false);
    expect(rust.calls, isNot(contains('outside true')));

    // Windows asks, and its owner may say no.
    firewall.userAgrees = false;
    await _tap(tester, _switch);
    expect(rust.calls, contains('outside true'));
    expect(find.textContaining('still keeps devices'), findsOneWidget);
    firewall.userAgrees = true;
    await _tap(tester, find.text('Change it in Windows'));
    expect(firewall.openOutside, true);
    expect(find.textContaining('Windows Firewall still'), findsNothing);

    await _say(tester, OutsideState.looking);
    expect(find.text('Asking the router…'), findsOneWidget);
    await _say(tester, OutsideState.shared);
    expect(find.textContaining('CGNAT'), findsOneWidget);
    await _say(tester, OutsideState.closed);
    expect(find.textContaining('UPnP'), findsOneWidget);
    expect(find.textContaining('Tailscale'), findsOneWidget);

    // Off again: the firewall goes back to the local network, or says that it did not.
    firewall.userAgrees = false;
    await _tap(tester, _switch);
    await _say(tester, OutsideState.off);
    expect(rust.calls.last, 'outside false');
    expect(find.textContaining('still lets devices'), findsOneWidget);
    firewall.userAgrees = true;
    await _tap(tester, find.text('Change it in Windows'));
    expect((firewall.allowed, firewall.openOutside), (true, false));
  });

  testWidgets('the choice is kept, and checked with the device', (
    tester,
  ) async {
    final settings = File('${dataDir.path}/settings.json')
      ..writeAsStringSync('{"outside":"on"}');
    final state = await pumpApp(tester, desktop);
    expect(rust.calls, contains('outside true'));
    state.setOutside(false);
    expect(jsonDecode(settings.readAsStringSync())['outside'], null);
    state.setOutside(true);
    expect(jsonDecode(settings.readAsStringSync())['outside'], 'on');

    await _say(tester, OutsideState.closed);
    await _tap(tester, find.text('Settings'));
    await _tap(tester, find.text('Check now'));
    expect(find.text('Links from outside'), findsOneWidget);
    expect(find.textContaining('UPnP'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a linked device says how', (tester) async {
    rust.paired = [
      peer(fpA, 'Phone', connected: true, way: LinkWay.cable),
      peer(fpB, 'Laptop', connected: true, way: LinkWay.network),
    ];
    await pumpApp(tester, desktop);
    expect(find.text('Connected · USB cable'), findsOneWidget);
    expect(find.text('Connected · Wi-Fi / LAN'), findsOneWidget);
    rust.events.add(
      LinkEvent.changed(
        peer: peer(fpB, 'Laptop', connected: true, way: LinkWay.internet),
      ),
    );
    await settle(tester);
    expect(find.text('Connected · Internet'), findsOneWidget);
  });

  testWidgets('fits a 360px phone in Thai with doubled text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    rust.paired = [
      peer(fpA, 'คอมในห้องทำงาน', connected: true, way: LinkWay.internet),
    ];
    final state = await pumpApp(tester, const Size(360, 640));
    state.setLanguage('th');
    state.setOutside(true);
    await tester.pumpAndSettle();
    expect(find.text('เชื่อมต่อแล้ว · อินเทอร์เน็ต'), findsOneWidget);
    await _tap(tester, find.text('การตั้งค่า'));
    for (final outside in OutsideState.values) {
      await _say(tester, outside);
      await tester.ensureVisible(find.text('ลิงก์จากนอกบ้าน'));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.textContaining('Apple Devices'));
    await tester.pumpAndSettle();
  });

  test('the firewall lets the internet in by a rule of its own', () {
    const exe = r"C:\Users\O'Neil\zero_link.exe";
    final home = Firewall.script(exe);
    expect(home, isNot(contains('remoteip=any')));
    final outside = Firewall.script(exe, outside: true);
    expect(outside, contains('remoteip=localsubnet'));
    expect(
      outside,
      contains(
        r'"name=Zero Link outside ($exe)" dir=in action=allow protocol=UDP '
        r'profile=any remoteip=any "program=$exe"',
      ),
    );
    // Turning it off takes the rule away, with all others of this program.
    expect(home, contains('delete rule name=all'));
    expect(outside.trim().split('\n').last, r'exit $LASTEXITCODE');
  });
}
