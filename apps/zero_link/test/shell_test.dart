import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/extra_display.dart';
import 'package:zero_link/ssh/ssh.dart';

import 'fakes.dart';

void main() {
  useFakes();

  Future<void> openPalette(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [('phone', phone), ('desktop', desktop)]) {
    testWidgets('nothing about SSH shows on a $name without it', (
      tester,
    ) async {
      await pumpApp(tester, size);
      for (final title in [
        'Servers',
        'Files',
        'Saved commands',
        'Keys',
        'More',
      ]) {
        expect(find.text(title), findsNothing);
      }
      expect(find.text('Settings'), findsOneWidget);
    });
  }

  testWidgets('a phone keeps the rest behind More', (tester) async {
    await pumpApp(tester, phone, ssh: FakeSsh());
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saved commands'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Save a command you use often'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Keys'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('This device'), findsOneWidget);
  });

  testWidgets('the palette finds devices and actions by keyboard', (
    tester,
  ) async {
    rust.paired = [peer(fpA, 'desk'), peer(fpB, 'Pixel 9')];
    await pumpApp(tester, desktop);
    await openPalette(tester);
    await openPalette(tester);
    expect(find.byType(Dialog), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'pix');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Forget'), findsOneWidget);

    await openPalette(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    // The last entry checks for updates, which a test cannot reach.
    expect(find.textContaining("Couldn't check"), findsOneWidget);
  });

  testWidgets('hosts are found by group, tag, text or address', (tester) async {
    final ssh = FakeSsh();
    await pumpApp(tester, desktop, ssh: ssh);
    await tester.tap(find.text('Servers'));
    await tester.pumpAndSettle();
    expect(find.text('web-1'), findsOneWidget);
    expect(find.text('pg-main'), findsNothing);

    await tester.tap(find.textContaining('Production'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Databases'));
    await tester.pumpAndSettle();
    expect(find.text('pg-main'), findsOneWidget);
    expect(find.text('web-1'), findsNothing);

    await tester.tap(find.widgetWithText(FilterChip, 'backup'));
    await tester.pumpAndSettle();
    expect(find.text('เครื่องสำรองข้อมูล'), findsOneWidget);
    expect(find.text('pg-main'), findsNothing);
    await tester.tap(find.widgetWithText(FilterChip, 'backup'));

    await tester.enterText(find.byType(TextField), '10.20');
    await tester.pumpAndSettle();
    expect(find.text('pg-main'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'ssh root@10.0.0.9 -p 2200');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
    await tester.pumpAndSettle();
    expect(ssh.sessions.single.title, 'root@10.0.0.9:2200');
    await tester.tap(find.byTooltip('Close root@10.0.0.9:2200'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Close'));
    await tester.pumpAndSettle();
    expect(ssh.sessions, isEmpty);
    expect(find.text('web-1'), findsNothing);
    expect(find.text('pg-main'), findsOneWidget);
  });

  testWidgets('language and theme are remembered', (tester) async {
    await pumpApp(tester, desktop);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ไทย'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('มืด'));
    await tester.pumpAndSettle();
    final state = await pumpApp(tester, phone);
    expect((state.language, state.theme), ('th', 'dark'));
    final context = tester.element(find.byType(NavigationBar));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(find.text('อุปกรณ์'), findsWidgets);
  });

  test('ssh targets', () {
    String? read(String text) {
      final target = parseSshTarget(text);
      return target == null
          ? null
          : '${target.user} ${target.address.host} ${target.address.port}';
    }

    expect(read('ssh root@example.com'), 'root example.com 22');
    expect(read('  root@10.0.0.2:2200 '), 'root 10.0.0.2 2200');
    expect(read('ssh -p 2200 root@10.0.0.2'), 'root 10.0.0.2 2200');
    expect(read('ssh root@10.0.0.2 -p2200'), 'root 10.0.0.2 2200');
    expect(read('ssh myserver'), 'null myserver 22');
    expect(read('ssh root@[fd00::2]:80'), 'root fd00::2 80');
    for (final no in [
      '',
      'ssh',
      'web',
      'ssh -p',
      'ssh -p x a@b',
      'a@b:0',
      'a@b:70000',
      'a@b c',
      '-oProxyCommand=x@b',
      'ssh a@-oProxyCommand=x',
    ]) {
      expect(read(no), isNull, reason: no);
    }
  });

  testWidgets('a PC gets as many extra displays as its owner adds', (
    tester,
  ) async {
    final driver = FakeDriver();
    await pumpApp(tester, desktop, extraDisplay: driver);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    Future<void> press(String tooltip) async {
      await tester.ensureVisible(find.byTooltip(tooltip));
      await tester.tap(find.byTooltip(tooltip));
      await tester.pumpAndSettle();
    }

    expect(find.textContaining('SignPath'), findsOneWidget);
    await press('Remove the last one');
    expect(find.text('None on'), findsOneWidget);
    await press('Add a display');
    expect(find.textContaining('was not installed'), findsOneWidget);

    driver.brings = 2;
    await press('Add a display');
    expect(find.text('1 display on'), findsOneWidget);
    expect(find.textContaining('SignPath'), findsNothing);
    await press('Add a display');
    expect((rust.ownExtrasOn, driver.asked), (2, 2));
    // The driver is asked for more only when all are on. It brings them back under other names, so
    // it has to know which are not the owner's.
    rust.lentExtras = [r'\\.\DISPLAY3'];
    await press('Add a display');
    expect(driver.lent, [r'\\.\DISPLAY3']);
    expect(find.text('3 displays on'), findsOneWidget);
    expect(driver.asked, 3);
    await press('Remove the last one');
    expect(find.text('2 displays on'), findsOneWidget);

    driver.brings = 0;
    await press('Add a display');
    await press('Add a display');
    await press('Add a display');
    expect(find.text('4 displays on'), findsOneWidget);
    expect(find.textContaining('no more displays'), findsOneWidget);
  });
}

class FakeDriver extends ExtraDisplayDriver {
  /// How many displays it adds. None is as when its owner does not agree.
  int brings = 0;
  int asked = 0;
  List<String> lent = [];

  @override
  Future<void> install({List<String> lent = const []}) async {
    asked++;
    this.lent = lent;
    rust.ownExtras += brings;
  }
}
