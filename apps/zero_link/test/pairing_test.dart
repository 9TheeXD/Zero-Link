import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/l10n/l10n.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/widgets.dart';

import 'fakes.dart';

void main() {
  useFakes();
  final uri = 'zerolink://pair?h=192.168.1.20&p=53124&f=$fpA&t=x&n=desk';
  final address = find.widgetWithText(TextField, 'Address (IP:port)');
  final digits = find.widgetWithText(TextField, 'Six digits');

  testWidgets('a link from outside pairs only after a question', (
    tester,
  ) async {
    await pumpApp(tester, phone);
    Future<void> open(String link) async {
      await tester.binding.handlePushRoute(link);
      await tester.pumpAndSettle();
    }

    await open(uri);
    expect(find.text('Pair with desk?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(rust.calls, isEmpty);

    rust.pairError = 'This code expired.';
    await open(uri);
    await tester.tap(find.widgetWithText(FilledButton, 'Pair'));
    await tester.pumpAndSettle();
    expect(find.textContaining('This code expired.'), findsOneWidget);
    rust.pairError = null;
    await tester.tap(find.widgetWithText(FilledButton, 'Pair'));
    await tester.pumpAndSettle();
    expect(rust.calls, ['pair $uri', 'pair $uri']);
    expect(find.text('Pair with desk?'), findsNothing);
  });

  test('pairing links are told from others', () {
    const page = 'https://zerolink.yumistack.net/pair/';
    expect(isPairingLink('$page?openExternalBrowser=1#h=1&n=a%20b'), isTrue);
    expect(pairingLinkName('$page?openExternalBrowser=1#h=1&n=a%20b'), 'a b');
    expect(pairingLinkName('zerolink://pair?n=%E0'), '');
    expect(
      isPairingLink('https://9theexd.github.io/Zero-Link/pair/#h=1'),
      isTrue,
    );
    expect(isPairingLink(page), isFalse);
    expect(isPairingLink('https://example.com/pair/#h=1'), isFalse);
  });

  group('showing the code', () {
    testWidgets('it is replaced when it expires or is used, not on a connect', (
      tester,
    ) async {
      await pumpApp(tester, desktop);
      expect(find.text('123 456'), findsOneWidget);
      expect(find.text('Expires in 5:00'), findsOneWidget);

      await tester.pump(const Duration(minutes: 4, seconds: 58));
      expect(find.text('Expires in 0:02'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(find.text('223 456'), findsOneWidget);
      expect(find.text('Expires in 5:00'), findsOneWidget);

      rust.events.add(LinkEvent.connected(peer: peer(fpB, 'Pixel 9')));
      await settle(tester);
      expect(find.text('223 456'), findsOneWidget);

      rust.events.add(const LinkEvent.codeUsed());
      await settle(tester);
      expect(find.text('323 456'), findsOneWidget);
    });

    testWidgets('it is made while time moves, as real clocks do', (
      tester,
    ) async {
      var reads = 0;
      final state = AppState(
        isMobile: false,
        now: () => DateTime(2026).add(Duration(microseconds: reads++)),
      );
      addTearDown(state.dispose);
      await state.start();
      state.showCode();
      await settle(tester);
      expect(rust.codes, 1);
      state.hideCode();
    });

    testWidgets('locked digits stay off until the user asks for new ones', (
      tester,
    ) async {
      await pumpApp(tester, desktop);
      rust.locked = true;
      rust.events.add(const LinkEvent.codeLocked());
      await settle(tester);
      expect(find.text('123 456'), findsNothing);
      expect(find.textContaining('The digits are off'), findsOneWidget);
      expect(find.bySemanticsLabel('Pairing QR code'), findsOneWidget);

      await tester.pump(const Duration(minutes: 5));
      await settle(tester);
      expect(rust.codes, 2);
      expect(find.textContaining('The digits are off'), findsOneWidget);

      await tester.tap(find.text('New code'));
      await settle(tester);
      expect(find.text('323 456'), findsOneWidget);
    });

    testWidgets('a phone makes one only while it is on screen', (tester) async {
      await pumpApp(tester, phone);
      expect(rust.codes, 0);
      await tester.tap(find.text('Show code'));
      await tester.pumpAndSettle();
      expect(find.text('123 456'), findsOneWidget);
      expect(find.textContaining('only while it is open'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 11));
      expect(rust.codes, 1);
      await tester.tap(find.text('Show code'));
      await tester.pumpAndSettle();
      expect(find.text('223 456'), findsOneWidget);
    });
  });

  group('typing the digits', () {
    for (final (name, size) in [('phone', phone), ('desktop', desktop)]) {
      testWidgets('of a nearby device, on a $name', (tester) async {
        await pumpApp(tester, size);
        size == phone ? bonsoir.appear('Mini', fpA) : nearby(fpA, 'Mini');
        await settle(tester);
        await tester.tap(find.text('Pair').first);
        await tester.pumpAndSettle();
        expect(find.text('Type the six digits shown on Mini'), findsOneWidget);
        expect(address, findsNothing);
        expect(tester.testTextInput.hasAnyClients, isTrue);

        rust.pairError = 'The digits are wrong';
        await tester.enterText(digits, '000 000');
        await tester.pumpAndSettle();
        expect(find.textContaining('Those digits are wrong'), findsOneWidget);

        rust.pairError = null;
        await tester.enterText(digits, '123 456');
        await tester.pumpAndSettle();
        final at = size == phone ? '192.168.1.20:53124' : '192.168.1.30:60871';
        expect(rust.calls, ['digits $at 000000', 'digits $at 123456']);
        expect(find.text('Connected'), findsOneWidget);
        expect(find.textContaining('Type the six digits'), findsNothing);
      });
    }

    testWidgets('at an address, which survives wrong digits', (tester) async {
      await pumpApp(tester, desktop);
      await tester.tap(find.text('Enter code'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not listed? Enter its address'));
      await tester.pumpAndSettle();

      await tester.enterText(address, 'https://example.com');
      await tester.enterText(digits, '123456');
      await tester.pumpAndSettle();
      expect(find.textContaining('Type an address like'), findsOneWidget);
      await tester.enterText(address, '192.168.1.9');
      await tester.tap(find.text('Pair'));
      await tester.pumpAndSettle();
      expect(find.textContaining('The port is missing'), findsOneWidget);
      expect(rust.calls, isEmpty);

      rust.pairError = 'Too many wrong digits';
      await tester.enterText(address, ' 192.168.1.9:50000 ');
      await tester.enterText(digits, '12345');
      expect(rust.calls, isEmpty);
      await tester.enterText(digits, '123456');
      await tester.pumpAndSettle();
      expect(rust.calls, ['digits 192.168.1.9:50000 123456']);
      expect(find.textContaining('Too many wrong tries'), findsOneWidget);
      expect(find.text(' 192.168.1.9:50000 '), findsOneWidget);

      rust.pairError =
          'No answer from the other device\nTried 192.168.1.9:50000';
      await tester.enterText(digits, '654321');
      await tester.pumpAndSettle();
      expect(find.textContaining('No answer from'), findsOneWidget);
      expect(find.textContaining('its firewall allows'), findsOneWidget);
      expect(find.text('Tried 192.168.1.9:50000'), findsOneWidget);
    });
  });

  group('scanning', () {
    testWidgets('pairs once and ignores other codes', (tester) async {
      await pumpApp(tester, phone);
      await tester.tap(find.text('Scan code'));
      await tester.pumpAndSettle();
      camera.see('https://example.com');
      await settle(tester);
      expect(find.text("That isn't a Zero Link code."), findsOneWidget);

      camera.see(uri, frames: 3);
      await tester.pumpAndSettle();
      expect(rust.calls, ['pair $uri']);
      expect(find.text('desk'), findsOneWidget);
      expect(find.text('Connected'), findsOneWidget);
    });

    testWidgets('a used code explains itself and can be tried again', (
      tester,
    ) async {
      rust.pairError = 'This code was already used or has expired';
      await pumpApp(tester, phone);
      await tester.tap(find.text('Scan code'));
      await tester.pumpAndSettle();
      camera.see(uri);
      await settle(tester);
      expect(find.text("Couldn't pair"), findsOneWidget);
      expect(find.textContaining('already used or has expired'), findsOne);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Point the camera'), findsOneWidget);
    });

    testWidgets('leads to the digits when the camera is denied', (
      tester,
    ) async {
      camera.error = const MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      );
      await pumpApp(tester, phone);
      await tester.tap(find.text('Scan code'));
      await tester.pumpAndSettle();
      expect(find.text('Camera access is off'), findsOneWidget);
      bonsoir.appear('Mini', fpB);
      await tester.tap(find.text('Enter the six digits instead'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pair'));
      await tester.pumpAndSettle();
      expect(digits, findsOneWidget);
    });
  });

  test('every sentence of core-net is translated', () {
    final source = File('../../crates/core-net/src/messages.rs');
    final sentences = RegExp(r'pub const (\w+): &str =\s*"(.+)";')
        .allMatches(source.readAsStringSync());
    expect(sentences.length, greaterThan(20));
    final l10n = lookupL10n(const Locale('en'));
    // Bugs of ours, not something a user can act on.
    const internal = {'BAD_FINGERPRINT', 'NOT_HOSTING'};
    for (final match in sentences) {
      if (internal.contains(match[1])) continue;
      final shown = explainFailure(l10n, '${match[2]}\ndetails');
      expect(shown, isNot(l10n.linkFailed(match[2]!)), reason: match[1]);
    }
  });

  test('addresses', () {
    for (final good in ['10.0.0.2:49160', '[fd00::2]:80']) {
      expect(isAddress(good), isTrue, reason: good);
    }
    for (final bad in [
      '',
      'desk:80',
      '10.0.0.2',
      'fd00::2',
      '10.0.0.2:0',
      '10.0.0.2:99999',
      '10.0.0',
    ]) {
      expect(isAddress(bad), isFalse, reason: bad);
    }
  });
}
