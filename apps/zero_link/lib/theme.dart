import 'package:material_ui/material_ui.dart';

const _light = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF00664F),
  onPrimary: Color(0xFFFFFFFF),
  secondary: Color(0xFF00664F),
  onSecondary: Color(0xFFFFFFFF),
  error: Color(0xFFA8281C),
  onError: Color(0xFFFFFFFF),
  surface: Color(0xFFFBFCFB),
  onSurface: Color(0xFF141A18),
  onSurfaceVariant: Color(0xFF54605B),
  surfaceContainerLow: Color(0xFFF1F4F2),
  surfaceContainer: Color(0xFFF1F4F2),
  surfaceContainerHigh: Color(0xFFFFFFFF),
  outline: Color(0xFF75817C),
  outlineVariant: Color(0xFFD9DFDC),
  inverseSurface: Color(0xFF202826),
  onInverseSurface: Color(0xFFEEF3F1),
);

const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFF5FD6B2),
  onPrimary: Color(0xFF00251B),
  secondary: Color(0xFF5FD6B2),
  onSecondary: Color(0xFF00251B),
  error: Color(0xFFFFA396),
  onError: Color(0xFF3D0600),
  surface: Color(0xFF101413),
  onSurface: Color(0xFFE6ECE9),
  onSurfaceVariant: Color(0xFFA0ADA7),
  surfaceContainerLow: Color(0xFF171D1B),
  surfaceContainer: Color(0xFF171D1B),
  surfaceContainerHigh: Color(0xFF1F2624),
  outline: Color(0xFF75827D),
  outlineVariant: Color(0xFF2B3431),
  inverseSurface: Color(0xFFE6ECE9),
  onInverseSurface: Color(0xFF141A18),
);

final lightTheme = _theme(_light);
final darkTheme = _theme(_dark);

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
    headlineSmall: style(26, 1.35, FontWeight.w600),
    titleLarge: style(20, 1.4, FontWeight.w600),
    titleMedium: style(17, 1.45, FontWeight.w600),
    bodyLarge: style(16, 1.55, FontWeight.w400),
    bodyMedium: style(15, 1.55, FontWeight.w400),
    bodySmall: style(
      13,
      1.5,
      FontWeight.w400,
    ).copyWith(color: colors.onSurfaceVariant),
    labelLarge: style(15, 1.4, FontWeight.w500),
  );

  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(6));
  ButtonStyle button({BorderSide? border}) => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    ),
    shape: WidgetStatePropertyAll(shape),
    textStyle: WidgetStatePropertyAll(text.labelLarge),
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(color: colors.onSurface, width: 2)
          : border,
    ),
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
      titleTextStyle: text.titleMedium,
    ),
    filledButtonTheme: FilledButtonThemeData(style: button()),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button(border: BorderSide(color: colors.outline)),
    ),
    textButtonTheme: TextButtonThemeData(style: button()),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: button(border: BorderSide(color: colors.outline)).copyWith(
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
    iconButtonTheme: IconButtonThemeData(style: button()),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: colors.outline),
      ),
      errorMaxLines: 3,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium,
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
