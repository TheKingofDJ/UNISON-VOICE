import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/offline_service.dart';
import 'package:unison_voice/services/phrase_matcher.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/system_voice_tts.dart';
import 'package:unison_voice/services/cloud_service.dart';

class _CloudSpy implements SpeechTranslationService {
  final framesDuringRecording = <Uint8List>[];
  SessionConfig? started;
  int startCalls = 0;
  bool failUtterance = false;
  int utteranceCalls = 0;
  final synthTexts = <String>[];

  @override
  Future<void> start(SessionConfig cfg) async {
    startCalls++;
    started = cfg;
  }

  @override
  void addFrame(Uint8List pcm) => framesDuringRecording.add(pcm);

  @override
  Future<TranscriptResult> finishUtterance() async {
    utteranceCalls++;
    if (failUtterance) throw ServerErrorException('consent_required');
    return TranscriptResult(
      raw: 'roh $utteranceCalls',
      normalized: 'Rohe $utteranceCalls.',
      candidates: const [],
      confidence: 0.9,
    );
  }

  @override
  Future<Uint8List?> synthesize(String text) async {
    synthTexts.add(text);
    return Uint8List.fromList([1]);
  }

  @override
  Future<void> close() async {}
}

class _OfflineSpy implements SpeechTranslationService {
  final frames = <Uint8List>[];
  final synthTexts = <String>[];
  int startCalls = 0;

  @override
  Future<void> start(SessionConfig cfg) async => startCalls++;

  @override
  void addFrame(Uint8List pcm) => frames.add(pcm);

  @override
  Future<TranscriptResult> finishUtterance() async => const TranscriptResult(
        raw: 'offline',
        normalized: 'Offline.',
        candidates: [],
        confidence: 0.5,
      );

  @override
  Future<Uint8List?> synthesize(String text) async {
    synthTexts.add(text);
    return null;
  }

  @override
  Future<void> close() async {}
}

class _Online implements ConnectivityProbe {
  @override
  Future<bool> isOnline() async => true;
}

ServiceRouter _router(_CloudSpy cloud, _OfflineSpy offline) => ServiceRouter(
      cloud: cloud,
      offline: offline,
      connectivity: _Online(),
      ackTimeout: const Duration(seconds: 10),
      deviceToken: 'a' * 64,
    );

void main() {
  test('frames are forwarded to the cloud DURING recording, not only after',
      () async {
    final cloud = _CloudSpy();
    final offline = _OfflineSpy();
    final router = _router(cloud, offline);
    await router.startSession(cloudConsent: true);

    router.recordFrame(Uint8List.fromList([1]));
    router.recordFrame(Uint8List.fromList([2]));

    expect(cloud.framesDuringRecording.length, 2,
        reason: 'frames stream while the user is still speaking');
    expect(router.shadowBufferLength, 2, reason: 'shadow buffer kept for fallback');
  });

  test('session_start carries the 64-hex device token', () async {
    final cloud = _CloudSpy();
    final router = _router(cloud, _OfflineSpy());
    await router.startSession(cloudConsent: true);
    expect(cloud.started!.deviceToken, 'a' * 64);
    expect(cloud.started!.cloudConsent, isTrue);
  });

  test('server error (close 4001) falls back to offline without the 10 s wait',
      () async {
    final cloud = _CloudSpy()..failUtterance = true;
    final offline = _OfflineSpy();
    final router = _router(cloud, offline);
    await router.startSession(cloudConsent: true);
    router.recordFrame(Uint8List.fromList([1]));

    final sw = Stopwatch()..start();
    final result = await router.completeUtterance(cloudConsent: true);
    sw.stop();

    expect(result.source, UtteranceSource.offlineFallback);
    expect(sw.elapsed, lessThan(const Duration(seconds: 10)));
    expect(offline.frames, isNotEmpty, reason: 'shadowed audio re-run offline');
  });

  test('after a fallback, synthesis uses the offline engine too', () async {
    final cloud = _CloudSpy()..failUtterance = true;
    final offline = _OfflineSpy();
    final router = _router(cloud, offline);
    await router.startSession(cloudConsent: true);
    await router.completeUtterance(cloudConsent: true);

    await router.synthesize('Hallo');

    expect(offline.synthTexts, ['Hallo']);
    expect(cloud.synthTexts, isEmpty);
  });

  test('two utterances in a row work without leaking state', () async {
    final cloud = _CloudSpy();
    final router = _router(cloud, _OfflineSpy());
    await router.startSession(cloudConsent: true);

    router.recordFrame(Uint8List.fromList([1]));
    final first = await router.completeUtterance(cloudConsent: true);
    router.recordFrame(Uint8List.fromList([2]));
    final second = await router.completeUtterance(cloudConsent: true);

    expect(first.source, UtteranceSource.cloud);
    expect(second.source, UtteranceSource.cloud);
    expect(second.result.raw, 'roh 2');
  });

  test('no cloud consent: nothing is sent to the cloud', () async {
    final cloud = _CloudSpy();
    final offline = _OfflineSpy();
    final router = _router(cloud, offline);

    await router.startSession(cloudConsent: false);
    router.recordFrame(Uint8List.fromList([1]));
    await router.completeUtterance(cloudConsent: false);

    expect(cloud.startCalls, 0);
    expect(cloud.framesDuringRecording, isEmpty);
    expect(cloud.utteranceCalls, 0);
  });

  test('WebSocketConnection without a channel: send/close are safe no-ops',
      () async {
    // Real-socket IO would pollute the shared test binding; the leak-free
    // reconnect is verified end-to-end against the local fake server.
    final conn = WebSocketConnection();
    conn.send('x'); // no channel yet: must not throw
    await conn.close();
    conn.send('x'); // still no channel: must not throw
  });
}
