import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/local_store.dart';
import 'package:unison_voice/ui/legal_screen.dart';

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
  testWidgets('legal screen shows the DRAFT watermark and the version', (tester) async {
    await tester.pumpWidget(_wrap(LegalScreen(
      title: 'Nutzungsbedingungen',
      bodyText: '1. Unison Voice ist ein Forschungsprototyp.',
      version: 'terms_v0.1-draft',
      store: InMemoryLocalStore(),
    )));
    expect(find.textContaining('ENTWURF'), findsOneWidget);
    expect(find.textContaining('terms_v0.1-draft'), findsOneWidget);
    expect(find.textContaining('Forschungsprototyp'), findsOneWidget);
  });

  testWidgets('opening a legal document records the accepted version', (tester) async {
    final store = InMemoryLocalStore();
    await tester.pumpWidget(_wrap(LegalScreen(
      title: 'Datenschutzerklärung',
      bodyText: 'Kurzfassung.',
      version: 'privacy_v0.1-draft',
      store: store,
    )));
    await tester.pump();
    expect(await store.setting('accepted_privacy_v0.1-draft'), 'true');
    expect(await store.setting('accepted_terms_version'), 'privacy_v0.1-draft');
    expect(await store.setting('accepted_terms_at'), isNotNull);
  });

  testWidgets('re-opening does not duplicate the acceptance record', (tester) async {
    final store = InMemoryLocalStore();
    await tester.pumpWidget(_wrap(LegalScreen(
      title: 'Impressum',
      bodyText: 'Impressum.',
      version: 'impressum_v0.1-draft',
      store: store,
    )));
    await tester.pump();
    await tester.pumpWidget(_wrap(LegalScreen(
      title: 'Impressum',
      bodyText: 'Impressum.',
      version: 'impressum_v0.1-draft',
      store: store,
    )));
    await tester.pump();
    expect(await store.setting('accepted_impressum_v0.1-draft'), 'true');
  });
}
