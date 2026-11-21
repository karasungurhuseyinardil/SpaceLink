import 'package:flutter/material.dart';

/// Color tokens of the "Obsidian Telemetry" design system
/// (designs/stitch/DESIGN.md). Depth is shown by surface tone and hairline
/// borders, never by shadows.
abstract final class SlColors {
  static const background = Color(0xFF10131B);
  static const lowest = Color(0xFF0B0E16);
  static const low = Color(0xFF181B24);
  static const container = Color(0xFF1C1F28);
  static const high = Color(0xFF272A32);
  static const highest = Color(0xFF32353D);
  static const onSurface = Color(0xFFE0E2ED);
  static const onSurfaceVariant = Color(0xFFC7C4D7);
  static const outline = Color(0xFF908FA0);
  static const outlineVariant = Color(0xFF464554);

  /// Electric violet: primary actions and focus.
  static const primary = Color(0xFFC0C1FF);
  static const onPrimary = Color(0xFF1000A9);
  static const primaryContainer = Color(0xFF8083FF);

  /// Cyan beam: links, network and stream markers.
  static const secondary = Color(0xFF7BD0FF);

  /// Telemetry emerald: healthy state, low latency.
  static const tertiary = Color(0xFF4AE176);

  static const warning = Color(0xFFF59E0B);
  static const error = Color(0xFFFFB4AB);
  static const errorContainer = Color(0xFF93000A);
  static const onErrorContainer = Color(0xFFFFDAD6);
}

/// Spacing rhythm: 4, 8, 12, 20, 32.
abstract final class SlSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double gutter = 16;
  static const double lg = 20;
  static const double margin = 24;
  static const double xl = 32;
}

/// Corner radii: controls 4, cards 8, overlays 12. Never pill-shaped.
abstract final class SlRadius {
  static const control = BorderRadius.all(Radius.circular(4));
  static const card = BorderRadius.all(Radius.circular(8));
  static const overlay = BorderRadius.all(Radius.circular(12));
}

/// Type scale. Inter for structure and copy; JetBrains Mono only for
/// numbers, addresses, labels and status tags.
abstract final class SlText {
  static const _inter = 'Inter';
  static const _mono = 'JetBrains Mono';

  static const headlineXl = TextStyle(
    fontFamily: _inter,
    fontSize: 32,
    height: 40 / 32,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.64,
  );
  static const headlineLg = TextStyle(
    fontFamily: _inter,
    fontSize: 24,
    height: 32 / 24,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.36,
  );
  static const headlineMd = TextStyle(
    fontFamily: _inter,
    fontSize: 18,
    height: 26 / 18,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.18,
  );
  static const bodyLg = TextStyle(
    fontFamily: _inter,
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.075,
  );
  static const bodyMd = TextStyle(fontFamily: _inter, fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w400);
  static const bodySm = TextStyle(
    fontFamily: _inter,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.12,
  );
  static const labelMd = TextStyle(
    fontFamily: _mono,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.24,
  );
  static const labelSm = TextStyle(
    fontFamily: _mono,
    fontSize: 10,
    height: 14 / 10,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.4,
  );
  static const telemetry = TextStyle(
    fontFamily: _mono,
    fontSize: 11,
    height: 14 / 11,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.11,
  );

  /// Larger mono figures (addresses, PIN boxes, big stats).
  static TextStyle mono(double size, {FontWeight weight = FontWeight.w500, Color? color}) =>
      TextStyle(fontFamily: _mono, fontSize: size, fontWeight: weight, color: color);
}

ThemeData buildSlTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: SlColors.primary,
    onPrimary: SlColors.onPrimary,
    primaryContainer: SlColors.primaryContainer,
    onPrimaryContainer: Color(0xFF0D0096),
    secondary: SlColors.secondary,
    onSecondary: Color(0xFF00354A),
    tertiary: SlColors.tertiary,
    onTertiary: Color(0xFF003915),
    error: SlColors.error,
    onError: Color(0xFF690005),
    errorContainer: SlColors.errorContainer,
    onErrorContainer: SlColors.onErrorContainer,
    surface: SlColors.background,
    onSurface: SlColors.onSurface,
    onSurfaceVariant: SlColors.onSurfaceVariant,
    outline: SlColors.outline,
    outlineVariant: SlColors.outlineVariant,
    surfaceContainerLowest: SlColors.lowest,
    surfaceContainerLow: SlColors.low,
    surfaceContainer: SlColors.container,
    surfaceContainerHigh: SlColors.high,
    surfaceContainerHighest: SlColors.highest,
  );

  const controlShape = RoundedRectangleBorder(borderRadius: SlRadius.control);
  final buttonText = SlText.bodyLg.copyWith(fontWeight: FontWeight.w500);
  OutlineInputBorder inputBorder(Color color) => OutlineInputBorder(
    borderRadius: SlRadius.control,
    borderSide: BorderSide(color: color),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: SlColors.background,
    splashFactory: NoSplash.splashFactory,
    dividerTheme: const DividerThemeData(color: SlColors.outlineVariant, thickness: 1, space: 1),
    textTheme: const TextTheme(
      headlineLarge: SlText.headlineXl,
      headlineMedium: SlText.headlineLg,
      titleLarge: SlText.headlineMd,
      titleMedium: SlText.headlineMd,
      bodyLarge: SlText.bodyLg,
      bodyMedium: SlText.bodyMd,
      bodySmall: SlText.bodySm,
      labelLarge: SlText.labelMd,
      labelSmall: SlText.labelSm,
    ).apply(bodyColor: SlColors.onSurface, displayColor: SlColors.onSurface),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: SlColors.primary,
        foregroundColor: SlColors.onPrimary,
        disabledBackgroundColor: SlColors.high,
        disabledForegroundColor: SlColors.outline,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: SlSpace.gutter),
        shape: controlShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: SlColors.container,
        foregroundColor: SlColors.onSurface,
        disabledForegroundColor: SlColors.outline,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: SlSpace.gutter),
        side: const BorderSide(color: SlColors.outlineVariant),
        shape: controlShape,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: SlColors.secondary, shape: controlShape, textStyle: SlText.labelMd),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SlColors.lowest,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: SlSpace.md, vertical: 14),
      hintStyle: SlText.mono(14, weight: FontWeight.w400, color: SlColors.outline),
      labelStyle: SlText.labelMd.copyWith(color: SlColors.onSurfaceVariant),
      border: inputBorder(SlColors.outlineVariant),
      enabledBorder: inputBorder(SlColors.outlineVariant),
      disabledBorder: inputBorder(SlColors.high),
      focusedBorder: inputBorder(SlColors.secondary),
      errorBorder: inputBorder(SlColors.error),
      focusedErrorBorder: inputBorder(SlColors.error),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: SlColors.lowest,
      indicatorColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => SlText.labelMd.copyWith(
          color: states.contains(WidgetState.selected) ? SlColors.primary : SlColors.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected) ? SlColors.primary : SlColors.onSurfaceVariant,
        ),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: SlColors.low,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
        side: BorderSide(color: SlColors.outlineVariant),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: SlColors.lowest,
        foregroundColor: SlColors.onSurfaceVariant,
        selectedBackgroundColor: SlColors.high,
        selectedForegroundColor: SlColors.onSurface,
        side: const BorderSide(color: SlColors.outlineVariant),
        shape: controlShape,
        textStyle: SlText.bodyMd,
      ),
    ),
  );
}
