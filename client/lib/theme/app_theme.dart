import 'package:flutter/material.dart';

import 'brand.dart';

/// Light and dark themes built from the brand tokens.
/// Manrope for headings (ExtraBold) and text (Medium); Fraunces Italic only
/// for single emotional accent words (TextStyle(fontFamily: 'Fraunces')).

abstract final class AppTypography {
  static const manrope = 'Manrope';
  static const fraunces = 'Fraunces';

  /// Accent style for single emotional words (e.g. *verstanden*).
  static TextStyle accent(BuildContext context) => TextStyle(
        fontFamily: fraunces,
        fontStyle: FontStyle.italic,
        fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
      );
}

abstract final class AppTheme {
  static ThemeData light() => _theme(
        background: Brand.weiss,
        surface: Brand.eis,
        onBackground: Brand.nachtblau,
        primary: Brand.ozean,
        onPrimary: Brand.weiss, // large text/buttons only; normal text uses nachtblau
        accent: Brand.lagune,
      );

  static ThemeData dark() => _theme(
        background: Brand.tiefsee,
        surface: const Color(0xFF0D2436),
        onBackground: Brand.weiss,
        primary: Brand.cyan,
        onPrimary: Brand.tiefsee,
        accent: Brand.lagune,
      );

  static ThemeData _theme({
    required Color background,
    required Color surface,
    required Color onBackground,
    required Color primary,
    required Color onPrimary,
    required Color accent,
  }) {
    final isDark = background == Brand.tiefsee;
    final base = ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        brightness: isDark ? Brightness.dark : Brightness.light,
        primary: primary,
        onPrimary: onPrimary,
        secondary: accent,
        surface: surface,
        error: const Color(0xFFB3261E),
      ).copyWith(surface: surface),
      textTheme: const TextTheme(
        displayLarge: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w800),
        displayMedium: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w800),
        headlineLarge: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w800),
        headlineMedium: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w800),
        titleLarge: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w800),
        bodyLarge: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w500),
        bodyMedium: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w500),
        bodySmall: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w500),
        labelLarge: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w700),
      ),
    );

    // Very large touch targets for motor-impaired users (Z-07).
    return base.copyWith(
      visualDensity: VisualDensity.comfortable,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 64),
          textStyle: base.textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(64, 64)),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(64, 64)),
      ),
    );
  }
}
