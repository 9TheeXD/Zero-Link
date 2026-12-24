import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/cards.dart';
import 'package:zero_link/src/rust/api/link.dart';

import 'fakes.dart';

void main() {
  useFakes();

  testWidgets('events update the paired list', (tester) async {
    await pumpApp(tester, desktop);
    expect(find.textContaining('No paired devices yet'), findsOneWidget);
    expect(find.text('192.168.1.20:51734'), findsWidgets);

    final pixel = peer(fpB, 'Pixel 9', connected: true, dialable: false);
    rust.events.add(LinkEvent.connected(peer: pixel));
    await settle(tester);
    expect(find.text('Pixel 9'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);

    rust.events.add(LinkEvent.rtt(fingerprint: fpB, micros: 1840));
    await settle(tester);
    expect(find.text('1.84 ms'), findsOneWidget);

    rust.events.add(LinkEvent.disconnected(fingerprint: fpB, lost: false));
    await settle(tester);
    expect(find.text('Not connected'), findsOneWidget);
    expect(find.text('Connect'), findsNothing);
    expect(find.text('1.84 ms'), findsNothing);
    await tester.tap(find.text('Pixel 9'));
    await tester.pump();
    expect(find.textContaining('connects to this one'), findsOneWidget);
  });

  testWidgets('this device takes a new name and keeps it', (tester) async {
    await pumpApp(tester, desktop);
    Future<void> rename(String name) async {
      await tester.tap(find.byTooltip('Name this device'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, name);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    Future<void> restart() async {
      rust.events = StreamController();
      await pumpApp(tester, desktop);
    }

    final system = rust.startedAs!;
    expect(find.text(system), findsOneWidget);
    await rename('  ไอแพดของฉัน ');
    expect(rust.calls, ['rename ไอแพดของฉัน']);
    expect(find.text('ไอแพดของฉัน'), findsOneWidget);
    await restart();
    expect(rust.startedAs, 'ไอแพดของฉัน');

    rust.calls.clear();
    await rename(' ');
    expect(rust.calls, ['rename $system']);
    await restart();
    expect(rust.startedAs, system);
  });

  test('an iPad has a name, however new it is', () {
    expect(iosName("Ann's iPad", 'iPad', 'iPad Air'), "Ann's iPad");
    expect(iosName('iPad', 'iPad', 'iPad Air'), 'iPad Air');
    expect(iosName('iPad', 'iPad', 'Unknown device'), 'iPad');
  });

  testWidgets('a tile shows what kind of device it is', (tester) async {
    rust.paired = [
      peer(fpA, 'desk', kind: DeviceKind.computer),
      peer('c' * 64, 'old'),
    ];
    await pumpApp(tester, phone);
    nearby(fpB, 'Pixel 9');
    await settle(tester);
    IconData icon(String name) => tester
        .widget<IconTile>(
          find.descendant(
            of: find.ancestor(
              of: find.text(name),
              matching: find.byType(EntityCard),
            ),
            matching: find.byType(IconTile),
          ),
        )
        .icon;
    expect(icon('desk'), Icons.computer);
    expect(icon('Pixel 9'), Icons.smartphone);
    expect(icon('old'), Icons.devices);
  });

  testWidgets('a link that outlived the UI shows as connected', (tester) async {
    rust.paired = [peer(fpA, 'desk', connected: true)];
    await pumpApp(tester, phone);
    expect(find.text('Connected'), findsOneWidget);
  });

  Future<void> openDesk(WidgetTester tester) async {
    await tester.ensureVisible(find.text('desk').first);
    await tester.tap(find.text('desk').first);
    await tester.pumpAndSettle();
  }

  Future<void> closeDesk(WidgetTester tester) async {
    final close = find.byTooltip('Close');
    close.evaluate().isEmpty
        ? await tester.pageBack()
        : await tester.tap(close);
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [('phone', phone), ('desktop', desktop)]) {
    void appear(String name, String fingerprint) => size == phone
        ? bonsoir.appear(name, fingerprint)
        : nearby(fingerprint, name);
    void vanish(String name, String fingerprint) => size == phone
        ? bonsoir.vanish(name)
        : rust.events.add(LinkEvent.nearbyGone(fingerprint: fingerprint));

    testWidgets('on a $name, only dialable peers connect, once', (
      tester,
    ) async {
      rust.paired = [peer(fpA, 'desk'), peer(fpB, 'Pixel 9', dialable: false)];
      rust.failConnect = true;
      await pumpApp(tester, size);
      expect(find.text('Not connected'), findsNWidgets(2));

      appear('stranger', 'c' * 64);
      appear('Pixel 9', fpB);
      appear('desk', fpA);
      appear('desk', fpA);
      await settle(tester);
      appear('desk', fpA);
      await settle(tester);
      expect(rust.calls.length, 1);
      expect(rust.calls.single, startsWith('connect a '));
      expect(find.text('stranger'), findsOneWidget);
      expect(find.text("Couldn't connect"), findsOneWidget);
      await openDesk(tester);
      expect(find.textContaining('No answer from the other'), findsOneWidget);
      await closeDesk(tester);

      rust.failConnect = false;
      vanish('desk', fpA);
      appear('desk', fpA);
      await settle(tester);
      expect(rust.calls.length, 2);
      expect(find.text('Connected'), findsOneWidget);
    });

    testWidgets('on a $name, a manual disconnect holds', (tester) async {
      rust.paired = [peer(fpA, 'desk')];
      await pumpApp(tester, size);
      appear('desk', fpA);
      await settle(tester);
      await openDesk(tester);
      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      await closeDesk(tester);
      vanish('desk', fpA);
      appear('desk', fpA);
      await settle(tester);
      expect(find.text('Nearby, not connected'), findsOneWidget);
      expect(rust.calls.length, 2);

      await tester.tap(find.text('Connect'));
      await settle(tester);
      expect(find.text('Connected'), findsOneWidget);
    });
  }

  testWidgets('a device that forgot this one can be paired again', (
    tester,
  ) async {
    rust.paired = [peer(fpA, 'desk')];
    final state = await pumpApp(tester, phone);
    bonsoir.appear('desk', fpA);
    await settle(tester);
    expect(state.joinable, isEmpty);
    state.peers.single.connectError =
        'The other device no longer knows this one';
    expect(state.joinable, hasLength(1));
  });

  testWidgets('junk and our own service are not listed', (tester) async {
    await pumpApp(tester, phone);
    bonsoir.appear('evil', '../../etc');
    bonsoir.appear('evil', fpA.toUpperCase());
    bonsoir.appear('me', fpOwn);
    await settle(tester);
    expect(find.text('evil'), findsNothing);
    expect(find.text('me'), findsNothing);
  });

  testWidgets('a phone advertises itself while on screen', (tester) async {
    await pumpApp(tester, phone);
    expect(bonsoir.advertised?.port, 51734);
    expect(bonsoir.advertised?.attributes['fp'], fpOwn);
    hideAndShow(tester, whileHidden: () => expect(bonsoir.advertised, isNull));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(bonsoir.advertised?.port, 40022);
  });

  testWidgets('back on screen, a quiet phone listens afresh and reconnects', (
    tester,
  ) async {
    rust.paired = [peer(fpA, 'desk', connected: true)];
    await pumpApp(tester, phone);
    hideAndShow(tester);
    await settle(tester);
    bonsoir.appear('desk', fpA);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(rust.calls, [
      'disconnect a',
      'connect a 192.168.1.20:53124',
      'stopHost',
    ]);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('back on screen, a live incoming link is left alone', (
    tester,
  ) async {
    rust.paired = [peer(fpB, 'iPad', connected: true)];
    await pumpApp(tester, phone);
    hideAndShow(tester);
    await settle(tester);
    rust.events.add(LinkEvent.rtt(fingerprint: fpB, micros: 5200));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(rust.calls, isEmpty);
  });

  testWidgets('permissions start off and are turned on one by one', (
    tester,
  ) async {
    rust.paired = [peer(fpA, 'desk', connected: true)];
    await pumpApp(tester, const Size(1280, 1100));
    await openDesk(tester);
    final switches = find.byType(Switch);
    expect(switches, findsNWidgets(Permission.values.length));
    expect(tester.widgetList<Switch>(switches).every((s) => !s.value), isTrue);
    expect(find.textContaining('has not turned on anything'), findsOneWidget);

    await tester.tap(find.text('See this screen'));
    await tester.ensureVisible(find.text('Use files'));
    await tester.tap(find.text('Use files'));
    await settle(tester);
    expect(rust.calls, ['grant a view', 'grant a view,files']);

    rust.events.add(
      LinkEvent.changed(
        peer: peer(
          fpA,
          'desk',
          connected: true,
          allowed: noGrants.set(Permission.terminal, true),
        ),
      ),
    );
    await settle(tester);
    expect(find.text('desk lets this device: open a terminal'), findsOne);
    expect(tester.widgetList<Switch>(switches).any((s) => s.value), isFalse);

    rust.failSave = true;
    await tester.ensureVisible(find.text('Open a terminal'));
    await tester.tap(find.text('Open a terminal'));
    await settle(tester);
    expect(find.textContaining("couldn't be saved"), findsOneWidget);
    expect(
      tester.widgetList<Switch>(switches).where((s) => s.value),
      hasLength(1),
    );
  });

  testWidgets('forget asks first', (tester) async {
    rust.paired = [peer(fpB, 'Pixel 9')];
    await pumpApp(tester, desktop);
    await tester.tap(find.text('Pixel 9'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Forget'));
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
    await pumpApp(tester, desktop);
    expect(find.textContaining('port in use'), findsOneWidget);
    rust.failStart = false;
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(find.text('This device'), findsOneWidget);
  });

  testWidgets('fits a 360px phone in Thai with doubled text', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('th')];
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    rust.paired = [peer(fpA, 'desk')];
    await pumpApp(tester, const Size(360, 640));
    bonsoir.appear('desk', fpA);
    bonsoir.appear('iPad ห้องนั่งเล่น', fpB);
    await settle(tester);
    rust.events.add(LinkEvent.rtt(fingerprint: fpA, micros: 128400));
    await tester.pump();
    expect(find.text('เชื่อมต่อแล้ว'), findsOneWidget);
    await tester.tap(find.text('แสดงรหัส'));
    await tester.pumpAndSettle();
    expect(find.text('123 456'), findsOneWidget);
  });
}
