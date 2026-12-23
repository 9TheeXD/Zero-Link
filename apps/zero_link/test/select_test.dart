import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart' show TerminalView, TerminalViewState;
import 'package:zero_link/l10n/l10n.dart';
import 'package:zero_link/ssh/key_pages.dart';
import 'package:zero_link/ssh/keys_page.dart';
import 'package:zero_link/ssh/snippets_page.dart';
import 'package:zero_link/ssh/terminal.dart';
import 'package:zero_link/ssh/terminal_prefs.dart';

import 'fakes.dart';

const control = LogicalKeyboardKey.controlLeft,
    shift = LogicalKeyboardKey.shiftLeft,
    alt = LogicalKeyboardKey.altLeft,
    command = LogicalKeyboardKey.metaLeft,
    left = LogicalKeyboardKey.arrowLeft,
    right = LogicalKeyboardKey.arrowRight,
    up = LogicalKeyboardKey.arrowUp;

void main() {
  useFakes();
  late FakeSsh ssh;
  String? clipboard;
  setUp(() {
    ssh = FakeSsh();
    clipboard = null;
    terminalPrefs.load(dataDir.path);
  });

  Future<(FakeSession, LiveTerminal)> open(
    WidgetTester tester,
    String output,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return call.method == 'Clipboard.getData' ? {'text': 'pasted'} : null;
      },
    );
    final session = ssh.open(ssh.hosts.first);
    await pumpApp(tester, desktop, ssh: ssh);
    await tester.tap(find.text('Servers').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('web-1').first);
    await settle(tester);
    session.print(output);
    await tester.pumpAndSettle();
    session.said.clear();
    return (session, LiveTerminal.of(session));
  }

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, [
    List<LogicalKeyboardKey> held = const [],
  ]) async {
    for (final k in held) {
      await tester.sendKeyDownEvent(k);
    }
    await tester.sendKeyEvent(key);
    for (final k in held.reversed) {
      await tester.sendKeyUpEvent(k);
    }
    await tester.pumpAndSettle();
  }

  final linux = TargetPlatformVariant.only(TargetPlatform.linux);

  testWidgets('keys select, copy and paste', (tester) async {
    final (session, live) = await open(tester, 'one\r\n\$ cp a.txt /srv');
    await press(tester, left, [shift]);
    await press(tester, left, [shift]);
    expect(live.selected, 'rv');
    await press(tester, right, [shift]);
    expect(live.selected, 'v');
    await press(tester, left, [control, shift]);
    expect(live.selected, '/srv');
    await press(tester, left, [control, shift]);
    expect(live.selected, 'a.txt /srv');
    await press(tester, LogicalKeyboardKey.home, [shift]);
    expect(live.selected, r'$ cp a.txt /srv');
    await press(tester, up, [shift]);
    expect(live.selected, 'one\n\$ cp a.txt /srv');
    expect(session.typed, isEmpty);

    await press(tester, LogicalKeyboardKey.keyC, [control]);
    expect(clipboard, 'one\n\$ cp a.txt /srv');
    expect(session.typed, isEmpty);
    await press(tester, LogicalKeyboardKey.escape);
    expect(live.selected, isNull);
    expect(session.typed, isEmpty, reason: 'Escape only let go');
    await press(tester, LogicalKeyboardKey.escape);
    await press(tester, LogicalKeyboardKey.keyC, [control]);
    expect(session.typed, '\x1b\x03');

    session.said.clear();
    await press(tester, LogicalKeyboardKey.keyA, [control]);
    expect(session.typed, '\x01', reason: 'the start of the line');
    expect(live.selected, isNull);
    await press(tester, LogicalKeyboardKey.keyA, [control, shift]);
    expect(live.selected, 'one\n\$ cp a.txt /srv');
    await press(tester, LogicalKeyboardKey.escape);
    await press(tester, left, [shift]);
    await press(tester, LogicalKeyboardKey.keyA, [control]);
    expect(live.selected, 'one\n\$ cp a.txt /srv');
    clipboard = null;
    await press(tester, LogicalKeyboardKey.keyC, [control, shift]);
    expect(clipboard, 'one\n\$ cp a.txt /srv');
    expect(live.selected, isNull);

    await press(tester, left, [shift]);
    await press(tester, LogicalKeyboardKey.insert, [control]);
    expect(clipboard, 'v');
    session.said.clear();
    await press(tester, LogicalKeyboardKey.insert, [shift]);
    await press(tester, LogicalKeyboardKey.keyV, [control, shift]);
    expect(session.typed, 'pastedpasted');
    await press(tester, left, [shift]);
    expect(live.selected, isNotNull);
    await press(tester, LogicalKeyboardKey.keyX);
    expect(live.selected, isNull, reason: 'typing goes on');
    expect(session.typed, 'pastedpastedx');
  }, variant: linux);

  testWidgets('wide and Thai letters stay whole', (tester) async {
    final (_, live) = await open(tester, 'a漢字 ที่นี่');
    await press(tester, left, [control, shift]);
    expect(live.selected, 'ที่นี่');
    for (var i = 0; i < 2; i++) {
      await press(tester, left, [shift]);
    }
    expect(live.selected, '字 ที่นี่');
    await press(tester, right, [shift]);
    expect(live.selected, ' ที่นี่');
  }, variant: linux);

  testWidgets('an editor gets its keys, and pages scroll', (tester) async {
    final (session, live) = await open(
      tester,
      [for (var i = 0; i < 200; i++) 'line $i'].join('\r\n'),
    );
    final scroll = tester
        .state<TerminalViewState>(find.byType(TerminalView))
        .scrollableState!
        .position;
    final bottom = scroll.pixels;
    await press(tester, LogicalKeyboardKey.pageUp, [shift]);
    expect(scroll.pixels, lessThan(bottom));
    expect(live.selected, isNull);
    await press(tester, left, [shift]);
    expect(scroll.pixels, bottom);
    await press(tester, LogicalKeyboardKey.pageUp, [shift]);
    expect(scroll.pixels, lessThan(bottom));
    expect('\n'.allMatches(live.selected!).length, greaterThan(10));
    await press(tester, LogicalKeyboardKey.home, [control, shift]);
    expect(scroll.pixels, 0);
    expect(live.selected, startsWith('line 0\n'));
    expect(session.typed, isEmpty);
    await press(tester, LogicalKeyboardKey.escape);

    session.print('\x1b[?1049h~');
    await tester.pumpAndSettle();
    await press(tester, left, [shift]);
    await press(tester, right, [control, shift]);
    expect(session.typed, '\x1b[1;2D\x1b[1;6C');
    expect(live.selected, isNull);
  }, variant: linux);

  testWidgets('a mouse selects, and Shift reaches further', (tester) async {
    final (session, live) = await open(
      tester,
      'alpha beta gamma\r\ndelta epsilon',
    );
    final render = tester
        .state<TerminalViewState>(find.byType(TerminalView))
        .renderTerminal;
    Offset at(int x, int y) => render.localToGlobal(
      Offset(
        (x + 0.5) * render.cellSize.width,
        (y + 0.5) * render.cellSize.height,
      ),
    );
    Future<void> click(Offset where) async {
      await tester.tapAt(where, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 50));
    }

    Future<void> shiftClick(Offset where) async {
      await tester.sendKeyDownEvent(shift);
      await click(where);
      await tester.sendKeyUpEvent(shift);
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
    }

    await click(at(6, 0));
    await click(at(6, 0));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(live.selected, 'beta');
    await shiftClick(at(4, 1));
    expect(live.selected, 'beta gamma\ndelta');
    await shiftClick(at(15, 0));
    expect(live.selected, 'beta gamma', reason: 'also back again');
    for (var i = 0; i < 3; i++) {
      await click(at(2, 1));
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(live.selected, 'delta epsilon');

    await click(at(2, 1));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(live.selected, isNull);
    await click(at(2, 0));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    await shiftClick(at(7, 0));
    expect(live.selected, 'pha be');

    // A program that wants the mouse gets it, but not with Shift.
    session.print('\x1b[?1000h\x1b[?1006h');
    await tester.pump();
    session.said.clear();
    await click(at(0, 0));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(session.typed, startsWith('\x1b[<0;1;1M'));
    session.said.clear();
    await shiftClick(at(4, 0));
    expect(session.typed, isEmpty);
    expect(live.selected, 'alpha');
  }, variant: linux);

  testWidgets('Command and Option do it on an iPad', (tester) async {
    final (session, live) = await open(tester, r'$ cp a.txt /srv');
    await press(tester, left, [alt, shift]);
    expect(live.selected, '/srv');
    await press(tester, left, [command, shift]);
    expect(live.selected, r'$ cp a.txt /srv');
    await press(tester, LogicalKeyboardKey.escape);
    await press(tester, LogicalKeyboardKey.keyA, [command]);
    await press(tester, LogicalKeyboardKey.keyC, [command]);
    expect(clipboard, r'$ cp a.txt /srv');
    expect(session.typed, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  group('Enter and Escape', () {
    Future<void> show(WidgetTester tester, Widget page) async {
      tester.view.physicalSize = desktop;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          home: Scaffold(body: page),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('save and close a command', (tester) async {
      await show(tester, SnippetsPage(ssh: ssh));
      await tester.tap(find.text('New command'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'df -h');
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(AlertDialog), findsNothing);
      expect(ssh.snippets, isEmpty);
      await tester.tap(find.text('New command'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'df -h');
      await press(tester, LogicalKeyboardKey.enter, [control]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(ssh.snippets.single.text, 'df -h');
      await tester.tap(find.text('df -h').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Disk');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(ssh.snippets.single.name, 'Disk');
      await tester.tap(find.text('Disk'));
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.enter);
      expect(find.byType(AlertDialog), findsNothing);
    }, variant: linux);

    testWidgets('save and close a key', (tester) async {
      terminalPrefs.setPages([KeyPage(name: 'A', keys: const [])]);
      await show(tester, KeysPage(ssh: ssh));
      await tester.tap(find.text('A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a key'));
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.enter);
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'no key yet');
      await tester.tap(find.text('Choose a key'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'pgup');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.enter);
      expect(find.byType(AlertDialog), findsNothing);
      expect(terminalPrefs.pages!.single.keys.single.value, 'pageup');
      await tester.tap(find.text('Add a key'));
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(AlertDialog), findsNothing);
      expect(terminalPrefs.pages!.single.keys, hasLength(1));
    }, variant: linux);
  });
}
