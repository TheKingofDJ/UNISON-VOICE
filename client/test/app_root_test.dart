import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/app_router.dart';
import 'package:unison_voice/services/local_store.dart';
import 'package:unison_voice/theme/app_theme.dart';
import 'package:unison_voice/theme/brand.dart';
import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/controller/locale_controller.dart';

void main() {
  testWidgets('undecided consent shows onboarding first', (tester) async {
    tester.view.physicalSize = const Size(420, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final store = InMemoryLocalStore();
    final localeController = LocaleController(store);
    await localeController.setLanguage('de');
    await tester.pumpWidget(AppScope(store: store, locale: localeController));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Entwurf — dieser Text ist noch nicht rechtlich geprüft.'), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(4), reason: 'four separate, unticked opt-ins');
  });

  testWidgets('app root shows brand wordmark and core line after consent', (tester) async {
    final store = InMemoryLocalStore();
    final consent = ConsentController(store);
    await consent.setCloudAllowed(true);
    await consent.setStoreAllowed(true);
    final localeController = LocaleController(store);
    await localeController.setLanguage('de');
    await tester.pumpWidget(AppScope(store: store, consent: consent, locale: localeController));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('UNISON'), findsOneWidget);
    expect(find.text('VOICE'), findsOneWidget);
    expect(find.textContaining('Jede Stimme verdient es'), findsOneWidget);
  });

  test('light theme only: white background, Eis surfaces, Petrol primary', () {
    final theme = AppTheme.light();
    expect(theme.scaffoldBackgroundColor, Brand.weiss);
    expect(theme.colorScheme.surface, Brand.eis);
    expect(theme.colorScheme.primary, Brand.petrol);
    expect(theme.colorScheme.onPrimary, Brand.weiss);
  });

  test('themes set minimum 64 dp touch targets for buttons', () {
    for (final theme in [AppTheme.light()]) {
      final size = theme.filledButtonTheme.style!.minimumSize!.resolve({})!;
      expect(size.width, greaterThanOrEqualTo(64));
      expect(size.height, greaterThanOrEqualTo(64));
    }
  });
}
