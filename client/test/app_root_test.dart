import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/main.dart';
import 'package:unison_voice/services/local_store.dart';
import 'package:unison_voice/theme/app_theme.dart';
import 'package:unison_voice/theme/brand.dart';
import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/controller/locale_controller.dart';

void main() {
  testWidgets('undecided consent shows onboarding first', (tester) async {
    final store = InMemoryLocalStore();
    final localeController = LocaleController(store);
    await localeController.setLanguage('de');
    await tester.pumpWidget(UnisonVoiceApp(
        store: store,
        consentController: ConsentController(store),
        localeController: localeController,
      ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Entwurf — dieser Text ist noch nicht rechtlich geprüft.'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(2), reason: 'two separate, unticked opt-ins');
  });

  testWidgets('app root shows brand wordmark and core line after consent', (tester) async {
    final store = InMemoryLocalStore();
    final consent = ConsentController(store);
    await consent.setCloudAllowed(true);
    await consent.setStoreAllowed(true);
    final localeController = LocaleController(store);
    await localeController.setLanguage('de');
    await tester.pumpWidget(UnisonVoiceApp(
        store: store,
        consentController: consent,
        localeController: localeController,
      ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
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
