import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart' show TerminalView, TerminalViewState;
import 'package:zero_link/l10n/l10n.dart';
import 'package:zero_link/shortcuts.dart';
import 'package:zero_link/ssh/key_bar.dart';
import 'package:zero_link/ssh/key_pages.dart';
import 'package:zero_link/ssh/key_panel.dart';
import 'package:zero_link/ssh/keys_page.dart';
import 'package:zero_link/ssh/look_page.dart';
import 'package:zero_link/ssh/ssh.dart';
import 'package:zero_link/ssh/suggestion_strip.dart';
import 'package:zero_link/ssh/terminal.dart';
import 'package:zero_link/ssh/terminal_prefs.dart';
import 'package:zero_link/ssh/themes.dart';

import 'fakes.dart';

void main() {
  useFakes();
  late FakeSsh ssh;
  setUp(() {
    ssh = FakeSsh();
    terminalPrefs.load(dataDir.path);
  });

  File file() => File('${dataDir.path}/terminal.json');

  Future<FakeSession> openSession(WidgetTester tester, Size size) async {
    final session = ssh.open(ssh.hosts.first);
    await pumpApp(tester, size, ssh: ssh);
    await tester.tap(find.text('Servers').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('web-1').first);
    await settle(tester);
    session.print('\x1b[?2004h\$ ');
    await tester.pumpAndSettle();
    return session;
  }

  /// Types as a shell shows it.
  Future<void> echo(
    WidgetTester tester,
    FakeSession session,
    String text,
  ) async {
    LiveTerminal.of(session).type(text);
    session.print(text);
    await tester.pumpAndSettle();
  }

  group('the settings file', () {
    test('keeps looks, one per server over the one of the app', () {
      terminalPrefs
        ..setLook(null, 'size', 18.0)
        ..setLook(null, 'theme', 'Nord')
        ..setLook('1', 'theme', 'Dracula')
        ..load(dataDir.path);
      expect(terminalPrefs.look().theme, 'Nord');
      expect(terminalPrefs.look('1').theme, 'Dracula');
      expect(terminalPrefs.look('1').size, 18);
      terminalPrefs.resetLook('1');
      expect(terminalPrefs.look('1').theme, 'Nord');
    });

    test('may be broken: the defaults are used and the file is kept', () {
      file().writeAsStringSync('{"look": {"si');
      terminalPrefs.load(dataDir.path);
      expect(terminalPrefs.look().size, 14);
      expect(File('${file().path}.broken').existsSync(), isTrue);
    });

    test('may be of a later version, or hold nonsense', () {
      file().writeAsStringSync(
        jsonEncode({
          'later': [1, 2],
          'look': {'size': 900, 'height': 'tall', 'theme': 7, 'cursor': 'star'},
          'hosts': 'none',
          'themes': {
            'own-1': {'name': 'Short', 'colors': 'ffffff'},
            'own-2': 3,
          },
          'font': {'name': 'x', 'file': '../../etc/passwd'},
          'pages': [
            4,
            {
              'name': 'Mine',
              'columns': -3,
              'keys': [
                {'keys': 'ctrl+c'},
                {'keys': 'warp+9'},
                {'hologram': 'x'},
              ],
            },
          ],
          'shortcuts': {
            'copy': {'key': 'c'},
            'fly': true,
          },
        }),
      );
      terminalPrefs.load(dataDir.path);
      final look = terminalPrefs.look('1');
      expect((look.size, look.height, look.theme), (32, 1.38, likeApp));
      expect(terminalPrefs.ownThemes, isEmpty);
      expect(terminalPrefs.ownFontName, isNull);
      expect(terminalPrefs.pages!.single.keys.single.value, 'ctrl+c');
      expect(terminalPrefs.pages!.single.columns, KeyPage.minColumns);
      expect(terminalPrefs.shortcuts, defaultShortcuts);
      terminalPrefs.setSuggests(false);
      expect(jsonDecode(file().readAsStringSync())['later'], [1, 2]);
    });
  });

  test('themes: over thirty, dark and light, all with a licence', () {
    final light = themes.values.where((theme) => !theme.isDark);
    expect(themes.length, greaterThan(30));
    expect(light.length, greaterThan(10));
    final licensed = {for (final (names, _) in themeLicences) ...names};
    expect(
      licensed,
      themes.keys.toSet()
        ..removeAll([zeroDark.name, zeroBlack.name, zeroLight.name]),
    );
    for (final own in [zeroDark, zeroBlack, zeroLight]) {
      expect(own.textContrast, greaterThan(7));
      for (var i = TermColors.first + 1; i < 20; i++) {
        final seen = contrast(own.all[i], own.all[TermColors.background]);
        expect(seen, greaterThan(4.5), reason: '${own.name} $i');
      }
    }
  });

  test('every ready-made key can be read back', () {
    for (final ready in ReadyPage.values) {
      final page = readyPage(ready, ready.name);
      final back = KeyPage.read(jsonDecode(jsonEncode(page.toJson())))!;
      expect(back.keys.length, page.keys.length, reason: ready.name);
      expect(back.keys.map((k) => k.value), page.keys.map((k) => k.value));
    }
    expect(parseStrokes('ctrl++')!.single.key, '+');
    expect(parseStrokes('ctrl+shift+t')!.single.shift, isTrue);
    expect(parseStrokes('ctrl+b  c'), isNull);
    expect(parseStrokes(''), isNull);
  });

  group('keys on screen', () {
    testWidgets('send what they say', (tester) async {
      final session = await openSession(tester, phone);
      final live = LiveTerminal.of(session);
      Map<String, String> sends(Map<String, String> strokes) =>
          strokes.map((keys, _) {
            session.said.clear();
            parseStrokes(keys)!.forEach(live.stroke);
            return MapEntry(keys, session.typed);
          });
      const expected = {
        'ctrl+c': '\x03',
        'alt+f': '\x1bf',
        'alt+f4': '\x1b[1;3S',
        'shift+tab': '\x1b[Z',
        'ctrl+b c': '\x02c',
        'ctrl+b "': '\x02"',
        'esc : w enter': '\x1b:w\r',
        'esc G': '\x1bG',
        'ctrl d': '\x04',
        'ctrl+alt+x': '\x1b\x18',
      };
      expect(sends(expected), expected);
    });

    testWidgets('pages are swiped, and the panel has all of them in groups', (
      tester,
    ) async {
      ssh.snippets.add(
        const SshSnippet(id: 's1', name: 'Disk', text: 'df -h', run: true),
      );
      terminalPrefs.setPages([
        KeyPage(name: 'One', keys: const [PadKey(PadDo.keys, 'esc')]),
        KeyPage(
          name: 'Bar',
          inPanel: false,
          keys: const [PadKey(PadDo.keys, '|')],
        ),
        KeyPage(
          name: 'Two',
          grid: true,
          columns: 3,
          keys: const [
            PadKey(PadDo.run, 'git status', label: 'status'),
            PadKey(PadDo.text, 'git add '),
            PadKey(PadDo.saved, 's1'),
            PadKey(PadDo.saved, 'gone'),
            PadKey(PadDo.app, 'larger'),
          ],
        ),
      ]);
      final session = await openSession(tester, phone);
      expect(find.text('status'), findsNothing);
      await tester.drag(find.text('Esc'), const Offset(-150, 0));
      await tester.pumpAndSettle();
      expect(find.text('Esc'), findsNothing);
      expect(find.text('|'), findsOneWidget);
      await tester.tap(find.byTooltip('Show the keys'));
      await tester.pumpAndSettle();
      expect(find.text('One'), findsOneWidget);
      expect(find.text('Esc'), findsOneWidget);
      expect(find.text('|'), findsNothing, reason: 'only in the bar');
      session.said.clear();
      await tester.tap(find.text('status'));
      await tester.tap(find.text('git add'));
      expect(session.typed, 'git status\rgit add ');
      session.said.clear();
      await tester.tap(find.text('Disk'));
      await tester.pump();
      expect(session.typed, contains('df -h'));
      await tester.tap(find.text('Deleted command'));
      await tester.tap(find.byIcon(Icons.text_increase));
      expect(LiveTerminal.of(session).fontSize, 15);
    });

    testWidgets('are made, moved and taken away one by one', (tester) async {
      tester.view.physicalSize = phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          home: KeysPage(ssh: ssh),
        ),
      );
      final search = find.widgetWithText(
        TextField,
        'Search for a key, or type a character',
      );
      await tester.tap(find.text('Add a page'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Empty page'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a key'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Ctrl'));
      await tester.tap(find.text('Choose a key'));
      await tester.pumpAndSettle();
      await tester.enterText(search, 'b');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Then another key'));
      await tester.pumpAndSettle();
      await tester.enterText(search, 'pgup');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(terminalPrefs.pages!.last.keys.single.value, 'ctrl+b pageup');
      expect(find.text('Presses Ctrl+B, PgUp'), findsOneWidget);

      terminalPrefs.setPages([
        KeyPage(name: 'A', keys: const []),
        KeyPage(name: 'B', keys: const []),
      ]);
      Navigator.of(tester.element(find.text('Add a key'))).pop();
      await tester.pumpAndSettle();
      final handle = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.drag_handle).first),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await handle.moveBy(const Offset(0, 60));
      await tester.pump(const Duration(milliseconds: 200));
      await handle.moveBy(const Offset(0, 40));
      await tester.pumpAndSettle();
      await handle.up();
      await tester.pumpAndSettle();
      expect(terminalPrefs.pages!.map((p) => p.name), ['B', 'A']);
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset').last);
      await tester.pumpAndSettle();
      expect(terminalPrefs.pages, isNull);
      expect(find.text('Basic'), findsOneWidget);
    });
  });

  group('the keyboard and the panel', () {
    setUp(
      () => ssh.snippets.addAll(const [
        SshSnippet(id: 's1', name: 'Disk', text: 'df -h', run: true),
        SshSnippet(id: 's2', name: 'Go', text: 'cd /srv', run: false),
      ]),
    );

    /// Every size the terminal gets from now on.
    List<int> sizes(FakeSession session) {
      final seen = <int>[];
      final terminal = LiveTerminal.of(session).terminal;
      final tell = terminal.onResize;
      terminal.onResize = (columns, rows, w, h) {
        seen.add(rows);
        tell?.call(columns, rows, w, h);
      };
      return seen;
    }

    /// Slides as Android does it, a bit in each frame.
    Future<void> slide(WidgetTester tester, double from, double to) async {
      for (var i = 1; i <= 6; i++) {
        tester.view.viewInsets = FakeViewPadding(
          bottom: from + (to - from) * i / 6,
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
    }

    for (final (name, size) in [
      ('phone', phone),
      ('tablet', const Size(1180, 820)),
    ]) {
      testWidgets('take turns on a $name without a new size', (tester) async {
        terminalPrefs.setKeyboardHeight(300, wide: size.width > size.height);
        final session = await openSession(tester, size);
        final rows = sizes(session);
        final view = find.byType(TerminalView);
        await slide(tester, 0, 300);
        expect(rows, hasLength(1), reason: 'once, not in each frame');
        final open = tester.getRect(view);

        await tester.tap(find.byTooltip('Show the keys'));
        await slide(tester, 300, 0);
        expect(find.byType(KeyPanel), findsOneWidget);
        expect(tester.getRect(view), open);
        expect(tester.testTextInput.isVisible, isFalse);
        await tester.tapAt(open.center);
        await tester.pumpAndSettle(const Duration(milliseconds: 500));
        expect(find.byType(KeyPanel), findsOneWidget);
        session.said.clear();
        await tester.tap(
          find.descendant(
            of: find.byType(KeyPanel),
            matching: find.text('Ctrl+C'),
          ),
        );
        expect(session.typed, '\x03');
        expect(LiveTerminal.of(session).focus.hasFocus, isTrue);

        await tester.tap(find.byTooltip('Show the keyboard'));
        await tester.pump();
        expect(tester.testTextInput.isVisible, isTrue);
        await slide(tester, 0, 300);
        expect(find.byType(KeyPanel), findsNothing);
        expect(tester.getRect(view), open);
        expect(rows, hasLength(1));

        await tester.tap(find.byTooltip('Hide'));
        await slide(tester, 300, 0);
        expect(tester.getRect(view).height, greaterThan(open.height + 250));
        expect(rows, hasLength(2));
        expect(find.byTooltip('Hide'), findsNothing);
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));
    }

    testWidgets('the first keyboard is measured and remembered', (
      tester,
    ) async {
      await openSession(tester, phone);
      await slide(tester, 0, 260);
      expect(terminalPrefs.keyboardHeight(wide: false), 260);
      await tester.tap(find.byTooltip('Show the keys'));
      await slide(tester, 260, 0);
      final panel = tester.getRect(find.byType(KeyPanel));
      expect(panel.height, 260);
      expect(panel.bottom, phone.height);
    });

    testWidgets('a keyboard of its own leaves no empty place', (tester) async {
      await openSession(tester, phone);
      final view = find.byType(TerminalView);
      final tall = tester.getRect(view);
      await tester.tap(find.byTooltip('Show the keys'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show the keyboard'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(tester.getRect(view), tall);
      expect(find.byTooltip('Show the keys'), findsOneWidget);
    });

    testWidgets('a dialog does not move the terminal', (tester) async {
      final session = await openSession(tester, phone);
      await slide(tester, 0, 300);
      final rows = sizes(session);
      showDialog<void>(
        context: tester.element(find.byType(TerminalPane)),
        builder: (_) => const AlertDialog(content: TextField(autofocus: true)),
      );
      await tester.pump();
      await slide(tester, 300, 0);
      Navigator.of(tester.element(find.byType(AlertDialog))).pop();
      await tester.pump();
      await slide(tester, 0, 300);
      expect(rows, isEmpty);
      expect(LiveTerminal.of(session).focus.hasFocus, isTrue);
    });

    testWidgets('back closes the panel first', (tester) async {
      await openSession(tester, phone);
      await tester.tap(find.byTooltip('Show the keys'));
      await tester.pumpAndSettle();
      expect(find.byType(KeyPanel), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(KeyPanel), findsNothing);
      expect(find.byType(TerminalPane), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TerminalPane), findsNothing);
    });

    testWidgets('a saved command is sent with one tap', (tester) async {
      final session = await openSession(tester, phone);
      await tester.tap(find.byTooltip('Show the keys'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Commands'));
      await tester.pumpAndSettle();
      session.said.clear();
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(session.typed, contains('cd /srv'));
      expect(session.typed, isNot(contains('\r')));
      await tester.tap(find.text('Disk'));
      await tester.pumpAndSettle();
      expect(session.typed, endsWith('\r'));
      await tester.tap(find.byTooltip('Edit saved commands'));
      await tester.pumpAndSettle();
      expect(find.text('New command'), findsOneWidget);
    });
  });

  group('suggestions', () {
    testWidgets('fill in what was run before, without running it', (
      tester,
    ) async {
      final session = await openSession(tester, phone);
      for (final command in ['tmux ls', 'tmux']) {
        await echo(tester, session, command);
        LiveTerminal.of(session).type('\r');
        session.print('\r\n\$ ');
        await tester.pumpAndSettle();
      }
      expect(ssh.history.map((ran) => ran.text), ['tmux', 'tmux ls']);
      expect(ssh.history.first.place, '1');
      session.said.clear();
      await echo(tester, session, 'tmu');
      final render = tester
          .state<TerminalViewState>(find.byType(TerminalView))
          .renderTerminal;
      final line =
          render.localToGlobal(render.cursorOffset) & render.cursorSize;
      expect(
        tester.getRect(find.byType(SuggestionStrip)).overlaps(line),
        isFalse,
      );
      expect(find.byType(SuggestionStrip), findsOneWidget);
      expect(
        tester.getCenter(find.text('tmux')).dx,
        lessThan(tester.getCenter(find.text('tmux ls')).dx),
      );
      await tester.tap(find.text('tmux ls'));
      expect(session.typed, 'tmux ls');
      session.print('x ls');
      await tester.pumpAndSettle();
      expect(find.byType(SuggestionStrip), findsNothing);
    });

    testWidgets('have their own row with the keyboard, without a jump', (
      tester,
    ) async {
      ssh.history.add((text: 'make all', place: '1'));
      final session = await openSession(tester, phone);
      final view = find.byType(TerminalView);
      final tall = tester.getRect(view);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      final before = tester.getRect(view);
      expect(before.height, lessThan(tall.height - 300));
      await echo(tester, session, 'mak');
      expect(find.text('make all'), findsOneWidget);
      expect(tester.getRect(view), before);
      expect(
        tester.getRect(find.byType(SuggestionStrip)).top,
        greaterThanOrEqualTo(before.bottom),
      );
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(tester.getRect(view), tall);
      expect(find.text('make all'), findsOneWidget);
    });

    testWidgets('long press forgets one, the switch stops them', (
      tester,
    ) async {
      ssh.history.addAll([
        (text: 'make all', place: '1'),
        (text: 'make clean', place: '2'),
      ]);
      final session = await openSession(tester, phone);
      await echo(tester, session, 'mak');
      await tester.longPress(find.text('make all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forget'));
      await tester.pumpAndSettle();
      expect(ssh.history.single.text, 'make clean');
      expect(find.text('make all'), findsNothing);
      expect(find.text('make clean'), findsOneWidget);
      terminalPrefs.setSuggests(false);
      await echo(tester, session, 'e');
      expect(find.byType(SuggestionStrip), findsNothing);
      LiveTerminal.of(session).type('\r');
      session.print('\r\n\$ ');
      await tester.pump();
      expect(ssh.history, hasLength(1));
    });

    testWidgets('a key takes the first or the next one on a computer', (
      tester,
    ) async {
      ssh.history.addAll([
        (text: 'make all', place: '1'),
        (text: 'make clean', place: '1'),
      ]);
      final session = await openSession(tester, desktop);
      await echo(tester, session, 'make');
      session.said.clear();
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
      }

      await press(LogicalKeyboardKey.arrowRight);
      await press(LogicalKeyboardKey.space);
      expect(session.typed, ' clean');
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  });

  group('look', () {
    Future<void> openLook(WidgetTester tester, {String? host}) async {
      tester.view.physicalSize = desktop;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          home: LookPage(host: host, hostName: 'web-1'),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tapText(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).first);
      await tester.pumpAndSettle();
    }

    testWidgets('a copied theme is edited, warned about and reset', (
      tester,
    ) async {
      await openLook(tester);
      await tapText(tester, 'Dracula');
      expect(terminalPrefs.look().theme, 'Dracula');
      await tapText(tester, 'Duplicate and edit');
      final id = terminalPrefs.look().theme;
      expect(terminalPrefs.ownThemes[id]!.name, 'Dracula (copy)');
      expect(find.textContaining('hard to read'), findsNothing);
      await tapText(tester, 'Text');
      await tester.enterText(find.byType(TextField).last, '2a2c38');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('hard to read'), findsOneWidget);
      expect(formatHex(terminalPrefs.ownThemes[id]!.all[1]), '2a2c38');
      expect(
        tester.widget<TerminalView>(find.byType(TerminalView)).theme.foreground,
        const Color(0xFF2A2C38),
      );
      Navigator.of(tester.element(find.text('Edit theme'))).pop();
      await tester.pumpAndSettle();
      await tapText(tester, 'Reset');
      await tester.tap(find.text('Reset').last);
      await tester.pumpAndSettle();
      expect(terminalPrefs.look().theme, likeApp);
      expect(terminalPrefs.ownThemes, contains(id));
    });

    testWidgets('of one server changes only that one', (tester) async {
      final session = await openSession(tester, desktop);
      terminalPrefs
        ..setLook('1', 'theme', 'Nord')
        ..setLook('1', 'padding', 24.0);
      await tester.pumpAndSettle();
      final view = tester.widget<TerminalView>(find.byType(TerminalView));
      expect(view.theme, themes['Nord']!.theme);
      expect(view.padding, const EdgeInsets.all(24));
      expect(terminalPrefs.look('2').theme, likeApp);
      // What a server asks stays in the app's own colours.
      session.state = const SshAskTrust((host: 'a', port: 22), 'SHA256:x');
      await tester.pump();
      final box = find.ancestor(
        of: find.textContaining('SHA256:x'),
        matching: find.byType(ColoredBox),
      );
      expect(
        tester.widget<ColoredBox>(box.first).color,
        isNot(themes['Nord']!.all[TermColors.background]),
      );
    });

    test('only font files are taken, and spacing counts', () {
      final font = File('assets/fonts/SpaceMono-Regular.ttf');
      expect(TerminalPrefs.isFont(font.readAsBytesSync()), isTrue);
      expect(TerminalPrefs.isFont(Uint8List(2000)), isFalse);
      terminalPrefs.setLook(null, 'spacing', 2.0);
      final style = terminalStyle(terminalPrefs.look());
      expect(style.toTextStyle().letterSpacing, 2);
      terminalPrefs.setLook(null, 'spacing', 1.0);
      expect(terminalStyle(terminalPrefs.look()), isNot(style));
    });
  });

  group('shortcuts', () {
    testWidgets('are pressed to change them, with clashes shown', (
      tester,
    ) async {
      final session = await openSession(tester, desktop);
      await tester.tap(find.text('Zero Link').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Shortcuts'));
      await tester.tap(find.text('Shortcuts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next tab'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(find.text('Also used for: Copy'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Also used for'), findsNWidgets(2));

      terminalPrefs.setShortcut(
        AppKey.nextTab,
        const KeyCombo(LogicalKeyboardKey.f6),
      );
      Navigator.of(tester.element(find.text('Shortcuts').first)).pop();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.f6);
      await tester.pumpAndSettle();
      session.said.clear();
      expect(find.byType(TerminalPane), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f6);
      await tester.pumpAndSettle();
      expect(session.typed, '\t', reason: 'only F6 belongs to the app now');
      expect(find.byType(TerminalPane), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  });

  test('a key bar is there from the start', () {
    final l10n = lookupL10n(const Locale('en'));
    expect(keyPages(l10n).map((p) => p.name), [
      'Basic',
      'Ctrl keys',
      'Symbols',
      'F keys',
    ]);
  });
}
