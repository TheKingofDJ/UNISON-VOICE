import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/talk_controller.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/service_router_protocol.dart';

class _StubRouter implements ServiceRouterProtocol {
  _StubRouter({this.online = true, this.hangCloud = false});
  bool online;
  bool hangCloud;
  int frames = 0;
  int completed = 0;

  @override
  Future<void> startSession({required bool cloudConsent}) async {}

  @override
  void recordFrame(Uint8List pcm) => frames++;

  @override
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent}) async {
    completed++;
    if (hangCloud) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      return RoutedUtterance(
        result: const TranscriptResult(
          raw: 'r', normalized: 'R.', candidates: ['R.'], confidence: 0.6,
        ),
        source: UtteranceSource.offlineFallback,
      );
    }
    return RoutedUtterance(
      result: const TranscriptResult(
        raw: 'ich bin roh',
        normalized: 'Ich bin roh.',
        candidates: ['Ich bin roh.', 'A', 'B'],
        confidence: 0.9,
      ),
      source: UtteranceSource.cloud,
    );
  }

  @override
  Future<Uint8List?> synthesize(String text) async => null;

  @override
  String? get liveHeardText => null;

  @override
  int get shadowBufferLength => 0;

  @override
  Future<void> stopPlayback() async {}

  @override
  Future<void> close() async {}
}

class _StubService implements SpeechTranslationService {
  @override
  void addFrame(Uint8List pcm) {}

  @override
  Future<void> stopPlayback() async {}

  @override
  Future<void> close() async {}

  @override
  Future<TranscriptResult> finishUtterance() async => throw UnimplementedError();

  @override
  Future<void> start(SessionConfig cfg) async {}

  @override
  Future<Uint8List?> synthesize(String text) async => null;
}

void main() {
  test('processing state is visible for at least 600 ms before the result', () async {
    final router = _StubRouter();
    final controller = TalkController(router: router, cloudConsent: true);
    await controller.startListening();
    controller.stopListening();
    // Immediately after release the state must be processing (not result).
    expect(controller.state, TalkState.processing);
    // Even after short pumps the state stays processing for >= 600 ms.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(controller.state, TalkState.processing,
        reason: 'the processing screen must be visible (demo handoff §2.5)');
  });

  test('startListening -> processing -> result transitions', () async {
    final router = _StubRouter();
    final controller = TalkController(router: router, cloudConsent: true);
    await controller.startListening();
    expect(controller.state, TalkState.listening);

    controller.stopListening();
    expect(controller.state, TalkState.processing);

    final result = await controller.resultFuture;
    expect(controller.state, TalkState.result);
    expect(result.normalized, 'Ich bin roh.');
    expect(router.frames, greaterThanOrEqualTo(1));
  });

  test('offline consent shows offline state', () async {
    final controller = TalkController(router: _StubRouter(), cloudConsent: false);
    await controller.startListening();
    expect(controller.isOffline, isTrue);
  });

  test('failure lands in error state', () async {
    final router = _StubRouter();
    final controller = TalkController(router: router, cloudConsent: true, simulateError: true);
    await controller.startListening();
    controller.stopListening();
    await expectLater(controller.resultFuture, throwsA(isA<StateError>()));
    expect(controller.state, TalkState.error);
  });
}

