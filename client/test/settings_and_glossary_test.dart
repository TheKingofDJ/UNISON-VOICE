import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/app_router.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/connectivity.dart';
import 'package:unison_voice/services/local_store.dart' show InMemoryLocalStore;
import 'package:unison_voice/services/offline_service.dart';
import 'package:unison_voice/services/phrase_matcher.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/system_voice_tts.dart';

class _SilentTts implements SpeechOutput {
  @override
  Future<Uint8List?> synthesizeWav(String text) async => null;

  @override
  Future<void> stop() async {}
}

class _CapturingCloud implements SpeechTranslationService {
  SessionConfig? started;

  @override
  Future<void> start(SessionConfig cfg) async => started = cfg;

  @override
  void addFrame(Uint8List pcm) {}

  @override
  Future<TranscriptResult> finishUtterance() async =>
      const TranscriptResult(raw: '', normalized: '', candidates: [], confidence: 0);

  @override
  Future<Uint8List?> synthesize(String text) async => null;

  @override
  Future<void> close() async {}
}

class _OnlineProbe implements ConnectivityProbe {
  @override
  Future<bool> isOnline() async => true;
}

ConnectivityProbe _alwaysOnline() => _OnlineProbe();

void main() {
  test('startSession carries glossary terms and released correction pairs',
      () async {
    final cloud = _CapturingCloud();
    final router = ServiceRouter(
      cloud: cloud,
      offline: OfflineSpeechTranslationService(
        matcher: PhraseMatcher(phrases: const [], vocabulary: const []),
        tts: _SilentTts(),
      ),
      connectivity: _alwaysOnline(),
      ackTimeout: const Duration(seconds: 2),
      glossary: ['Brötchen', 'Termin'],
      correctionPairs: [
        const {'raw': 'arzt gegangen', 'intended': 'zum Arzt gegangen'},
      ],
    );
    await router.startSession(cloudConsent: true);
    expect(cloud.started!.glossary, ['Brötchen', 'Termin']);
    expect(cloud.started!.correctionPairs,
        [{'raw': 'arzt gegangen', 'intended': 'zum Arzt gegangen'}]);
  });

  test('endpointer pause setting is threaded to the router', () {
    final router = ServiceRouter(
      cloud: _CapturingCloud(),
      offline: OfflineSpeechTranslationService(
        matcher: PhraseMatcher(phrases: const [], vocabulary: const []),
        tts: _SilentTts(),
      ),
      connectivity: _alwaysOnline(),
      ackTimeout: const Duration(seconds: 2),
      endpointerPauseMs: 800,
    );
    expect(router.endpointerPauseMs, 800);
  });

  testWidgets('text_scale and reduce_motion settings reach the app MediaQuery',
      (tester) async {
    final store = InMemoryLocalStore();
    await store.setSetting('text_scale', '1.5');
    await store.setSetting('reduce_motion', 'true');
    await tester.pumpWidget(AppScope(store: store));
    await tester.pumpAndSettle();

    final scaffolds = find.byType(Scaffold);
    // The app Scaffold under the splash (the splash keeps brand styling).
    final appScaffold = find.ancestor(
        of: find.text('Willkommen bei Unison Voice'),
        matching: find.byType(Scaffold));
    final media = MediaQuery.of(tester.element(appScaffold.first));
    expect(media.textScaler.scale(10), 15.0);
    expect(media.disableAnimations, isTrue);
  });

  testWidgets('defaults keep normal text scale and animations', (tester) async {
    await tester.pumpWidget(AppScope(store: InMemoryLocalStore()));
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(Scaffold).first);
    final media = MediaQuery.of(context);
    expect(media.textScaler.scale(10), 10.0);
    expect(media.disableAnimations, isFalse);
  });
}
