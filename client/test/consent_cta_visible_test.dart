import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/local_store.dart' show InMemoryLocalStore;
import 'package:unison_voice/ui/onboarding_screen.dart';

Widget _wrap(Widget child) => MaterialApp(
      locale: const Locale('de'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('de'), Locale('en')],
      home: child,
    );

void main() {
  testWidgets('the consent CTA is visible at phone height without scrolling',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(OnboardingScreen(
      controller: ConsentController(InMemoryLocalStore()),
      onDone: () {},
    )));
    await tester.pumpAndSettle();

    final button = find.widgetWithText(FilledButton, 'Weiter — nur offline starten');
    expect(button, findsOneWidget);
    // The button must sit fully inside the viewport (bottom-pinned).
    final rect = tester.getRect(button);
    expect(rect.bottom, lessThanOrEqualTo(844.0));
    expect(rect.top, greaterThanOrEqualTo(0.0));
  });
}
