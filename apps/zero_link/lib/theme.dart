import 'package:material_ui/material_ui.dart';

import 'cards.dart' show SlantBorder;

/// Layers are told apart by lightness: [surface] is the page, the containers from low to
/// highest are sidebar, top bar, card, and whatever is hovered, selected or floating. The greys
/// lean towards the green of the icon.
const _light = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF00664F),
  onPrimary: Color(0xFFFFFFFF),
  secondary: Color(0xFF00664F),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFD6E4DD),
  onSecondaryContainer: Color(0xFF11201B),
  error: Color(0xFFA8281C),
  onError: Color(0xFFFFFFFF),
  surface: Color(0xFFF2F6F3),
  onSurface: Color(0xFF11201B),
  onSurfaceVariant: Color(0xFF495C54),
  surfaceContainerLow: Color(0xFFE6EEE9),
  surfaceContainer: Color(0xFFDAE5DF),
  surfaceContainerHigh: Color(0xFFFFFFFF),
  surfaceContainerHighest: Color(0xFFCCDBD3),
  outline: Color(0xFF70847A),
  outlineVariant: Color(0xFFD0DDD6),
  inverseSurface: Color(0xFF1D2E28),
  onInverseSurface: Color(0xFFEAF3EE),
);

const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFF5FD6B2),
  onPrimary: Color(0xFF00251B),
  secondary: Color(0xFF5FD6B2),
  onSecondary: Color(0xFF00251B),
  secondaryContainer: Color(0xFF29433A),
  onSecondaryContainer: Color(0xFFE9F3EE),
  error: Color(0xFFFFA396),
  onError: Color(0xFF3D0600),
  surface: Color(0xFF0B1411),
  onSurface: Color(0xFFE9F3EE),
  onSurfaceVariant: Color(0xFF9CB2A9),
  surfaceContainerLow: Color(0xFF101D18),
  surfaceContainer: Color(0xFF15251F),
  surfaceContainerHigh: Color(0xFF182A24),
  surfaceContainerHighest: Color(0xFF29433A),
  outline: Color(0xFF5F776D),
  outlineVariant: Color(0xFF263A32),
  inverseSurface: Color(0xFFE9F3EE),
  onInverseSurface: Color(0xFF11201B),
);

/// For OLED screens, where black pixels are off. The layers above it start close to it.
final _black = _dark.copyWith(
  surface: const Color(0xFF000000),
  surfaceContainerLow: const Color(0xFF0B1411),
  surfaceContainer: const Color(0xFF101D18),
  surfaceContainerHigh: const Color(0xFF15251F),
  outlineVariant: const Color(0xFF22342D),
);

/// What tells things apart by colour. [IconTile] tints them for each theme.
abstract final class TileColors {
  static const blue = Color(0xFF2A63D4);
  static const teal = Color(0xFF0C7565);
  static const orange = Color(0xFFC2410C);
  static const pink = Color(0xFFB81D5B);
  static const violet = Color(0xFF6B4BC9);
  static const slate = Color(0xFF56627F);
}

final lightTheme = _theme(_light);
final darkTheme = _theme(_dark);
final blackTheme = _theme(_black);

extension BlackScheme on ColorScheme {
  bool get isBlack => surface == _black.surface;
}

/// Around a picture, dark is easier on the eyes.
ThemeData darkThemeOf(BuildContext context) =>
    Theme.of(context).colorScheme.isBlack ? blackTheme : darkTheme;

ThemeData _theme(ColorScheme colors) {
  final base = ThemeData(
    colorScheme: colors,
    fontFamily: 'IBM Plex Sans Thai',
    scaffoldBackgroundColor: colors.surface,
    // Desktops would shrink every button to 40 px.
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
  TextStyle style(double size, double height, FontWeight weight) => TextStyle(
    fontFamily: 'IBM Plex Sans Thai',
    fontSize: size,
    height: height,
    letterSpacing: 0,
    fontWeight: weight,
    color: colors.onSurface,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  final text = base.textTheme.copyWith(
    displaySmall: style(40, 1.1, FontWeight.w400),
    headlineSmall: style(22, 1.4, FontWeight.w600),
    titleLarge: style(18, 1.4, FontWeight.w600),
    titleMedium: style(16, 1.45, FontWeight.w600),
    titleSmall: style(15, 1.4, FontWeight.w500),
    bodyLarge: style(15, 1.55, FontWeight.w400),
    bodyMedium: style(14, 1.55, FontWeight.w400),
    bodySmall: style(
      13,
      1.5,
      FontWeight.w400,
    ).copyWith(color: colors.onSurfaceVariant),
    labelLarge: style(14, 1.4, FontWeight.w500),
  );

  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  final focusRing = WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.focused)
        ? BorderSide(color: colors.onSurface, width: 2)
        : null,
  );
  final button = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(48, 40)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    ),
    iconSize: const WidgetStatePropertyAll(18),
    shape: WidgetStatePropertyAll(shape),
    textStyle: WidgetStatePropertyAll(text.labelLarge),
    side: focusRing,
  );

  return base.copyWith(
    textTheme: text,
    dividerTheme: DividerThemeData(
      color: colors.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: colors.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      indicatorColor: colors.surfaceContainerHighest,
      indicatorShape: const SlantBorder(lean: 6),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 22,
          color: states.contains(WidgetState.selected)
              ? colors.onSurface
              : colors.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.bodySmall?.copyWith(
          fontWeight: FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? colors.onSurface
              : colors.onSurfaceVariant,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: button),
    textButtonTheme: TextButtonThemeData(style: button),
    iconButtonTheme: IconButtonThemeData(
      style: button.copyWith(
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
        iconSize: const WidgetStatePropertyAll(22),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: button.copyWith(
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(color: colors.onSurface, width: 2)
              : BorderSide(color: colors.outline),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? colors.primary : null,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.onPrimary
              : colors.onSurface,
        ),
      ),
    ),
    // Shown by its fill, like the cards, until it has focus.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerHigh,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: colors.outline),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      errorMaxLines: 3,
      helperMaxLines: 3,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.surfaceContainerLow,
      selectedColor: colors.surfaceContainerHighest,
      side: BorderSide(color: colors.outlineVariant),
      shape: const StadiumBorder(),
      labelStyle: text.labelLarge,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: colors.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: text.bodyMedium,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: shape,
      contentTextStyle: text.bodyMedium?.copyWith(
        color: colors.onInverseSurface,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      textStyle: text.bodySmall?.copyWith(color: colors.onInverseSurface),
    ),
  );
}
