import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/guard.dart';
import 'package:zero_link/src/rust/api/guard.dart';
import 'package:zero_link/src/rust/api/screen.dart';

import 'fakes.dart';
import 'screen_test.dart' show leave, mayBoth, openScreen;
import 'shell_test.dart' show FakeDriver;

void main() {
  useFakes();

  Future<void> openSettings(WidgetTester tester) async {
    await pumpApp(tester, desktop, extraDisplay: FakeDriver());
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(_switch);
  }

  testWidgets('the owner turns the service on for who controls this PC', (
    tester,
  ) async {
    rust.paired = [peer(fpA, 'phone', granted: mayBoth), peer(fpB, 'tablet')];
    await openSettings(tester);
    expect(tester.widget<SwitchListTile>(_switch).value, isFalse);

    rust.guardAgreed = false;
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing was changed'), findsOneWidget);
    expect(rust.guard.installed, isFalse);

    rust.guardAgreed = true;
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(rust.guard.devices, [fpA]);
    expect(find.text('Allowed: phone'), findsOneWidget);

    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(rust.guard.installed, isFalse);
  });

  testWidgets('a device that may control later is asked about again', (
    tester,
  ) async {
    rust.paired = [
      peer(fpA, 'phone', granted: mayBoth),
      peer(fpB, 'tablet', granted: mayBoth),
    ];
    rust.guard = GuardState(possible: true, installed: true, devices: [fpA]);
    await openSettings(tester);
    expect(find.text('Allowed: phone'), findsOneWidget);
    await tester.ensureVisible(find.text('Also allow tablet'));
    await tester.tap(find.text('Also allow tablet'));
    await tester.pumpAndSettle();
    expect(rust.guard.devices, [fpA, fpB]);
  });

  testWidgets('it stays off outside of Program Files', (tester) async {
    rust.paired = [peer(fpA, 'phone', granted: mayBoth)];
    rust.guard = const GuardState(
      possible: false,
      installed: false,
      devices: [],
    );
    await openSettings(tester);
    expect(tester.widget<SwitchListTile>(_switch).onChanged, isNull);
    expect(find.textContaining('installed in Program Files'), findsOneWidget);
  });

  testWidgets('each protected screen is agreed to by itself', (tester) async {
    await openScreen(tester);
    rust.view.add(const ViewEvent.protected(number: 1));
    await settle(tester);
    expect(rust.calls.where((c) => c.startsWith('useProtected')), isEmpty);
    await tester.tap(find.text('Use this screen'));
    await settle(tester);
    expect(rust.calls, contains('useProtected 1'));
    expect(find.textContaining('You are using a protected'), findsOneWidget);

    rust.view.add(const ViewEvent.protected(number: 0));
    await settle(tester);
    expect(find.textContaining('protected'), findsNothing);
    rust.view.add(const ViewEvent.protected(number: 2));
    await settle(tester);
    expect(find.text('Use this screen'), findsOneWidget);
    await leave(tester);
  });
}

final _switch = find.descendant(
  of: find.byType(GuardSetting),
  matching: find.byType(SwitchListTile),
);
