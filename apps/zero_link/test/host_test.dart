import 'package:flutter_test/flutter_test.dart';
import 'package:zero_link/src/rust/api/link.dart';

import 'fakes.dart';

void main() {
  useFakes();
  final phone = PeerInfo(fingerprint: fpB, name: 'Pixel 9');

  testWidgets('events update the paired list', (tester) async {
    await pumpApp(tester, isHost: true);
    expect(find.textContaining('No paired devices yet'), findsOneWidget);
    expect(find.text('192.168.1.20:47800'), findsOneWidget);

    rust.events.add(LinkEvent.connected(peer: phone));
    await settle(tester);
    expect(find.text('Pixel 9'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Measuring…'), findsOneWidget);

    rust.events.add(LinkEvent.rtt(fingerprint: fpB, micros: 1840));
    await settle(tester);
    expect(find.textContaining('1.84', findRichText: true), findsOneWidget);

    rust.events.add(LinkEvent.disconnected(fingerprint: fpB));
    await settle(tester);
    expect(find.text('Not connected'), findsOneWidget);
    expect(find.textContaining('1.84', findRichText: true), findsNothing);
  });

  testWidgets('the code is replaced when it expires or is used', (
    tester,
  ) async {
    await pumpApp(tester, isHost: true);
    expect(find.textContaining('token-1-'), findsOneWidget);
    expect(find.text('Expires in 5:00'), findsOneWidget);

    await tester.pump(const Duration(minutes: 4, seconds: 58));
    expect(find.text('Expires in 0:02'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(find.textContaining('token-2-'), findsOneWidget);
    expect(find.text('Expires in 5:00'), findsOneWidget);

    rust.events.add(LinkEvent.connected(peer: phone));
    await settle(tester);
    expect(find.textContaining('token-3-'), findsOneWidget);
  });

  testWidgets('forget asks first', (tester) async {
    rust.paired = [phone];
    await pumpApp(tester, isHost: true);
    await tester.tap(find.text('Forget'));
    await tester.pumpAndSettle();
    expect(find.text('Forget Pixel 9?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(rust.calls, isEmpty);

    await tester.tap(find.text('Forget'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forget').last);
    await tester.pumpAndSettle();
    expect(rust.calls, ['forget b']);
    expect(find.text('Pixel 9'), findsNothing);
  });

  testWidgets('a failed start can be retried', (tester) async {
    rust.failStart = true;
    await pumpApp(tester, isHost: true);
    expect(find.textContaining('port in use'), findsOneWidget);
    rust.failStart = false;
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(find.text('Pair a phone'), findsOneWidget);
  });
}
