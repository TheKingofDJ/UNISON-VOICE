import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/controller/locale_controller.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/auth_service.dart';
import 'package:unison_voice/services/device_identity.dart';
import 'package:unison_voice/services/local_store.dart' show InMemoryLocalStore;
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

void main() {
  group('AuthService consent sync', () {
    test('fetchConsents returns the stored choices', () async {
      final service = AuthService(
        baseUrl: 'http://localhost:8000',
        storage: InMemoryKeyValueStore(),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/auth/consents');
          expect(request.method, 'GET');
          return http.Response(
              jsonEncode({
                'consents': [
                  {'key': 'consent_cloud', 'granted': true,
                   'version': 'consents_v0.1-draft', 'at': '2026-01-01T00:00:00'},
                ]
              }),
              200);
        }),
      );
      final consents = await service.fetchConsents();
      expect(consents, isNotNull);
      expect(consents!.single['key'], 'consent_cloud');
      expect(consents.single['granted'], isTrue);
    });

    test('fetchConsents returns null when unauthenticated or offline', () async {
      final service = AuthService(
        baseUrl: 'http://localhost:8000',
        storage: InMemoryKeyValueStore(),
        httpClient: MockClient((request) async =>
            http.Response(jsonEncode({'detail': 'unauthorized'}), 401)),
      );
      expect(await service.fetchConsents(), isNull);
    });

    test('saveConsents PUTs the choices and reports success', () async {
      http.Request? captured;
      final service = AuthService(
        baseUrl: 'http://localhost:8000',
        storage: InMemoryKeyValueStore(),
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(jsonEncode({'consents': []}), 200);
        }),
      );
      final ok = await service.saveConsents([
        {'key': 'consent_cloud', 'granted': true, 'version': 'consents_v0.1-draft'},
      ]);
      expect(ok, isTrue);
      expect(captured!.method, 'PUT');
      expect(jsonDecode(captured!.body)['consents'].single['key'], 'consent_cloud');
    });

    test('saveConsents returns false when offline (retry later)', () async {
      final service = AuthService(
        baseUrl: 'http://localhost:8000',
        storage: InMemoryKeyValueStore(),
        httpClient: MockClient((request) async => throw Exception('offline')),
      );
      expect(await service.saveConsents(const []), isFalse);
    });
  });

  group('ConsentController server restore', () {
    test('applyServerState restores grants and marks decided', () async {
      final controller = ConsentController(InMemoryLocalStore());
      expect(controller.decided, isFalse);
      controller.applyServerState({
        'consent_cloud': true,
        'consent_store': false,
        'consent_recordings': false,
        'consent_shared_model': false,
      });
      expect(controller.decided, isTrue);
      expect(controller.cloudAllowed, isTrue);
      expect(controller.storeAllowed, isFalse);
    });

    test('onPersist fires on every change (server push hook)', () async {
      final controller = ConsentController(InMemoryLocalStore());
      final pushed = <Map<String, bool>>[];
      controller.onPersist = (grants) => pushed.add(Map.of(grants));
      await controller.setCloudAllowed(true);
      expect(pushed.single['consent_cloud'], isTrue);
    });
  });

  testWidgets('signed-in user with no loadable consents sees the review banner',
      (tester) async {
    var openedConsent = false;
    await tester.pumpWidget(_wrap(HomeShell(
      store: InMemoryLocalStore(),
      consent: ConsentController(InMemoryLocalStore()),
      locale: LocaleController(InMemoryLocalStore()),
      initialOnboardingDone: true,
      consentReminder: true,
      onOpenConsent: () => openedConsent = true,
    )));
    await tester.pump();
    expect(find.text('Cloud-Verarbeitung aus — Einwilligung prüfen'),
        findsOneWidget);
    await tester.tap(find.text('Einwilligung prüfen'));
    expect(openedConsent, isTrue);
  });

  testWidgets('no reminder banner when consents loaded or user is a guest',
      (tester) async {
    await tester.pumpWidget(_wrap(HomeShell(
      store: InMemoryLocalStore(),
      consent: ConsentController(InMemoryLocalStore()),
      locale: LocaleController(InMemoryLocalStore()),
      initialOnboardingDone: true,
    )));
    await tester.pump();
    expect(find.text('Cloud-Verarbeitung aus — Einwilligung prüfen'), findsNothing);
  });

  testWidgets('a late server restore dismisses the consent gate (refresh case)',
      (tester) async {
    late StateSetter setState;
    var done = false;
    await tester.pumpWidget(_wrap(StatefulBuilder(
      builder: (context, setter) {
        setState = setter;
        return HomeShell(
          store: InMemoryLocalStore(),
          consent: ConsentController(InMemoryLocalStore()),
          locale: LocaleController(InMemoryLocalStore()),
          initialOnboardingDone: done,
        );
      },
    )));
    await tester.pump();
    // Gate first (restore not arrived yet).
    expect(find.text('Willkommen bei Unison Voice'), findsWidgets); // app bar + headline
    // The server restore lands after the first build.
    setState(() => done = true);
    await tester.pump();
    // Home content replaces the gate.
    expect(find.text('Jede Stimme verdient es, verstanden zu werden.'),
        findsOneWidget);
  });
}
