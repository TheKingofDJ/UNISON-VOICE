import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/talk_controller.dart';
import 'package:unison_voice/services/audio_capture.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/service_router_protocol.dart';

class _StubRouter implements ServiceRouterProtocol {
  bool _hangCloud = false;
  int frames = 0;
  int completed = 0;

  @override
  Future<void> startSession({required bool cloudConsent}) async {}

  @override
  void recordFrame(Uint8List pcm) => frames++;

  @override
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent}) async {
    completed++;
    if (_hangCloud) {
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
  @override
  Uint8List? takeTurnPcm() => null;

  @override
  void discardTurnPcm() {}

  Future<void> close() async {}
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

  test('micReady is false until the first audio frame arrives', () async {
    final capture = _GatedCapture();
    final controller = TalkController(
      router: _StubRouter(),
      cloudConsent: false,
      capture: capture,
    );
    await controller.startListening();
    expect(controller.state, TalkState.listening);
    expect(controller.micReady, isFalse,
        reason: 'no audio yet: the UI must not claim to be listening');

    capture.releaseFrame();
    await pumpEventQueue;
    expect(controller.micReady, isTrue,
        reason: 'audio is flowing: the UI may say it is listening');
    await controller.captureReleased;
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

class _GatedCapture implements AudioCapture {
  void Function(Uint8List pcm)? _onFrame;

  @override
  Future<void> start(void Function(Uint8List pcm) cb) async {
    _onFrame = cb;
  }

  void releaseFrame() =>
      _onFrame?.call(Uint8List.fromList(List.filled(3200, 7)));

  @override
  Future<void> stop() async {}
}
