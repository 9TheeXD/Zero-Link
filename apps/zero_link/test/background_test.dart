import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/background.dart';
import 'package:zero_link/src/rust/api/link.dart';

import 'fakes.dart';
import 'screen_test.dart' show mayBoth;

const _channel = MethodChannel('zero_link/background');
late int _asked;

/// What the notification says, or null while there is none.
String? _notice;

Future<AppState> _open(WidgetTester tester) async {
  _asked = 0;
  _notice = null;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (
    call,
  ) async {
    if (call.method == 'ask') {
      _asked++;
    } else {
      final said = call.arguments as Map;
      _notice = said['stay'] == true ? said['title'] as String : null;
    }
    return null;
  });
  rust.paired = [peer(fpA, 'desk')];
  return pumpApp(tester, phone, background: Background());
}

void _link() => rust.events.add(
  LinkEvent.connected(peer: peer(fpA, 'desk', connected: true)),
);

void _unlink({required bool lost}) =>
    rust.events.add(LinkEvent.disconnected(fingerprint: fpA, lost: lost));

void _hide(WidgetTester tester) => tester.binding
  ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
  ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);

void _show(WidgetTester tester) => tester.binding
  ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
  ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

void main() {
  useFakes();

  testWidgets('a link goes on while the app is hidden', (tester) async {
    await _open(tester);
    expect(_notice, isNull);
    _link();
    await settle(tester);
    expect((_asked, _notice), (1, 'Linked to desk'));
    rust.calls.clear();

    _hide(tester);
    rust.viewers.add([fpA]);
    await settle(tester);
    expect(_notice, 'desk sees this screen');
    expect(bonsoir.advertised, isNotNull);
    rust.events.add(
      LinkEvent.changed(
        peer: peer(fpA, 'desk', connected: true, granted: mayBoth),
      ),
    );
    await settle(tester);
    expect(_notice, 'desk sees this screen and may control it');
    rust.viewers.add([]);

    _show(tester);
    rust.events.add(LinkEvent.rtt(fingerprint: fpA, micros: 900));
    await tester.pump(const Duration(seconds: 5));
    expect(rust.calls, isEmpty, reason: 'nothing was suspended');
    expect(_notice, 'Linked to desk');

    _link();
    await settle(tester);
    expect(_asked, 1);
  });

  testWidgets('a link that got suspended all the same is made anew', (
    tester,
  ) async {
    await _open(tester);
    _link();
    _hide(tester);
    await settle(tester);
    rust.calls.clear();
    _show(tester);
    await tester.pump(const Duration(seconds: 5));
    expect(rust.calls, ['disconnect a', 'connect a ', 'stopHost']);
  });

  testWidgets('a lost link is looked for, but not forever', (tester) async {
    await _open(tester);
    _link();
    await settle(tester);
    _hide(tester);
    rust.calls.clear();
    rust.failConnect = true;
    _unlink(lost: true);
    await settle(tester);
    expect(_notice, 'Looking for desk');
    await tester.pump(const Duration(seconds: 25));
    expect(rust.calls, ['connect a ', 'connect a ']);
    expect(bonsoir.advertised, isNotNull);

    rust.failConnect = false;
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(_notice, 'Linked to desk');
    rust.calls.clear();
    await tester.pump(AppState.searchTime * 2);
    expect(rust.calls, isEmpty);

    rust.failConnect = true;
    _unlink(lost: true);
    await settle(tester);
    await tester.pump(AppState.searchTime);
    await settle(tester);
    expect(_notice, isNull);
    expect(bonsoir.advertised, isNull);
    rust.calls.clear();
    await tester.pump(const Duration(minutes: 1));
    expect(rust.calls, isEmpty);
  });

  testWidgets('a link that was ended stays ended', (tester) async {
    await _open(tester);
    _link();
    await settle(tester);
    _hide(tester);
    rust.calls.clear();
    _unlink(lost: false);
    await settle(tester);
    expect(_notice, isNull);
    expect(bonsoir.advertised, isNull);
    await tester.pump(const Duration(minutes: 1));
    expect(rust.calls, isEmpty);
  });

  testWidgets('the notification ends the links', (tester) async {
    await _open(tester);
    _link();
    await settle(tester);
    _hide(tester);
    rust.calls.clear();
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(const MethodCall('disconnect')),
      null,
    );
    await settle(tester);
    expect(rust.calls, ['disconnect a']);
    expect(_notice, isNull);
  });

  testWidgets('without the setting nothing goes on', (tester) async {
    final state = await _open(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final setting = find.textContaining('a silent notification says so');
    await tester.ensureVisible(setting);
    await tester.tap(setting);
    await settle(tester);
    expect(state.stayConnected, isFalse);
    _link();
    await settle(tester);
    expect((_asked, _notice), (0, null));
    _hide(tester);
    await settle(tester);
    expect(bonsoir.advertised, isNull);
  });
}
