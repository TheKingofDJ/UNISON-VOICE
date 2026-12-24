import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/main.dart';
import 'package:unison_voice/services/local_store.dart';
import 'package:unison_voice/theme/app_theme.dart';
import 'package:unison_voice/theme/brand.dart';
import 'package:unison_voice/controller/locale_controller.dart';

void main() {
  testWidgets('app root shows brand wordmark and core line', (tester) async {
    final localeController = LocaleController(InMemoryLocalStore());
    await localeController.setLanguage('de');
    await tester.pumpWidget(UnisonVoiceApp(localeController: localeController));
    await tester.pump();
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
