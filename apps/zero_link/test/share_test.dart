import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/background.dart';
import 'package:zero_link/share_widgets.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/api/share.dart';

import 'fakes.dart';

final _clipboard = noGrants.set(Permission.clipboard, true);

void _tell(
  TransferState state, {
  int id = 7,
  bool incoming = true,
  List<String> names = const ['รูป.jpg', 'notes.txt'],
  int? count,
  int done = 0,
  String detail = '',
}) => rust.share.add(
  ShareEvent.transfer(
    transfer: TransferInfo(
      id: id,
      fingerprint: fpA,
      incoming: incoming,
      names: names,
      count: count ?? names.length,
      total: BigInt.from(2000000),
      done: BigInt.from(done),
      state: state,
      detail: detail,
    ),
  ),
);

Future<AppState> _open(
  WidgetTester tester,
  Size size, {
  bool details = true,
  Grants grants = noGrants,
  bool shares = true,
  Background? background,
}) async {
  rust.paired = [
    peer(
      fpA,
      'desk',
      connected: true,
      granted: grants,
      allowed: grants,
      shares: shares,
    ),
  ];
  final state = await pumpApp(tester, size, background: background);
  if (details) {
    await tester.ensureVisible(find.text('desk').first);
    await tester.tap(find.text('desk').first);
    await tester.pumpAndSettle();
  }
  return state;
}

void _mock(
  WidgetTester tester,
  String channel,
  Future<Object?>? Function(MethodCall) handler,
) {
  final messenger = tester.binding.defaultBinaryMessenger;
  final codec = channel == 'flutter/platform'
      ? const JSONMethodCodec()
      : const StandardMethodCodec();
  messenger.setMockMethodCallHandler(MethodChannel(channel, codec), handler);
  addTearDown(
    () =>
        messenger.setMockMethodCallHandler(MethodChannel(channel, codec), null),
  );
}

