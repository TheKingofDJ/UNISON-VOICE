import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/controller/locale_controller.dart';
import 'package:unison_voice/controller/output_mode.dart';
import 'package:unison_voice/controller/talk_controller.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/auth_service.dart';
import 'package:unison_voice/services/device_identity.dart';
import 'package:unison_voice/services/local_store.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/service_router_protocol.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/training_store.dart';
import 'package:unison_voice/services/wav_player.dart';
import 'package:unison_voice/ui/glossary_screen.dart';
import 'package:unison_voice/ui/login_screen.dart';
import 'package:unison_voice/ui/onboarding_screen.dart';
import 'package:unison_voice/ui/result_screen.dart';
import 'package:unison_voice/ui/settings_screen.dart';
import 'package:unison_voice/ui/talk_screen.dart';

class _SilentPlayer implements WavPlayer {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _StubRouter implements ServiceRouterProtocol {
  @override
  String? get liveHeardText => null;

  @override
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent}) async =>
      const RoutedUtterance(
        result: TranscriptResult(
            raw: 'roh', normalized: 'Roh.', candidates: [], confidence: 0.9),
        source: UtteranceSource.offline,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();

  @override
  Uint8List? takeTurnPcm() => null;

  @override
  void discardTurnPcm() {}
}

/// Screen-reader contract on a phone: every control has a spoken label and
/// a touch target of at least 48 dp.
void main() {
  final store = InMemoryLocalStore();
  final auth = AuthService(
    baseUrl: 'http://localhost:8000',
    storage: InMemoryKeyValueStore(),
    httpClient: MockClient((_) async => http.Response('', 401)),
  );

  late TalkController talk;
  final screens = <String, Widget Function()>{
    'onboarding': () => OnboardingScreen(
        controller: ConsentController(store), onDone: () {}),
    'login': () => LoginScreen(authService: auth),
    'glossary': () => GlossaryScreen(store: store),
    'talk': () => TalkScreen(
        controller: talk =
            TalkController(router: _StubRouter(), cloudConsent: false),
        onResult: () {}),
    'result': () => ResultScreen(
          result: const TranscriptResult(
              raw: 'roh',
              normalized: 'Roh.',
              candidates: ['Roh.', 'Froh.'],
              confidence: 0.9),
          mode: OutputMode.review,
          player: _SilentPlayer(),
          onSpeak: (_) async => null,
          onStopPlatformVoice: () async {},
          onCancel: () {},
          onBack: () {},
        ),
    'settings': () => SettingsScreen(
          store: store,
          consent: ConsentController(store),
          locale: LocaleController(store),
          authService: auth,
          profileStore: MemoryTrainingStore(),
          pseudonym: 'p1',
        ),
  };

  for (final MapEntry(key: name, value: build) in screens.entries) {
    testWidgets('$name: labelled controls, 48 dp targets', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('de'),
        supportedLocales: const [Locale('de'), Locale('en')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: build(),
      ));
      await tester.pump(const Duration(seconds: 1));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      if (name == 'talk') {
        // The mic is one node: spoken once, and activatable by the reader.
        expect(
          tester.getSemantics(find.byIcon(Icons.mic)),
          isSemantics(
              label: 'Halten zum Sprechen', isButton: true, hasTapAction: true),
        );
        tester.semantics.performAction(
            find.semantics.byLabel('Halten zum Sprechen'), SemanticsAction.tap);
        await tester.pump(const Duration(milliseconds: 100));
        expect(talk.state, TalkState.listening);
        tester.semantics.performAction(
            find.semantics.byLabel('Stopp'), SemanticsAction.tap);
        await tester.pump(const Duration(milliseconds: 100));
        expect(talk.state, isNot(TalkState.listening));
        await tester.pump(const Duration(seconds: 2));
      }
      semantics.dispose();
    });
  }
}
