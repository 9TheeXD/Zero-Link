import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/screen/view_page.dart';
import 'package:zero_link/ssh/terminal_prefs.dart';
import 'package:zero_link/ssh/themes.dart';
import 'package:zero_link/theme.dart';

import 'fakes.dart';
import 'screen_test.dart' show mayBoth;

void main() {
  useFakes();

  test('every text can be read on every layer, and layers are told apart', () {
    for (final theme in [lightTheme, darkTheme, blackTheme]) {
      final colors = theme.colorScheme;
      final layers = [
        colors.surface,
        colors.surfaceContainerLow,
        colors.surfaceContainer,
        colors.surfaceContainerHigh,
        colors.surfaceContainerHighest,
      ];
      expect(layers.toSet(), hasLength(5));
      for (final layer in layers) {
        for (final text in [
          colors.onSurface,
          colors.onSurfaceVariant,
          colors.primary,
          colors.error,
        ]) {
          expect(
            contrast(text, layer),
            greaterThanOrEqualTo(4.5),
            reason: '${colors.brightness} $text on $layer',
          );
        }
      }
    }
    final black = blackTheme.colorScheme;
    expect(black.surface, const Color(0xFF000000));
    final steps = [
      black.surface,
      black.surfaceContainerLow,
      black.surfaceContainer,
      black.surfaceContainerHigh,
      black.surfaceContainerHighest,
    ];
    for (var i = 1; i < steps.length; i++) {
      expect(contrast(steps[i], steps[i - 1]), greaterThan(1.07));
    }
  });

  testWidgets('black goes for terminals and viewed screens, too', (
    tester,
  ) async {
    rust.paired = [peer(fpA, 'desk', connected: true, allowed: mayBoth)];
    var state = await pumpApp(tester, const Size(360, 740));
    state.setLanguage('th');
    state.setTheme('black');
    await tester.pumpAndSettle();
    ColorScheme colors() =>
        Theme.of(tester.element(find.byType(NavigationBar))).colorScheme;
    expect(colors().isBlack, isTrue);
    expect(terminalPrefs.colors(likeApp, colors()), zeroBlack);

    ViewPage.open(
      tester.element(find.byType(NavigationBar)),
      state,
      state.peers.single,
    );
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    final page = tester.element(
      find.descendant(
        of: find.byType(ViewPage),
        matching: find.byType(Scaffold),
      ),
    );
    expect(Theme.of(page).scaffoldBackgroundColor, const Color(0xFF000000));

    state.setTheme('dark');
    expect(terminalPrefs.colors(likeApp, darkTheme.colorScheme), zeroDark);
  });

  testWidgets('black is chosen and remembered, also with large Thai text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final state = await pumpApp(tester, const Size(360, 740));
    state.setLanguage('th');
    await tester.pumpAndSettle();
    await tester.tap(find.text('การตั้งค่า'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('ดำสนิท'));
    await tester.tap(find.text('ดำสนิท'));
    await tester.pumpAndSettle();
    expect(state.theme, 'black');
    await expectLater(find.byType(NavigationBar), findsOneWidget);
  });
}
