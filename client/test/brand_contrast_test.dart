import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/theme/brand.dart';

double _luminance(Color c) {
  // Flutter >= 3.27 exposes colour channels as doubles in [0, 1].
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  test('brand colors match the Notion palette', () {
    expect(Brand.tiefsee, const Color(0xFF081827));
    expect(Brand.nachtblau, const Color(0xFF21455C));
    expect(Brand.petrol, const Color(0xFF1F7B9A));
    expect(Brand.ozean, const Color(0xFF1595B6));
    expect(Brand.lagune, const Color(0xFF0DB6D6));
    expect(Brand.cyan, const Color(0xFF16C4E3));
    expect(Brand.eis, const Color(0xFFEAF8FC));
  });

  test('proven pairs meet WCAG AA', () {
    // Documented ratios from the brand palette.
    expect(_contrast(Brand.cyan, Brand.tiefsee), greaterThanOrEqualTo(8.0));
    expect(_contrast(Brand.nachtblau, Brand.eis), greaterThanOrEqualTo(9.0));
  });

  test('white on Ozean is large-text only (fails normal-text AA)', () {
    final ratio = _contrast(const Color(0xFFFFFFFF), Brand.ozean);
    expect(ratio, closeTo(3.5, 0.3));
    expect(ratio, lessThan(4.5), reason: 'must not be used for normal-size text');
  });

  test('normal-size white text uses Petrol or Nachtblau backgrounds', () {
    expect(_contrast(const Color(0xFFFFFFFF), Brand.petrol), greaterThanOrEqualTo(4.5));
    expect(_contrast(const Color(0xFFFFFFFF), Brand.nachtblau), greaterThanOrEqualTo(9.0));
  });
}
