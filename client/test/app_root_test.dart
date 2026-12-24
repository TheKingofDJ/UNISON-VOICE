import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/main.dart';
import 'package:unison_voice/theme/app_theme.dart';
import 'package:unison_voice/theme/brand.dart';

void main() {
  testWidgets('app root shows brand wordmark and core line', (tester) async {
    await tester.pumpWidget(const UnisonVoiceApp());
    expect(find.text('UNISON'), findsOneWidget);
    expect(find.text('VOICE'), findsOneWidget);
    expect(find.textContaining('Jede Stimme verdient es'), findsOneWidget);
  });

  test('dark theme uses Tiefsee background, light uses Eis surface', () {
    expect(AppTheme.dark().scaffoldBackgroundColor, Brand.tiefsee);
    expect(AppTheme.light().colorScheme.surface, Brand.eis);
  });

  test('themes set minimum 64 dp touch targets for buttons', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final size = theme.filledButtonTheme.style!.minimumSize!.resolve({})!;
      expect(size.width, greaterThanOrEqualTo(64));
      expect(size.height, greaterThanOrEqualTo(64));
    }
  });
}
