import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/api/notices.dart';
import 'package:zero_link/tray.dart';

import 'fakes.dart';

final _may = noGrants.set(Permission.notices, true);

PeerInfo _phone({Grants allowed = noGrants, bool connected = true}) =>
    peer(fpA, 'pixel', connected: connected, allowed: allowed);

NoticeInfo _notice(
  String id,
  String title, {
  int minute = 0,
  bool canAnswer = false,
}) => NoticeInfo(
  id: id,
  app: 'Chat',
  title: title,
  text: 'text of $title',
  time: DateTime(2026, 1, 1, 9, minute).millisecondsSinceEpoch,
  icon: Uint8List(0),
  canAnswer: canAnswer,
  canDismiss: true,
  alert: true,
);

void main() {
  useFakes();
  setUp(rust.notices.clear);

  Future<void> tell(WidgetTester tester, NoticeEvent event) async {
    rust.notices[fpA]!.add(event);
    await settle(tester);
  }

  testWidgets('they are read only while the other device allows it', (
    tester,
  ) async {
    rust.paired = [_phone()];
    final state = await pumpApp(tester, desktop);
    expect(rust.notices, isEmpty);
    rust.events.add(LinkEvent.changed(peer: _phone(allowed: _may)));
    await settle(tester);
    await tell(tester, NoticeEvent.shown(notice: _notice('1', 'Ann')));
    final phone = state.peers.single;
    expect(state.notices.of(phone), hasLength(1));

    // The stream ends when the app there starts anew, and the link is still there.
    final first = rust.notices[fpA]!;
    await first.close();
    await tester.pump(const Duration(seconds: 3));
    expect(rust.notices[fpA], isNot(first));
    expect(state.notices.of(phone), isEmpty, reason: 'told again');

    await tell(tester, NoticeEvent.shown(notice: _notice('1', 'Ann')));
    rust.events.add(LinkEvent.changed(peer: _phone()));
    await settle(tester);
    expect(state.notices.of(phone), isEmpty);
    expect(rust.notices[fpA]!.hasListener, isFalse);
  });

  testWidgets('a click on one of this computer opens the list once', (
    tester,
  ) async {
    final asked = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('zero_link/tray'),
      (call) async {
        asked.add(call.method);
        return null;
      },
    );
    rust.paired = [_phone(allowed: _may)];
    await pumpApp(tester, desktop, tray: Tray());
    for (final (id, title, minute) in [('1', 'Ann', 1), ('2', 'Ben', 2)]) {
      await tell(
        tester,
        NoticeEvent.shown(notice: _notice(id, title, minute: minute)),
      );
    }
    for (var i = 0; i < 2; i++) {
      await tell(tester, const NoticeEvent.opened());
      await tester.pumpAndSettle();
    }
    expect(asked.where((method) => method == 'open'), hasLength(2));
    expect(find.text('Notifications of pixel'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Ben')).dy,
      lessThan(tester.getTopLeft(find.text('Ann')).dy),
      reason: 'the newest first',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Notifications of pixel'), findsNothing);
  });

  testWidgets('they can be answered and dismissed on a small screen', (
    tester,
  ) async {
    tester.platformDispatcher
      ..textScaleFactorTestValue = 2
      ..localesTestValue = const [Locale('th')];
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    rust.paired = [_phone(allowed: _may)];
    await pumpApp(tester, const Size(360, 640));
    await tell(
      tester,
      NoticeEvent.shown(notice: _notice('1', 'Ann', canAnswer: true)),
    );
    await tell(tester, NoticeEvent.shown(notice: _notice('gone', 'Ben')));
    await tester.ensureVisible(find.text('pixel'));
    await tester.tap(find.text('pixel'));
    await tester.pumpAndSettle();
    final button = find.byIcon(Icons.notifications_outlined);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    final answer = find.text('ตอบ');
    await tester.ensureVisible(answer);
    await tester.tap(answer);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), ' ถึงแล้ว ');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(rust.calls, contains('answer a 1 ถึงแล้ว'));

    Future<void> dismiss(String title) async {
      final close = find.descendant(
        of: find.ancestor(of: find.text(title), matching: find.byType(Card)),
        matching: find.byTooltip('ปิดที่เครื่องนั้น'),
      );
      await tester.ensureVisible(close);
      await tester.tap(close);
      await settle(tester);
    }

    await dismiss('Ann');
    expect(rust.calls, contains('dismiss a 1'));
    expect(find.byType(SnackBar), findsNothing);
    await tell(tester, const NoticeEvent.gone(id: '1'));
    expect(find.text('Ann'), findsNothing);
    await dismiss('Ben');
    await tester.pumpAndSettle();
    expect(find.textContaining('ทำไม่สำเร็จ'), findsOneWidget);
  });

  testWidgets('a phone asks before it reads them, then which apps', (
    tester,
  ) async {
    final calls = <String>[];
    var allowed = false;
    final apps = {'chat': true, 'sms': false};
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('zero_link/sharing'),
      (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'canReadNotices':
            return allowed;
          case 'isRestricted':
            return false;
          case 'noticeApps':
            return [
              for (final MapEntry(key: id, value: on) in apps.entries)
                {'id': id, 'name': 'App $id', 'on': on, 'codes': id == 'sms'},
            ];
          case 'chooseNoticeApp':
            final {'id': String id, 'on': bool on} = call.arguments as Map;
            apps[id] = on;
        }
        return null;
      },
    );
    rust.paired = [peer(fpA, 'desk', granted: _may)];
    await pumpApp(tester, phone);
    await tester.ensureVisible(find.text('desk'));
    await tester.tap(find.text('desk'));
    await tester.pumpAndSettle();
    final open = find.text("Open Android's settings");
    for (final answer in ['Cancel', 'Agree and open settings']) {
      expect(calls, isNot(contains('openNoticeSettings')));
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.textContaining('name, title, text and icon'), findsOneWidget);
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
    }
    expect(calls, contains('openNoticeSettings'));
    allowed = true;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(open, findsNothing);

    await tester.ensureVisible(find.text('Choose the apps'));
    await tester.tap(find.text('Choose the apps'));
    await tester.pumpAndSettle();
    expect(find.textContaining('one-time codes'), findsOneWidget);
    await tester.tap(find.text('App chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('App sms'));
    await tester.pumpAndSettle();
    expect(apps, {'chat': false, 'sms': true});
    expect(find.textContaining('one-time codes'), findsNothing);
  });
}
