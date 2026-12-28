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
    Future<void> press(Finder what) async {
      await tester.ensureVisible(what);
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    final add = find.text('Add a display');
    final remove = find.byTooltip('Remove this display');
    expect(find.textContaining('SignPath'), findsOneWidget);
    expect(remove, findsNothing);
    await press(add);
    expect(find.textContaining('was not installed'), findsOneWidget);

    driver.agrees = true;
    await press(add);
    expect(find.text('2048 × 1536'), findsOneWidget);
    expect(find.textContaining('SignPath'), findsNothing);
    await press(add);
    await press(add);
    expect(rust.ownExtrasOn, [1, 2, 3]);
    expect(rust.ownExtras, 3, reason: 'none to spare');
    // Whichever its owner wants, not only the last one.
    await press(remove.at(1));
    expect(rust.ownExtrasOn, [1, 3]);
    expect(rust.ownExtras, 2, reason: 'the driver has it no more');
    expect(find.text('Zero Link 3'), findsOneWidget);

    driver.agrees = false;
    await press(add);
    expect(rust.ownExtrasOn, [1, 3]);
    expect(find.textContaining('no more displays'), findsOneWidget);
    // Without its owner's yes it is only off, and the page says so.
    final spare = find.text('Take them out');
    expect(spare, findsNothing);
    await press(remove.first);
    expect(rust.ownExtrasOn, [3]);
    expect(rust.ownExtras, 2);
    driver.agrees = true;
    await press(spare);
    expect(rust.ownExtras, 1);
    expect(spare, findsNothing);
    expect(find.text('Add the sizes of tablets'), findsNothing);
  });

  testWidgets('a driver of somebody else gets the sizes of tablets', (
    tester,
  ) async {
    final driver = FakeDriver();
    rust
      ..ownExtras = 1
      ..lacksSizes = true;
    await pumpApp(tester, desktop, extraDisplay: driver);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final sizes = find.text('Add the sizes of tablets');
    await tester.ensureVisible(sizes);
    rust.lacksSizes = false;
    await tester.tap(sizes);
    await tester.pumpAndSettle();
    expect(driver.asked, 1);
    expect(sizes, findsNothing);
  });

  testWidgets('Linux needs no driver, but a desktop that can', (tester) async {
    rust.ownExtras = 16;
    await pumpApp(tester, desktop);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add a display'));
    await tester.tap(find.text('Add a display'));
    await tester.pumpAndSettle();
    expect(rust.ownExtrasOn, [1]);
    await tester.pumpWidget(const SizedBox());

    rust.extrasUnsupported = true;
    await pumpApp(tester, desktop);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('cannot add displays'), findsOneWidget);
    expect(find.text('Add a display'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}

class FakeDriver extends ExtraDisplayDriver {
  /// Whether its owner says yes to Windows.
  bool agrees = false;
  int asked = 0;

  @override
  Future<void> fit({bool add = false}) async {
    asked++;
    if (!agrees) return;
    rust
      ..extraDriver = true
      ..ownExtras = rust.ownExtrasOn.length + (add ? 1 : 0);
  }
}