void main() {
  useFakes();

  testWidgets('files are taken only after a yes', (tester) async {
    await _open(tester, desktop);
    _tell(
      TransferState.asked,
      names: [for (var i = 1; i <= 20; i++) '$i.txt'],
      count: 30,
    );
    await tester.pumpAndSettle();
    expect(find.text('desk wants to send you files'), findsOneWidget);
    expect(find.text('5.txt'), findsOneWidget);
    expect(find.text('6.txt'), findsNothing);
    expect(find.text('and 25 more'), findsOneWidget);
    expect(find.text('30 files, 2.0 MB'), findsOneWidget);
    // Not by a click beside it.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(rust.calls, isEmpty);
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(rust.calls, ['answer 7 true']);
    expect(find.byType(OfferDialog), findsNothing);

    _tell(TransferState.running, done: 900000);
    await tester.pumpAndSettle();
    expect(find.text('Receiving 45%'), findsOneWidget);
    expect(find.text('900 kB of 2.0 MB'), findsOneWidget);
    _tell(TransferState.done, done: 2000000);
    await tester.pumpAndSettle();
    expect(find.textContaining('Received from desk'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Remove รูป.jpg and 1 more from the list'));
    await tester.pumpAndSettle();
    expect(find.text('Received from desk'), findsNothing);
    expect(rust.calls, ['answer 7 true'], reason: 'nothing to cancel');
  });

  testWidgets('questions wait for each other and go when taken back', (
    tester,
  ) async {
    await _open(tester, phone, details: false);
    _tell(TransferState.asked, id: 1);
    _tell(TransferState.asked, id: 2, names: ['two']);
    await tester.pumpAndSettle();
    expect(find.byType(OfferDialog), findsOneWidget);
    await tester.tap(find.text('Refuse'));
    await tester.pumpAndSettle();
    expect(rust.calls, ['answer 1 false']);
    expect(find.text('two'), findsOneWidget);
    _tell(TransferState.refused, id: 1);
    _tell(TransferState.cancelled, id: 2);
    await tester.pumpAndSettle();
    expect(find.byType(OfferDialog), findsNothing);
    // Its owner has seen nothing worth a message.
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('sending shows how it goes and can be stopped', (tester) async {
    await _open(tester, desktop);
    expect(find.text('Send files'), findsOneWidget);
    // This computer does it by itself.
    expect(find.text('Send clipboard'), findsNothing);
    _tell(TransferState.asked, incoming: false);
    await tester.pumpAndSettle();
    expect(find.byType(OfferDialog), findsNothing);
    expect(find.textContaining('Waiting for desk'), findsOneWidget);
    _tell(TransferState.paused, incoming: false, done: 1000000);
    await tester.pumpAndSettle();
    expect(find.textContaining('The link is lost'), findsOneWidget);
    await tester.tap(find.byTooltip('Cancel รูป.jpg and 1 more'));
    await tester.pumpAndSettle();
    expect(rust.calls, ['cancel 7']);
    _tell(TransferState.cancelled, incoming: false);
    await tester.pumpAndSettle();
    expect(find.textContaining('รูป.jpg'), findsNothing);

    _tell(TransferState.asked, id: 9, incoming: false);
    _tell(TransferState.unreadable, id: 9, incoming: false, detail: '/a: gone');
    await tester.pumpAndSettle();
    expect(find.textContaining('/a: gone'), findsOneWidget);
  });

  testWidgets('says what went wrong before anything was offered', (
    tester,
  ) async {
    final state = await _open(tester, desktop);
    final l10n = Background.l10nFor('en');
    final desk = state.peers.single;
    expect(await state.sharing.send(l10n, desk, ['/a', '/b']), isNull);
    expect(rust.calls, ['send a /a,/b']);
    rust.failSend = 'Too many files at once\n1001 of 1000';
    expect(
      await state.sharing.send(l10n, desk, ['/a']),
      'Too many files. Choose up to 1000 at once.',
    );
    rust.failSend = '/a\nNo such file';
    expect(await state.sharing.send(l10n, desk, ['/a']), contains('/a'));
  });

  testWidgets('an older app is told apart', (tester) async {
    await _open(tester, phone, shares: false, grants: _clipboard);
    expect(find.textContaining('desk has an older Zero Link'), findsOneWidget);
    expect(find.text('Send files'), findsNothing);
    expect(find.text('Send clipboard'), findsNothing);
  });

  testWidgets('a phone sends its clipboard on a tap', (tester) async {
    var clip = 'สวัสดี';
    _mock(
      tester,
      'flutter/platform',
      (call) async =>
          call.method == 'Clipboard.getData' ? {'text': clip} : null,
    );
    await _open(tester, phone, grants: _clipboard);
    Future<void> send() async {
      await tester.tap(find.text('Send clipboard'));
      await tester.pumpAndSettle();
    }

    await send();
    expect(rust.calls, ['text a สวัสดี']);
    expect(find.text('Sent. Paste it on desk.'), findsOneWidget);
    clip = 'ก' * (1 << 19);
    await send();
    clip = '';
    await send();
    expect(rust.calls, hasLength(1));

    // Only while both sides agree.
    rust.events.add(
      LinkEvent.changed(
        peer: peer(fpA, 'desk', connected: true, granted: _clipboard),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Send clipboard'), findsNothing);
  });

  testWidgets('a picture is sent where there is no text', (tester) async {
    _mock(tester, 'flutter/platform', (_) async => null);
    var picture = Uint8List.fromList([1, 2]);
    final written = <Object?>[];
    _mock(tester, 'zero_link/sharing', (call) async {
      if (call.method == 'readPicture') return picture;
      if (call.method == 'writePicture') written.add(call.arguments);
      return null;
    });
    await _open(tester, phone, grants: _clipboard);
    Future<void> send() async {
      await tester.tap(find.text('Send clipboard'));
      await tester.pumpAndSettle();
    }

    await send();
    expect(rust.calls, ['picture a [1, 2]']);
    picture = Uint8List((32 << 20) + 1);
    await send();
    expect(rust.calls, hasLength(1));

    final png = Uint8List.fromList([3]);
    rust.share.add(ShareEvent.picture(fingerprint: fpA, png: png));
    await settle(tester);
    expect(written, [png]);
  });

  testWidgets('text from another device goes into the clipboard', (
    tester,
  ) async {
    Object? written;
    _mock(tester, 'flutter/platform', (call) async {
      if (call.method == 'Clipboard.setData') written = call.arguments;
      return null;
    });
    await _open(tester, phone, details: false);
    rust.share.add(ShareEvent.text(fingerprint: fpA, text: 'from desk'));
    await settle(tester);
    expect(written, {'text': 'from desk'});
  });

  testWidgets('a hidden app calls its owner', (tester) async {
    final notices = <Object?>[];
    _mock(tester, 'zero_link/background', (call) async {
      if (call.method == 'offer') notices.add((call.arguments as Map)['title']);
      return null;
    });
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await _open(tester, phone, details: false, background: Background());
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    _tell(TransferState.asked);
    await settle(tester);
    expect(notices, ['desk wants to send you files']);
    _tell(TransferState.cancelled);
    await settle(tester);
    expect(notices, ['desk wants to send you files', null]);
  });

  testWidgets('fits a small phone in Thai with doubled text', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('th')];
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _open(tester, const Size(360, 640), grants: _clipboard);
    _tell(TransferState.asked, id: 1, incoming: false, names: ['ยาว' * 60]);
    _tell(TransferState.paused, id: 2, incoming: false, done: 1);
    _tell(TransferState.asked, names: ['ยาว' * 60]);
    await tester.pumpAndSettle();
    expect(find.text('desk ต้องการส่งไฟล์ให้คุณ'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tester.tap(find.text('รับไฟล์'));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });
}
