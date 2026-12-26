import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/app_router.dart';
import 'package:unison_voice/controller/output_mode.dart';
import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/controller/locale_controller.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/local_store.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/service_router_protocol.dart';

/// End-to-end: the stored output_mode must reach the TalkController through
/// the real Settings screen and change the Result screen behaviour (Z-06).
///
/// Why earlier tests missed this: screens_test drove ResultScreen directly
/// with an explicit OutputMode argument, and the settings tests only asserted
/// that the value was stored — nothing covered the store → TalkController →
/// ResultScreen path, so the missing wiring was invisible.
void main() {
  LocalStore? store;
  ConsentController? consent;

  Widget wrap(Widget child) => MaterialApp(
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

  setUp(() async {
    store = InMemoryLocalStore();
    consent = ConsentController(store!);
    await consent!.setCloudAllowed(true);
    await consent!.setStoreAllowed(true);
  });

  Future<void> openSettingsAndPick(WidgetTester tester, String modeLabel) async {
    final locale = LocaleController(store!);
    await locale.setLanguage('de');
    await tester.pumpWidget(AppScope(store: store, consent: consent, locale: locale));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    // Home -> Einstellungen.
    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    // Pick the output mode segment.
    await tester.tap(find.text(modeLabel).last);
    await tester.pumpAndSettle();
  }

  Future<void> completeUtterance(WidgetTester tester) async {
    // Talk screen: a long press is a full hold-and-release — the utterance
    // ends on release and the routed result appears.
    // Manual hold: tester.longPress waits exactly at the long-press deadline
    // and the recognizer never fires; 600 ms reliably crosses it.
    final mic = find.textContaining('Halten zum Sprechen').last;
    final gesture = await tester.startGesture(tester.getCenter(mic));
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.up();
    // Advance fake time: frame timers, then the connectivity-probe timeout
    // (a timer, not a frame — pumpAndSettle alone would exit before it).
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  testWidgets('mode 3 (display only): Result screen has no Speak button',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await openSettingsAndPick(tester, 'Nur Anzeige');
    expect(await store!.setting('output_mode'), OutputMode.displayOnly.name);

    // Back to home, then into Talk.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sprechen').last);
    await tester.pumpAndSettle();
    await completeUtterance(tester);

    // Mode 3: text only — no audio actions on the Result screen.
    expect(find.text('Prüfen'), findsOneWidget);
    expect(find.text('Sprechen'), findsNothing);
    expect(find.text('Abbrechen'), findsNothing);
  });

  testWidgets('mode 2 (review, default): Speak and Cancel present', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await openSettingsAndPick(tester, 'Mit Prüfung');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sprechen').last);
    await tester.pumpAndSettle();
    await completeUtterance(tester);

    expect(find.text('Prüfen'), findsOneWidget);
    expect(find.text('Sprechen'), findsOneWidget);
    expect(find.text('Abbrechen'), findsOneWidget);
  });
}

