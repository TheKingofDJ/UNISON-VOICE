import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/talk_controller.dart';
import 'package:unison_voice/services/audio_capture.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/service_router_protocol.dart';
import 'package:unison_voice/services/speech_translation_service.dart';

class _SpyCapture implements AudioCapture {
  int started = 0;
  int stopped = 0;
  void Function(Uint8List pcm)? onFrame;

  @override
  Future<void> start(void Function(Uint8List pcm) cb) async {
    started++;
    onFrame = cb;
  }

  @override
  Future<void> stop() async => stopped++;
}

class _FakeRouter implements ServiceRouterProtocol {
  @override
  Future<void> startSession({required bool cloudConsent}) async {}

  @override
  void recordFrame(Uint8List pcm) {}

  @override
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent}) async =>
      const RoutedUtterance(
        result: TranscriptResult(
            raw: 'roh', normalized: 'Roh.', candidates: [], confidence: 0.9),
        source: UtteranceSource.offline,
      );

  @override
  int get shadowBufferLength => 0;

  @override
  String get liveHeardText => '';

  @override
  Future<Uint8List?> synthesize(String text) async => null;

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
  test('stopListening (button release) stops the mic', () async {
    final capture = _SpyCapture();
    final controller = TalkController(
      router: _FakeRouter(),
      cloudConsent: false,
      capture: capture,
    );
    await controller.startListening();
    expect(capture.started, 1);
    controller.stopListening();
    await controller.captureReleased;
    expect(capture.stopped, 1, reason: 'mic must be released with the button');
  });

  test('cancelListening (leave screen / logout) stops the mic and stays idle',
      () async {
    final capture = _SpyCapture();
    final controller = TalkController(
      router: _FakeRouter(),
      cloudConsent: false,
      capture: capture,
    );
    await controller.startListening();
    controller.cancelListening();
    await controller.captureReleased;
    expect(capture.stopped, 1);
    expect(controller.state, TalkState.idle);
  });

  test('dispose stops the mic (screen left while listening)', () async {
    final capture = _SpyCapture();
    final controller = TalkController(
      router: _FakeRouter(),
      cloudConsent: false,
      capture: capture,
    );
    await controller.startListening();
    controller.dispose();
    await controller.captureReleased;
    expect(capture.stopped, 1);
  });

  test('capture.start failing leaves the error state with no open mic',
      () async {
    final capture = _FailingCapture();
    final controller = TalkController(
      router: _FakeRouter(),
      cloudConsent: false,
      capture: capture,
    );
    await controller.startListening();
    expect(controller.state, TalkState.error);
    expect(capture.stopAttempts, 1,
        reason: 'a failed start must still attempt a release');
  });

  test('the capture stream is closed on stop (no dangling frames)', () async {
    final capture = _SpyCapture();
    final controller = TalkController(
      router: _FakeRouter(),
      cloudConsent: false,
      capture: capture,
    );
    await controller.startListening();
    controller.stopListening();
    await controller.captureReleased;
    expect(controller.isCaptureStreamClosed, isTrue);
  });

  group('button released while the permission prompt is still open', () {
    late _PromptingCapture mic;
    late TalkController controller;

    setUp(() {
      mic = _PromptingCapture();
      controller = TalkController(
          router: _FakeRouter(), cloudConsent: false, capture: mic);
    });

    test('granting it afterwards does not leave the mic on', () async {
      unawaited(controller.startListening());
      await pumpEventQueue();
      controller.stopListening();
      expect(controller.state, TalkState.idle,
          reason: 'nothing was recorded, so there is nothing to process');
      mic.grant();
      await controller.captureReleased;
      await pumpEventQueue();
      expect(mic.open, isFalse);
      expect(controller.state, TalkState.idle);
    });

    test('leaving the screen does not leave the mic on', () async {
      unawaited(controller.startListening());
      await pumpEventQueue();
      controller.dispose();
      mic.grant();
      await pumpEventQueue();
      expect(mic.open, isFalse);
    });

    test('denying it afterwards shows no late error', () async {
      unawaited(controller.startListening());
      await pumpEventQueue();
      controller.stopListening();
      mic.deny();
      await pumpEventQueue();
      expect(controller.state, TalkState.idle);
    });

    test('pressing again records normally', () async {
      unawaited(controller.startListening());
      await pumpEventQueue();
      controller.stopListening();
      unawaited(controller.startListening());
      await pumpEventQueue();
      mic.grant(); // the first press
      await pumpEventQueue();
      mic.grant(); // the second one
      await pumpEventQueue();
      expect(controller.state, TalkState.listening);
      expect(mic.open, isTrue);
      controller.stopListening();
      await controller.captureReleased;
      expect(mic.open, isFalse);
    });
  });
}

/// Opens only once the user answers the prompt; delivers a frame at once.
class _PromptingCapture implements AudioCapture {
  final _prompts = <Completer<void>>[];
  bool open = false;

  void grant() {
    if (_prompts.isNotEmpty) _prompts.removeAt(0).complete();
  }

  void deny() => _prompts.removeAt(0).completeError(StateError('denied'));

  @override
  Future<void> start(void Function(Uint8List pcm) cb) async {
    final prompt = Completer<void>();
    _prompts.add(prompt);
    await prompt.future;
    open = true;
    cb(Uint8List(3200));
  }

  @override
  Future<void> stop() async => open = false;
}

class _FailingCapture implements AudioCapture {
  int stopAttempts = 0;

  @override
  Future<void> start(void Function(Uint8List pcm) cb) async {
    throw StateError('microphone permission denied');
  }

  @override
  Future<void> stop() async => stopAttempts++;
}
