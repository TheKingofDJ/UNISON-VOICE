/// Wiring test: recording → result → Speak → the sample lands in the store
/// with its audio; Speak is never delayed; a second Speak does not duplicate;
/// Cancel drops the audio; display-only never captures.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/output_mode.dart';
import 'package:unison_voice/controller/talk_controller.dart';
import 'package:unison_voice/l10n/app_localizations.dart';
import 'package:unison_voice/services/local_store.dart' show InMemoryLocalStore;
import 'package:unison_voice/services/cloud_service.dart';
import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/services/sample_capture.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/offline_service.dart';
import 'package:unison_voice/services/phrase_matcher.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/training_store.dart';
import 'package:unison_voice/services/wav_player.dart';
import 'package:unison_voice/ui/result_screen.dart';

class _Online implements ConnectivityProbe {
  @override
  Future<bool> isOnline() async => true;
}

class _SilentTts implements SpeechOutput {
  @override
  Future<Uint8List?> synthesizeWav(String text) async => null;

  @override
  Future<void> stop() async {}
}

class _RecordingPlayer implements WavPlayer {
  final played = <Uint8List>[];
  int stopCalls = 0;

  @override
  Future<void> playWav(Uint8List wav) async => played.add(wav);

  @override
  Future<void> stop() async => stopCalls++;

  @override
  bool get isPlaying => played.isNotEmpty;
}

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

const _result = TranscriptResult(
  raw: 'ich bin roh',
  normalized: 'Ich bin roh.',
  candidates: ['Ich bin roh.'],
  confidence: 0.9,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('review: Speak saves the sample once with audio; Speak is not delayed',
      (tester) async {
    final profile = MemoryTrainingStore();
    final consents = ConsentController(InMemoryLocalStore())
      ..applyServerState({
        'consent_cloud': true,
        'consent_store': true,
        'consent_recordings': true,
        'consent_shared_model': false,
      });
    final capture = SampleCaptureService(
      profileStore: profile,
      consents: consents,
      pseudonym: 'p1',
    );
    final player = _RecordingPlayer();
    final controller = TalkController(
      router: _RealOfflineRouter(),
      cloudConsent: true,
    );
    addTearDown(controller.dispose);
    // A completed turn: real frames through the router's offline engine.
    controller.recordFrameForTest(
        Uint8List.fromList(List.filled(3200, 5)));
    controller.completeForTest();
    // Widget tests run in fake async: pump past the 10 s pre-measurement
    // ACK guard so the offline fallback completes before the screen mounts.
    await tester.pump(const Duration(seconds: 12));

    var synthesizeCalls = 0;
    Future<bool>? captureDone;
    final synthStarted = Completer<void>();
    await tester.pumpWidget(_wrap(ResultScreen(
      result: _result,
      mode: OutputMode.review,
      player: player,
      onSpeak: (text) async {
        // The capture runs concurrently and must not delay Speak.
        final pcm = controller.takeTurnPcm();
        captureDone = capture.onConfirmed(_result.raw, text,
            turnId: controller.turn, utterancePcm: pcm);
        synthesizeCalls++;
        if (!synthStarted.isCompleted) synthStarted.complete();
        await synthStarted.future;
        return Uint8List.fromList([1, 2, 3]);
      },
      onCancel: () {},
      onBack: () {},
    )));

    await tester.tap(find.text('Sprechen'));
    await tester.pump();
    expect(synthStarted.isCompleted, isTrue,
        reason: 'Speak dispatched at once — the capture did not delay it');
    await tester.pumpAndSettle();
    expect(synthesizeCalls, 1);
    expect(player.played, hasLength(1));

    await captureDone; // the capture runs concurrently; await it here
    expect(await profile.sampleCount(), 1);
    final sample = (await profile.samples()).single;
    expect(sample.transcript, _result.raw);
    expect(sample.correction, 'Ich bin roh.');
    final audio = await profile.loadAudio(sample.id);
    expect(audio, isNotNull);
    expect(audio!.length, greaterThan(4), reason: 'real utterance audio');

    // Speak again on the same turn: no duplicate sample.
    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    expect(await profile.sampleCount(), 1);
  });

  testWidgets('display-only: confirming is impossible, nothing is saved',
      (tester) async {
    final profile = MemoryTrainingStore();
    final consents = ConsentController(InMemoryLocalStore())
      ..applyServerState({
        'consent_cloud': true,
        'consent_store': true,
        'consent_recordings': true,
        'consent_shared_model': false,
      });
    final capture = SampleCaptureService(
      profileStore: profile,
      consents: consents,
      pseudonym: 'p1',
    );
    final controller = TalkController(
      router: _RealOfflineRouter(),
      cloudConsent: true,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(_wrap(ResultScreen(
      result: _result,
      mode: OutputMode.displayOnly,
      player: _RecordingPlayer(),
      onSpeak: (text) async {
        await capture.onConfirmed(_result.raw, text,
            turnId: controller.turn, utterancePcm: controller.takeTurnPcm());
        return null;
      },
      onCancel: () {},
      onBack: () {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('Sprechen'), findsNothing,
        reason: 'display-only has no Speak: nothing is confirmed');
    expect(await profile.sampleCount(), 0);
  });

  test('cancel drops the held audio', () async {
    final controller = TalkController(
      router: _RealOfflineRouter(),
      cloudConsent: true,
    );
    controller.recordFrameForTest(Uint8List.fromList(List.filled(3200, 1)));
    controller.completeForTest();
    // The completion runs the real path: the unreachable cloud costs the
    // 2 s ACK timeout, then the offline engine answers. resultFuture does
    // not track completeForTest (it needs stopListening's pending), so wait
    // for the real path to finish.
    await Future<void>.delayed(const Duration(seconds: 12));
    expect(controller.takeTurnPcm(), isNotNull);
    // A new recording start clears any held copy (cancel path).
    controller.startForTest();
    expect(controller.takeTurnPcm(), isNull);
    controller.dispose();
  });
}

/// A router whose offline engine really processes the recorded frames —
/// the same production path the app uses for offline turns.
class _RealOfflineRouter extends ServiceRouter {
  _RealOfflineRouter()
      : super(
          cloud: _NeverCloud(),
          offline: OfflineSpeechTranslationService(
            matcher: PhraseMatcher(
              phrases: const [],
              vocabulary: const [],
            ),
            tts: _SilentTts(),
          ),
          connectivity: _Online(),
          deviceToken: 'e' * 64,
        );
}

class _NeverCloud extends CloudSpeechTranslationService {
  _NeverCloud()
      : super(
          socket: WebSocketConnection(),
          serverUri: () => Uri.parse('ws://127.0.0.1:1/ws/translate'),
        );
}
