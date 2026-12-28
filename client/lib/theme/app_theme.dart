import 'package:flutter/material.dart';

import 'brand.dart';

/// Light theme only (decision 24.12.2026). White background, Nachtblau text at
/// full colour, Petrol primary with white icons/labels, Eis cards. Accents
/// Ozean/Cyan are reserved for the waveform and large highlights — never small
/// text. Manrope for everything; Fraunces Italic only for single accent words.

abstract final class AppTypography {
  static const manrope = 'Manrope';
  static const fraunces = 'Fraunces';

  /// Accent style for single emotional words (e.g. *verstanden*).
  static TextStyle accent(BuildContext context) => TextStyle(
        fontFamily: fraunces,
        fontStyle: FontStyle.italic,
        fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
        color: Brand.nachtblau,
      );
}

abstract final class AppTheme {
  static ThemeData light() => _theme();

  static ThemeData _theme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: Brand.petrol,
      brightness: Brightness.light,
      primary: Brand.petrol,
      onPrimary: Brand.weiss,
      secondary: Brand.ozean,
      surface: Brand.eis,
      error: const Color(0xFFB3261E),
    );
    final base = ThemeData(
      useMaterial3: true,
      // Global fallback: prevents the web engine from fetching Roboto from
      // fonts.gstatic.com (self-hosted fonts only).
      fontFamily: AppTypography.manrope,
      brightness: Brightness.light,
      scaffoldBackgroundColor: Brand.weiss,
      colorScheme: scheme,
      textTheme: const TextTheme(
        displayLarge: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w800, color: Brand.nachtblau),
        displayMedium: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w800, color: Brand.nachtblau),
        headlineLarge: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w800, color: Brand.nachtblau),
        headlineMedium: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w800, color: Brand.nachtblau),
        titleLarge: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w800, color: Brand.nachtblau),
        bodyLarge: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w500, color: Brand.nachtblau),
        bodyMedium: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w500, color: Brand.nachtblau),
        bodySmall: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w500, color: Brand.nachtblau),
        labelLarge: TextStyle(fontFamily: AppTypography.manrope, fontWeight: FontWeight.w700, color: Brand.nachtblau),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Brand.weiss,
        foregroundColor: Brand.nachtblau,
        elevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: AppTypography.manrope,
          fontWeight: FontWeight.w800,
          fontSize: 17,
          color: Brand.nachtblau,
        ),
      ),
      cardTheme: CardThemeData(
        color: Brand.eis,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: EdgeInsets.zero,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: Brand.petrol,
        foregroundColor: Brand.weiss,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? Brand.weiss : Brand.weiss),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? Brand.petrol : const Color(0xFFC6D6DE)),
      ),
    );

    // Very large touch targets for motor-impaired users (Z-07).
    return base.copyWith(
      visualDensity: VisualDensity.comfortable,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Brand.petrol,
          foregroundColor: Brand.weiss,
          disabledBackgroundColor: Brand.petrol.withValues(alpha: 0.45),
          minimumSize: const Size(64, 64),
          textStyle: base.textTheme.labelLarge?.copyWith(color: Brand.weiss),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Brand.petrol,
          side: const BorderSide(color: Brand.petrol, width: 2),
          minimumSize: const Size(64, 64),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(64, 64)),
      ),
      // Segments sit flat on Eis cards (no nested card-in-card).
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? Brand.petrol : Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? Brand.weiss : Brand.nachtblau),
          overlayColor: WidgetStateProperty.all(Brand.petrol.withValues(alpha: 0.08)),
          side: WidgetStateProperty.all(BorderSide.none),
          textStyle: WidgetStateProperty.all(base.textTheme.labelLarge),
        ),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: Brand.petrol,
        inactiveTrackColor: Color(0xFFDCEBF1),
        thumbColor: Brand.weiss,
        thumbShape: RoundSliderThumbShape(elevation: 3),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: Brand.ozean,
        linearTrackColor: Color(0xFFDCEBF1),
      ),
    );
  }
}
