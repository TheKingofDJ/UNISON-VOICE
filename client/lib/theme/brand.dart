import 'package:flutter/material.dart';

/// Brand colour tokens from the Notion "Design & Brand" palette (24.12.2026).
/// Contrast facts (verified in test/brand_contrast_test.dart):
/// - Weiß on Ozean is 3.5:1 → large text only.
/// - Normal-size white text sits on Petrol (4.8:1) or Nachtblau (10.1:1).
abstract final class Brand {
  static const tiefsee = Color(0xFF081827); // dark background
  static const nachtblau = Color(0xFF21455C); // logo start, text on light
  static const petrol = Color(0xFF1F7B9A); // gradients, icons
  static const ozean = Color(0xFF1595B6); // accents on light
  static const lagune = Color(0xFF0DB6D6); // gradients, details
  static const cyan = Color(0xFF16C4E3); // logo end, highlights
  static const eis = Color(0xFFEAF8FC); // light surfaces
  static const weiss = Color(0xFFFFFFFF);

  /// Logo gradient on light backgrounds.
  static const logoGradientLight = <Color>[
    nachtblau,
    Color(0xFF225A75),
    petrol,
    ozean,
    lagune,
    cyan,
  ];

  /// Logo gradient on dark backgrounds.
  static const logoGradientDark = <Color>[
    Color(0xFF5B9DBB),
    cyan,
    Color(0xFF9BECF8),
  ];
}
