import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/local_store.dart';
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

void _tallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(420, 2200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('toggling a switch does NOT navigate (demo handoff fix)', (tester) async {
    _tallViewport(tester);
    final controller = ConsentController(InMemoryLocalStore());
    await controller.load();
    await tester.pumpWidget(_wrap(OnboardingScreen(controller: controller, onDone: () {})));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    // Still on onboarding: the Welcome header is present.
    expect(find.text('Willkommen bei Unison Voice'), findsWidgets);
    expect(controller.cloudAllowed, isTrue, reason: 'stored value matches display');
  });

  testWidgets('both switches start off and show "Nicht erlaubt"', (tester) async {
    _tallViewport(tester);
    final controller = ConsentController(InMemoryLocalStore());
    await controller.load();
    await tester.pumpWidget(_wrap(OnboardingScreen(controller: controller, onDone: () {})));
    await tester.pumpAndSettle();

    expect(find.text('Nicht erlaubt'), findsNWidgets(4));
    expect(find.text('Erlaubt'), findsNothing);
    for (final sw in tester.widgetList<Switch>(find.byType(Switch))) {
      expect(sw.value, isFalse, reason: 'consents start off (Z-09)');
    }
    // Continue is always enabled — both off is a valid choice (offline only).
    // Cloud off → the offline label (point 2 of the Step 3 approval).
    await tester.scrollUntilVisible(
      find.textContaining('Weiter'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Weiter — nur offline starten'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Weiter — nur offline starten')).onPressed,
      isNotNull,
    );
  });

  testWidgets('toggling ON updates the label to "Erlaubt"', (tester) async {
    _tallViewport(tester);
    final controller = ConsentController(InMemoryLocalStore());
    await controller.load();
    await tester.pumpWidget(_wrap(OnboardingScreen(controller: controller, onDone: () {})));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    expect(find.text('Erlaubt'), findsOneWidget);
    expect(find.text('Nicht erlaubt'), findsNWidgets(3));
    expect(controller.cloudAllowed, isTrue, reason: 'stored consent matches what is shown');
  });

  testWidgets('toggling OFF again restores "Nicht erlaubt" and clears storage', (tester) async {
    _tallViewport(tester);
    final controller = ConsentController(InMemoryLocalStore());
    await controller.load();
    await tester.pumpWidget(_wrap(OnboardingScreen(controller: controller, onDone: () {})));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    expect(find.text('Erlaubt'), findsNothing);
    expect(find.text('Nicht erlaubt'), findsNWidgets(4));
    expect(controller.cloudAllowed, isFalse, reason: 'stored consent matches what is shown');
  });

  testWidgets('the second switch is independent', (tester) async {
    _tallViewport(tester);
    final controller = ConsentController(InMemoryLocalStore());
    await controller.load();
    await tester.pumpWidget(_wrap(OnboardingScreen(controller: controller, onDone: () {})));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();

    expect(controller.storeAllowed, isTrue);
    expect(controller.cloudAllowed, isFalse, reason: 'the two opt-ins are unbundled');
  });
}

void _main2() {}

void _unused2() {}
