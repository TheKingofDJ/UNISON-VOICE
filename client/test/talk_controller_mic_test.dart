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
    await Future<void>.delayed(const Duration(milliseconds: 20));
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
    await Future<void>.delayed(const Duration(milliseconds: 20));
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
    await Future<void>.delayed(const Duration(milliseconds: 20));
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
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.isCaptureStreamClosed, isTrue);
  });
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
