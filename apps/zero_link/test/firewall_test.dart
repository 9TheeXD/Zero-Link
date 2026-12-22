import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zero_link/firewall.dart';

import 'fakes.dart';

void main() {
  useFakes();

  test('the script survives quotes and Thai letters in the path', () {
    const exe = r"C:\Users\O'Neil\โปรแกรม\zero_link.exe";
    final script = Firewall.script(exe);
    expect(
      script,
      startsWith(r"$exe = 'C:\Users\O''Neil\โปรแกรม\zero_link.exe'"),
    );
    expect(
      script.indexOf('delete rule name=all'),
      lessThan(script.indexOf('add rule')),
    );
    final bytes = base64Decode(Firewall.encode(script));
    expect(
      String.fromCharCodes([
        for (var i = 0; i < bytes.length; i += 2) bytes[i] | bytes[i + 1] << 8,
      ]),
      script,
    );
  });

  testWidgets('a blocked PC says so and can be allowed', (tester) async {
    final firewall = FakeFirewall()..userAgrees = false;
    await pumpApp(tester, desktop, firewall: firewall);
    expect(find.textContaining("may block other devices"), findsOneWidget);

    await tester.tap(find.text('Allow'));
    await settle(tester);
    expect(find.textContaining('Nothing was changed'), findsOneWidget);

    firewall.userAgrees = true;
    await tester.tap(find.text('Allow'));
    await settle(tester);
    expect(find.textContaining('now allows Zero-Link'), findsOneWidget);
    expect(find.text('Allow'), findsNothing);
  });

  testWidgets('an allowed PC stays quiet', (tester) async {
    await pumpApp(tester, desktop, firewall: FakeFirewall()..allowed = true);
    expect(find.textContaining('Windows Firewall'), findsNothing);
  });
}
