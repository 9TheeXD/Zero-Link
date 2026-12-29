import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart' show TerminalView;
import 'package:zero_link/l10n/l10n.dart';
import 'package:zero_link/ssh/session_page.dart';
import 'package:zero_link/ssh/session_state.dart';
import 'package:zero_link/ssh/ssh.dart';
import 'package:zero_link/ssh/terminal.dart';

import 'fakes.dart';

void main() {
  useFakes();
  late FakeSsh ssh;
  setUp(() => ssh = FakeSsh());

  Future<void> openHosts(WidgetTester tester, Size size) async {
    await pumpApp(tester, size, ssh: ssh);
    await tester.tap(find.text('Servers').first);
    await tester.pumpAndSettle();
  }

  /// Opens hosts by name and puts the last one in front.
  Future<List<FakeSession>> openSessions(
    WidgetTester tester,
    Size size,
    List<String> names,
  ) async {
    final sessions = [
      for (final name in names)
        ssh.open(ssh.hosts.firstWhere((h) => h.name == name)),
    ];
    await openHosts(tester, size);
    await tester.ensureVisible(find.text(names.last).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(names.last).first);
    await settle(tester);
    return sessions;
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  group('addresses', () {
    test('with and without a port', () {
      expect(parseSshAddress('web.example.com'), (
        host: 'web.example.com',
        port: 22,
      ));
      expect(parseSshAddress('10.0.0.5:2222'), (host: '10.0.0.5', port: 2222));
      expect(parseSshAddress('fd00::9'), (host: 'fd00::9', port: 22));
      expect(parseSshAddress('[fd00::9]:2200'), (host: 'fd00::9', port: 2200));
      for (final bad in ['', 'host:0', 'host:99999', 'host:x', '-oProxy=x']) {
        expect(parseSshAddress(bad), isNull, reason: bad);
      }
    });

    test('settings come from the nearest group that has them', () {
      final host = ssh.hosts.firstWhere((h) => h.name == 'pg-main');
      expect(ssh.userOf(host), 'deploy');
      ssh.groups[1] = const SshGroup(
        id: 'db',
        name: 'Databases',
        parent: 'prod',
        settings: SshSettings(user: 'dba'),
      );
      expect(ssh.userOf(host), 'dba');
    });
  });

  test('every sentence a session can end with is translated', () {
    final source = File('../../crates/core-ssh/src/messages.rs');
    final sentences = RegExp(r'pub const (\w+): &str =\s*"(.+)";')
        .allMatches(source.readAsStringSync());
    expect(sentences.length, greaterThan(15));
    final l10n = lookupL10n(const Locale('en'));
    const elsewhere = {
      // Asked, not reported.
      'UNKNOWN_HOST', 'HOST_CHANGED',
      // Commands, which have no screen yet.
      'TOO_MUCH_OUTPUT',
    };
    for (final match in sentences) {
      if (elsewhere.contains(match[1])) continue;
      final shown = explainSshFailure(l10n, '${match[2]}\ndetails');
      expect(shown, isNot(l10n.linkFailed(match[2]!)), reason: match[1]);
    }
  });

  group('host editor', () {
    testWidgets('saves a new host and connects', (tester) async {
      await openHosts(tester, phone);
      await tester.tap(find.text('New server'));
      await tester.pumpAndSettle();
      final save = find.text('Save and connect');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.textContaining('Type an address like'), findsOneWidget);

      await tester.enterText(field('Address'), 'nas.lan:2200');
      await tester.enterText(field('User name'), 'me');
      await tester.enterText(field('Password'), 'hunter2');
      await tester.enterText(field('Tags'), 'home, , files');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await settle(tester);

      final host = ssh.host('new')!;
      expect(host.name, 'nas.lan');
      expect(host.addresses, [(host: 'nas.lan', port: 2200)]);
      expect(host.settings.user, 'me');
      expect(host.tags, ['home', 'files']);
      expect(ssh.passwords['nas.lan'], 'hunter2');
      expect(ssh.sessions.single.title, 'nas.lan');
      expect(find.byType(TerminalPane), findsOneWidget);
    });

    testWidgets('never shows a saved password, and keeps it', (tester) async {
      await openHosts(tester, desktop);
      final edited = ssh.hosts.firstWhere((h) => h.settings.hasPassword);
      ssh.hosts.removeWhere((h) => h != edited);
      ssh.groups.clear();
      ssh.notifyListeners();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit ${edited.name}'));
      await tester.pumpAndSettle();
      expect(find.text('Saved. Type to replace it.'), findsOneWidget);
      expect(
        tester.widget<TextField>(field('Password')).controller!.text,
        isEmpty,
      );
      final save = find.widgetWithText(FilledButton, 'Save');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(ssh.passwords, {edited.name: null});
      expect(ssh.hosts.single.settings.hasPassword, isTrue);
      expect(find.text('Edit server'), findsNothing);
    });

    testWidgets('asks before typed changes are lost', (tester) async {
      await openHosts(tester, phone);
      await tester.tap(find.text('New server'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Address'), 'nas.lan');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('nas.lan'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(field('Address'), findsNothing);
      expect(ssh.passwords, isEmpty);
    });

    testWidgets('asks before another section replaces it', (tester) async {
      await openHosts(tester, desktop);
      await tester.tap(find.text('New server'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Address'), 'nas.lan');
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('nas.lan'), findsOneWidget);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(field('Address'), findsNothing);
    });

    testWidgets('a failed save keeps the form', (tester) async {
      ssh.failSave = true;
      await openHosts(tester, desktop);
      await tester.tap(find.text('New server'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Address'), 'nas.lan');
      final save = find.widgetWithText(FilledButton, 'Save');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't save"), findsOneWidget);
      expect(find.text('nas.lan'), findsOneWidget);
    });
  });

  group('the on-screen keyboard', () {
    const empty = '  ';
    TextEditingValue value(String text, {bool composing = false}) =>
        TextEditingValue(
          text: '$empty$text',
          selection: TextSelection.collapsed(offset: 2 + text.length),
          composing: composing
              ? TextRange(start: 2, end: 2 + text.length)
              : TextRange.empty,
        );

    Future<(FakeSession, void Function(String, {bool composing}))> open(
      WidgetTester tester,
    ) async {
      final [session] = await openSessions(tester, phone, ['web-1']);
      session.print('\$ ');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TerminalView));
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      session.said.clear();
      return (
        session,
        (String text, {bool composing = false}) => tester.testTextInput
            .updateEditingValue(value(text, composing: composing)),
      );
    }

    testWidgets('one Enter comes after the text it was still composing', (
      tester,
    ) async {
      final (session, type) = await open(tester);
      type('l', composing: true);
      type('ls', composing: true);
      await tester.testTextInput.receiveAction(TextInputAction.newline);
      // Android finishes the word in the same breath, but tells of Enter first.
      type('ls');
      await tester.pumpAndSettle();
      expect(session.typed, 'ls\r');
      type('lsp');
      type('lspw');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(session.typed, 'ls\rpw\r');
    });

    testWidgets('Enter comes once in every way a keyboard sends it', (
      tester,
    ) async {
      final (session, type) = await open(tester);
      type('ls', composing: true);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      type('ls');
      await tester.pumpAndSettle();
      expect(session.typed, 'ls\r');
      session.said.clear();
      type('lsid\n');
      await tester.pumpAndSettle();
      expect(session.typed, 'id\r');
      session.said.clear();
      await tester.testTextInput.receiveAction(TextInputAction.newline);
      expect(session.typed, '\r');
    });

    testWidgets('Enter comes once from iOS, which tells of it twice', (
      tester,
    ) async {
      final (session, type) = await open(tester);
      Future<void> enter(String text) async {
        await tester.testTextInput.receiveAction(TextInputAction.newline);
        type(text);
        await tester.pumpAndSettle();
      }

      type('ls');
      await enter('ls\n');
      expect(session.typed, 'ls\r');
      await enter('ls\n\n');
      expect(session.typed, 'ls\r\r');
      type('ls\n\nid');
      await enter('ls\n\nid\n');
      expect(session.typed, 'ls\r\rid\r');
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('Tab from the key bar comes after the word', (tester) async {
      final (session, type) = await open(tester);
      type('cd Do', composing: true);
      await tester.tap(find.text('Tab'));
      type('cd Dot', composing: true);
      expect(session.typed, 'cd Do\tt');
    });

    testWidgets('deletes and corrects letter by letter', (tester) async {
      final (session, type) = await open(tester);
      type('sl', composing: true);
      type('ls ');
      expect(session.typed, 'sl\x7f\x7fls ');
      session.said.clear();
      type('ls. ');
      expect(session.typed, ' ', reason: 'two spaces are two spaces');
      session.said.clear();
      type('ls');
      expect(session.typed, '\x7f\x7f');
      session.said.clear();
      for (var i = 0; i < 2; i++) {
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(text: ' '),
        );
        type('');
      }
      expect(session.typed, '\x7f' * 3, reason: 'two letters, one before them');
      session.said.clear();
      type('ที่', composing: true);
      type('ที่นี่');
      await tester.testTextInput.receiveAction(TextInputAction.newline);
      expect(session.typed, 'ที่นี่\r');
    });

    testWidgets('several lines of its clipboard ask first', (tester) async {
      final (session, type) = await open(tester);
      type('cd /\nrm x');
      await tester.pumpAndSettle();
      expect(session.typed, isEmpty);
      expect(find.text('Paste 2 lines?'), findsOneWidget);
    });
  });

  group('terminal', () {
    testWidgets('held keys apply to what comes next', (tester) async {
      final [session] = await openSessions(tester, phone, ['web-1']);
      final terminal = LiveTerminal.of(session).terminal;
      session.print('\$ ');
      await tester.pump();
      await tester.tap(find.text('Ctrl'));
      terminal.textInput('c');
      terminal.textInput('c');
      expect(session.typed, '\x03c');

      session.said.clear();
      await tester.tap(find.text('Ctrl'));
      await tester.pump();
      await tester.tap(find.text('Ctrl'));
      terminal.textInput('a');
      terminal.textInput('d');
      await tester.pump();
      await tester.tap(find.text('Ctrl'));
      await tester.tap(find.text('Alt'));
      terminal.textInput('b');
      await tester.tap(find.text('Esc'));
      expect(session.typed, '\x01\x04\x1bb\x1b');

      session.said.clear();
      await tester.pump();
      await tester.tap(find.text('Ctrl'));
      terminal.textInput('แ');
      terminal.textInput('แ');
      expect(session.typed, '\x03แ', reason: 'a Thai Ctrl+C');
    });

    testWidgets('several pasted lines ask first', (tester) async {
      var clipboard = 'one line';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.getData' ? {'text': clipboard} : null,
      );
      final [session] = await openSessions(tester, desktop, ['web-1']);
      Future<void> paste() async {
        final pane = tester.element(find.byType(TerminalPane));
        pasteInto(pane, LiveTerminal.of(session));
        await tester.pumpAndSettle();
      }

      await paste();
      expect(session.typed, 'one line');
      session.said.clear();
      clipboard = 'cd /\nrm -rf x\x1b\n';
      await paste();
      expect(find.text('Paste 2 lines?'), findsOneWidget);
      expect(session.typed, isEmpty);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(session.typed, isEmpty);
      await paste();
      await tester.tap(find.widgetWithText(FilledButton, 'Paste'));
      await tester.pumpAndSettle();
      expect(session.typed, contains('rm -rf x'));
      expect(session.typed, isNot(contains('\x1b')));
    });

    testWidgets('a server cannot replace the clipboard', (tester) async {
      final written = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') written.add(call);
          return null;
        },
      );
      final [session] = await openSessions(tester, phone, ['web-1']);
      session.print('\x1b]52;c;cm0gLXJmIH4=\x07done');
      await settle(tester);
      expect(
        LiveTerminal.of(session).terminal.buffer.getText(),
        contains('done'),
      );
      expect(written, isEmpty);
    });

    testWidgets('a drop keeps the output and says how it goes', (tester) async {
      final [session] = await openSessions(tester, desktop, ['web-1']);
      session.print('hello');
      session.state = SshReconnecting(
        3,
        DateTime.now().add(const Duration(seconds: 30)),
      );
      await tester.pump();
      expect(
        find.textContaining(RegExp(r'Reconnecting, try 3, in \d+ s')),
        findsOneWidget,
      );
      expect(find.byType(TerminalView), findsOneWidget);
      await tester.tap(find.text('Try now'));
      expect(session.said, ['retry']);

      session.state = const SshConnected();
      session.resumed(SshResume.none);
      await tester.pump();
      expect(find.text('Try now'), findsNothing);
      final screen = LiveTerminal.of(session).terminal.buffer.getText();
      expect(screen, contains('hello'));
      expect(screen, contains('Programs that were running have ended'));
    });

    testWidgets('a changed key is refused unless replaced on purpose', (
      tester,
    ) async {
      final [session] = await openSessions(tester, desktop, ['web-1']);
      session.print('hello');
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      session.state = const SshAskTrust(
        (host: '10.0.0.5', port: 22),
        'SHA256:new',
        known: 'SHA256:old',
      );
      await tester.pumpAndSettle();
      expect(find.text('SHA256:old'), findsOneWidget);
      expect(find.text('SHA256:new'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(session.said, ['trust false']);
      await tester.tap(find.text('Replace the key and connect'));
      expect(session.said.last, 'trust true');
      session.state = const SshConnected();
      await tester.pumpAndSettle();
      expect(LiveTerminal.of(session).focus.hasFocus, isTrue);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('a double tap is Tab, a held drag is arrows', (tester) async {
      final [session] = await openSessions(tester, phone, ['web-1']);
      session.print('\$ ');
      await tester.pump();
      final at = tester.getCenter(find.byType(TerminalView));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 500));
      expect(session.typed, '\t');

      session.said.clear();
      final finger = await tester.startGesture(at);
      await tester.pump(const Duration(milliseconds: 700));
      await finger.moveBy(const Offset(0, -45));
      await finger.up();
      await tester.pumpAndSettle();
      expect(session.said, isNotEmpty);
      expect(session.said.toSet(), {'\x1b[A'});
      expect(find.text('Copy'), findsNothing);
    });
  });

  group('tabs', () {
    testWidgets('the one in front is in view on a phone', (tester) async {
      final names = [for (final host in ssh.hosts) host.name];
      await openSessions(tester, phone, names);
      final tab = find.byWidgetPredicate(
        (widget) => widget is SessionTab && widget.selected,
      );
      await tester.pump();
      expect(tester.widget<SessionTab>(tab).sessions.single.title, names.last);
      expect(tester.getCenter(tab).dx, inInclusiveRange(0, phone.width));
    });

    testWidgets('split, close one, close all', (tester) async {
      await openSessions(tester, desktop, ['web-1', 'build-win']);
      expect(find.byType(TerminalPane), findsOneWidget);
      await tester.tap(find.byTooltip('Split the view'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(PopupMenuItem<SshSession Function()>, 'web-1'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TerminalPane), findsNWidgets(2));
      expect(find.text('build-win, web-1'), findsOneWidget);
      await tester.tap(find.byTooltip('Close web-1').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep open'));
      await tester.pumpAndSettle();
      expect(ssh.sessions, hasLength(2));
      await tester.tap(find.byTooltip('Close web-1').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Close'));
      await tester.pumpAndSettle();
      expect(ssh.sessions.single.title, 'build-win');
      expect(find.byType(TerminalPane), findsOneWidget);
      // Nothing left to lose in one that ended.
      ssh.sessions.single.state = const SshEnded(code: 0);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close build-win').first);
      await tester.pumpAndSettle();
      expect(find.byType(TerminalPane), findsNothing);
      expect(find.text('New server'), findsOneWidget);
    });

    testWidgets('the app\'s own keys never reach the shell', (tester) async {
      final [_, session] = await openSessions(tester, desktop, [
        'web-1',
        'build-win',
      ]);
      session.print('\$ ');
      await tester.pumpAndSettle();
      Future<void> press(
        List<LogicalKeyboardKey> held,
        LogicalKeyboardKey key,
      ) async {
        for (final k in held) {
          await tester.sendKeyDownEvent(k);
        }
        await tester.sendKeyEvent(key);
        for (final k in held) {
          await tester.sendKeyUpEvent(k);
        }
        await tester.pumpAndSettle();
      }

      const control = LogicalKeyboardKey.controlLeft;
      await press([control], LogicalKeyboardKey.keyK);
      expect(session.typed, '\x0b');
      expect(find.byType(Dialog), findsNothing);
      session.said.clear();
      await press([
        control,
        LogicalKeyboardKey.shiftLeft,
      ], LogicalKeyboardKey.keyK);
      expect(find.byType(Dialog), findsOneWidget);
      expect(session.typed, isEmpty);
      await press([], LogicalKeyboardKey.escape);
      await press([
        control,
        LogicalKeyboardKey.shiftLeft,
      ], LogicalKeyboardKey.tab);
      expect(session.typed, isEmpty);
      expect(
        tester.widget<TerminalPane>(find.byType(TerminalPane)).session.title,
        'web-1',
      );
    });
  });
}
