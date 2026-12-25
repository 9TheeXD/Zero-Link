import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/share_widgets.dart';
import 'package:zero_link/src/rust/api/share.dart';
import 'package:zero_link/ssh/ssh.dart';
import 'package:zero_link/ssh/terminal.dart';
import 'package:zero_link/widgets.dart';

import 'fakes.dart';

/// Enter and Esc, for whoever has typed something and leaves the mouse alone.
void main() {
  useFakes();
  late FakeSsh ssh;
  setUp(() {
    ssh = FakeSsh();
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
  });
  tearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> open(
    WidgetTester tester,
    String section, [
    Size size = desktop,
  ]) async {
    await pumpApp(tester, size, ssh: ssh);
    await tester.tap(find.text(section).first);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    LogicalKeyboardKey? held,
  }) async {
    if (held != null) await tester.sendKeyDownEvent(held);
    await tester.sendKeyEvent(key);
    if (held != null) await tester.sendKeyUpEvent(held);
    await tester.pumpAndSettle();
  }

  const enter = LogicalKeyboardKey.enter;
  const esc = LogicalKeyboardKey.escape;
  const tab = LogicalKeyboardKey.tab;

  /// Enter in a field, which reaches the app as the action the field asked for.
  Future<void> enterIn(WidgetTester tester) async {
    final asked = tester.testTextInput.setClientArgs!['inputAction'] as String;
    await tester.testTextInput.receiveAction(
      TextInputAction.values.firstWhere((a) => '$a' == asked),
    );
    await tester.pumpAndSettle();
  }

  String? typingIn(WidgetTester tester) => tester
      .widgetList<TextField>(find.byType(TextField))
      .where(
        (f) => tester
            .state<EditableTextState>(
              find.descendant(
                of: find.byWidget(f),
                matching: find.byType(EditableText),
              ),
            )
            .widget
            .focusNode
            .hasFocus,
      )
      .firstOrNull
      ?.decoration
      ?.labelText;

  testWidgets('Esc leaves a page from inside of it, after what is open there', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PanelPage(
                  title: 'Page',
                  child: Column(
                    children: [
                      const TextField(),
                      Choice(
                        label: 'Menu',
                        value: 1,
                        options: const {1: 'one', 2: 'two'},
                        onChanged: (_) {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    final page = find.text('Page');
    await tap(tester, find.text('open'));
    await tap(tester, find.byType(TextField).first);
    await press(tester, esc);
    expect(page, findsNothing);

    await tap(tester, find.text('open'));
    await tap(tester, find.text('one'));
    expect(find.text('two').hitTestable(), findsOneWidget);
    await press(tester, esc);
    expect(find.text('two').hitTestable(), findsNothing);
    expect(page, findsOneWidget);
    await press(tester, esc);
    expect(page, findsNothing);
  });

  group('the editor of a server', () {
    testWidgets('goes from field to field, and Enter in the last connects', (
      tester,
    ) async {
      await open(tester, 'Servers');
      await tap(tester, find.text('New server'));
      // Not the button for one more address, which comes next by Tab.
      final seen = [typingIn(tester)];
      tester.testTextInput.enterText('nas.lan');
      for (var i = 0; i < 4; i++) {
        await enterIn(tester);
        seen.add(typingIn(tester));
      }
      expect(seen, [
        'Address',
        'Name (optional)',
        'User name',
        'Password',
        'Tags',
      ]);
      expect(ssh.sessions, isEmpty);
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await settle(tester);
      expect(ssh.host('new')!.name, 'nas.lan');
      expect(ssh.sessions.single.title, 'nas.lan');
    });

    testWidgets('has a field of lines, where Ctrl+Enter saves', (tester) async {
      await open(tester, 'Servers');
      await tap(tester, find.text('New group'));
      await tester.enterText(field('Name'), 'Office');
      await tap(tester, find.text('More settings'));
      final lines = field('Environment variables');
      await tap(tester, lines);
      await tester.enterText(lines, 'A=1');
      await press(tester, enter);
      expect(ssh.groups.any((g) => g.name == 'Office'), isFalse);
      await press(tester, enter, held: LogicalKeyboardKey.controlLeft);
      expect(ssh.groups.last.settings.variables, {'A': '1'});
      expect(lines, findsNothing);
    });

    for (final (name, size, beside) in [
      ('the list', desktop, find.byTooltip('Edit pg-main')),
      ('its cross', desktop, find.byTooltip('Close')),
      ('Back', phone, find.byType(BackButton)),
    ]) {
      testWidgets('lets Tab out to $name', (tester) async {
        ssh.groups.clear();
        await open(tester, 'Servers', size);
        await tap(tester, find.byTooltip('Edit web-1'));
        bool reached() {
          final at = FocusManager.instance.primaryFocus!.context!;
          final buttons = beside.evaluate();
          var found = false;
          at.visitAncestorElements((e) => !(found = buttons.contains(e)));
          return found;
        }

        for (var i = 0; i < 80 && !reached(); i++) {
          await press(tester, tab);
        }
        expect(reached(), isTrue);
      });
    }

    for (final size in [desktop, phone]) {
      testWidgets('asks on Esc before typed text is lost, at $size', (
        tester,
      ) async {
        await open(tester, 'Servers', size);
        await tap(tester, find.byTooltip('Edit web-1'));
        // Nothing has been touched yet.
        await press(tester, esc);
        expect(field('Address'), findsNothing);

        await tap(tester, find.byTooltip('Edit web-1'));
        await tester.enterText(field('Address'), 'typed.lan');
        await press(tester, esc);
        expect(find.text('Discard your changes?'), findsOneWidget);
        await press(tester, enter);
        expect(find.text('typed.lan'), findsOneWidget);

        await press(tester, esc);
        await press(tester, tab);
        await press(tester, enter);
        expect(field('Address'), findsNothing);
        expect(ssh.hosts.first.addresses.single.host, 'web-1.example.com');
      });
    }
  });

  testWidgets('Enter takes the colour that was typed', (tester) async {
    await open(tester, 'Settings');
    await tap(tester, find.text('Terminal look'));
    await tap(tester, find.text('Duplicate and edit'));
    await tap(tester, find.text('Background'));
    expect(typingIn(tester), 'Colour code');
    await tester.enterText(find.byType(TextField).last, '12345');
    await enterIn(tester);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '123456');
    await enterIn(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('#123456'), findsOneWidget);
  });

  testWidgets('a dialog that a click beside it leaves open closes with Esc', (
    tester,
  ) async {
    await open(tester, 'Port forwarding');
    await tap(tester, find.text('New forward'));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await press(tester, esc);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Enter saves a forward from its last field', (tester) async {
    await open(tester, 'Port forwarding');
    await tap(tester, find.text('New forward'));
    await tap(tester, find.text('Choose…'));
    // Esc belongs to the open list first.
    await press(tester, esc);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tap(tester, find.text('Choose…'));
    await tap(tester, find.text('web-1').last);
    await tap(tester, field('Leads to'));
    await tester.enterText(field('Leads to'), 'localhost:5432');
    await enterIn(tester);
    expect(typingIn(tester), 'Port on this device (optional)');
    await enterIn(tester);
    expect(typingIn(tester), 'Name (optional)');
    await enterIn(tester);
    expect(ssh.forwards.single.to, (host: 'localhost', port: 5432));
  });

  testWidgets('a pasted key takes new lines, and Ctrl+Enter imports it', (
    tester,
  ) async {
    await open(tester, 'Keys');
    await tap(tester, find.text('Import a key'));
    await tap(tester, field('Name'));
    await tester.enterText(field('Name'), 'old');
    await enterIn(tester);
    expect(typingIn(tester), 'Private key text');
    await tester.enterText(field('Private key text'), 'PEM');
    await press(tester, enter);
    expect(ssh.keys, hasLength(1));
    await press(tester, enter, held: LogicalKeyboardKey.controlLeft);
    expect(ssh.keys.last.name, 'old');
    // What it shows next has only Close to press.
    expect(find.text(ssh.keys.last.publicLine), findsOneWidget);
    await press(tester, enter);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Enter alone deletes nothing, Tab and Enter do', (tester) async {
    await open(tester, 'Keys');
    await tap(tester, find.text('laptop'));
    await tap(tester, find.text('Delete'));
    await press(tester, enter);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(ssh.keys, hasLength(1));
    await tap(tester, find.text('Delete'));
    await press(tester, esc);
    expect(ssh.keys, hasLength(1));
    await tap(tester, find.text('Delete'));
    await press(tester, tab);
    await press(tester, enter);
    expect(ssh.keys, isEmpty);
  });

  testWidgets('files are neither taken by Enter nor by Esc', (tester) async {
    rust.paired = [peer(fpA, 'desk')];
    await pumpApp(tester, desktop, ssh: ssh);
    for (final (id, keys, said) in [
      (7, [enter], false),
      (8, [esc], false),
      (9, [tab, enter], true),
    ]) {
      rust.calls.clear();
      rust.share.add(
        ShareEvent.transfer(
          transfer: TransferInfo(
            id: id,
            fingerprint: fpA,
            incoming: true,
            names: const ['a.txt'],
            count: 1,
            total: BigInt.one,
            done: BigInt.zero,
            state: TransferState.asked,
            detail: '',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(OfferDialog), findsOneWidget);
      for (final key in keys) {
        await press(tester, key);
      }
      expect(rust.calls, ['answer $id $said']);
    }
  });

  testWidgets('a link from outside does not pair by Enter', (tester) async {
    await pumpApp(tester, desktop, ssh: ssh);
    await tester.binding.handlePushRoute(
      'zerolink://pair?h=192.168.1.20&p=53124&f=$fpA&t=x&n=desk',
    );
    await tester.pumpAndSettle();
    expect(find.text('Pair with desk?'), findsOneWidget);
    await press(tester, enter);
    expect(find.text('Pair with desk?'), findsNothing);
    expect(rust.calls.where((c) => c.startsWith('pair')), isEmpty);
  });

  group('the questions of a server', () {
    Future<FakeSession> ask(WidgetTester tester, SshState state) async {
      await open(tester, 'Servers');
      await tester.tap(find.text('web-1').first);
      await settle(tester);
      final session = ssh.sessions.single..state = state;
      await tester.pumpAndSettle();
      return session;
    }

    const trust = SshAskTrust((host: '10.0.0.5', port: 22), 'SHA256:x');
    const login = SshAskLogin([(text: 'Password', visible: false)]);

    testWidgets('a new key is not trusted by Enter', (tester) async {
      final session = await ask(tester, trust);
      final yes = tester.getCenter(find.text('Trust and connect'));
      expect(yes.dx, lessThan(tester.getCenter(find.text('Cancel')).dx));
      await press(tester, enter);
      expect(session.said, ['trust false']);
      await press(tester, tab, held: LogicalKeyboardKey.shiftLeft);
      await press(tester, enter);
      expect(session.said.last, 'trust true');
    });

    testWidgets('it says that a password was wrong', (tester) async {
      const wrong =
          'The server did not accept that password or answer. Try again.';
      final session = await ask(tester, login);
      expect(find.text(wrong), findsNothing);
      session.state = SshAskLogin(login.questions, wrong: true);
      await tester.pumpAndSettle();
      expect(find.text(wrong), findsOneWidget);
    });

    for (final (name, state, said) in [
      ('a key', trust, 'trust false'),
      ('a login', login, 'answer null'),
    ]) {
      testWidgets('Esc turns down $name', (tester) async {
        final session = await ask(tester, state);
        await press(tester, esc);
        expect(session.said, [said]);
      });
    }

    testWidgets('Esc gives up while it connects, Enter does not', (
      tester,
    ) async {
      await open(tester, 'Servers');
      await tester.tap(find.text('web-1').first);
      ssh.sessions.single.state = const SshConnecting((host: 'a', port: 22));
      await settle(tester);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.sendKeyEvent(enter);
      await settle(tester);
      expect(ssh.sessions, hasLength(1));
      await tester.sendKeyEvent(esc);
      await settle(tester);
      expect(ssh.sessions, isEmpty);
    });

    testWidgets('Enter tries a failed one again', (tester) async {
      final session = await ask(tester, const SshEnded(error: 'x'));
      await press(tester, enter);
      expect(session.said, ['retry']);
    });

    testWidgets('Esc in a terminal goes to the shell', (tester) async {
      final session = await ask(tester, const SshConnected());
      session.print('\$ ');
      await tester.pumpAndSettle();
      await press(tester, esc);
      expect(session.typed, '\x1b');
      expect(ssh.sessions, hasLength(1));
    });

    testWidgets('one beside a terminal leaves the keys to that terminal', (
      tester,
    ) async {
      final session = await ask(tester, const SshConnected());
      session.print('\$ ');
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Split the view'));
      await tap(tester, find.text('New session on web-1'));
      final beside = ssh.sessions.last;
      LiveTerminal.of(session).focus.requestFocus();
      await tester.pump();
      beside.state = trust;
      await tester.pumpAndSettle();
      expect(find.text('Trust and connect'), findsOneWidget);
      await press(tester, enter);
      await press(tester, esc);
      expect(session.typed, '\r\x1b');
      expect(beside.said, isEmpty);
    });
  });

  testWidgets('Esc goes back from a page', (tester) async {
    ssh.knownHosts.add((
      address: (host: '10.20.0.4', port: 2222),
      fingerprint: 'SHA256:known',
    ));
    await open(tester, 'Settings');
    await tap(tester, find.text('Show trusted servers'));
    expect(find.byType(PanelPage), findsOneWidget);
    // The question on top of it goes first.
    await tap(tester, find.byTooltip('Forget 10.20.0.4:2222?'));
    await press(tester, esc);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(PanelPage), findsOneWidget);
    await press(tester, esc);
    expect(find.byType(PanelPage), findsNothing);
    expect(ssh.knownHosts, hasLength(1));
  });

  testWidgets('Esc closes the panel beside the devices, after the palette', (
    tester,
  ) async {
    await pumpApp(tester, desktop, ssh: ssh);
    final close = find.byTooltip('Close');
    expect(close, findsOneWidget);
    await press(
      tester,
      LogicalKeyboardKey.keyK,
      held: LogicalKeyboardKey.controlLeft,
    );
    expect(find.byType(Dialog), findsOneWidget);
    await press(tester, esc);
    expect(find.byType(Dialog), findsNothing);
    expect(close, findsOneWidget);
    await press(tester, esc);
    expect(close, findsNothing);
  });
}
