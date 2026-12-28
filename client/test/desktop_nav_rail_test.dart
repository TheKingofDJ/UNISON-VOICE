import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/controller/locale_controller.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/local_store.dart' show InMemoryLocalStore;
import 'package:unison_voice/ui/app_scaffold.dart';
import 'package:unison_voice/ui/home_shell.dart';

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

HomeShell _shell() => HomeShell(
      store: InMemoryLocalStore(),
      consent: ConsentController(InMemoryLocalStore()),
      locale: LocaleController(InMemoryLocalStore()),
      initialOnboardingDone: true,
      desktopNavSelected: 'Sprechen',
    );

void main() {
  testWidgets('at 1024 px the signed-in app shows the top nav bar (Talk, Glossary, Settings)',
      (tester) async {
    tester.view.physicalSize = const Size(1024, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(_shell()));
    await tester.pumpAndSettle();

    expect(find.byType(AppNavBar), findsOneWidget);
    // Signed-in destinations in the approved mockup order.
    expect(find.descendant(
        of: find.byType(AppNavBar), matching: find.text('Sprechen')), findsOneWidget);
    expect(find.descendant(
        of: find.byType(AppNavBar), matching: find.text('Wörter')), findsOneWidget);
    expect(find.descendant(
        of: find.byType(AppNavBar), matching: find.text('Einstellungen')), findsOneWidget);
    // Talk is the current destination on the home screen.
    final bar = tester.widget<AppNavBar>(find.byType(AppNavBar));
    expect(bar.selected, 'Sprechen');
  });

  testWidgets('below 1024 px the phone layout has no nav bar', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(_shell()));
    await tester.pumpAndSettle();
    expect(find.byType(AppNavBar), findsNothing);
  });

  testWidgets('guest nav bar shows Über uns, Datenschutz, Anmelden', (tester) async {
    tester.view.physicalSize = const Size(1024, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(AppNavBar(
      items: const [
        AppNavItem('Über uns', '/about'),
        AppNavItem('Datenschutz', '/legal'),
        AppNavItem('Anmelden', '/login'),
      ],
      selected: 'Anmelden',
      onSelect: (_) {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('Über uns'), findsOneWidget);
    expect(find.text('Datenschutz'), findsOneWidget);
    expect(find.text('Anmelden'), findsOneWidget);
  });

  test('AppScaffold exposes the desktop breakpoint', () {
    expect(AppScaffold.desktopBreakpoint, 1024);
  });
}
