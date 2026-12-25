import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vad/src/vad_handler_base.dart';

import 'package:unison_voice/services/vad_endpoint.dart';

class _FakeVadHandler implements VadHandlerBase {
  final _speechStart = StreamController<void>.broadcast();
  final _speechEnd = StreamController<List<double>>.broadcast();
  final _error = StreamController<String>.broadcast();
  final _misfire = StreamController<void>.broadcast();
  Map<String, dynamic>? lastConfig;

  @override
  Stream<void> get onSpeechStart => _speechStart.stream;
  @override
  Stream<List<double>> get onSpeechEnd => _speechEnd.stream;
  @override
  Stream<String> get onError => _error.stream;
  @override
  Stream<void> get onVADMisfire => _misfire.stream;
  @override
  void dispose() {}
  @override
  void startListening({
    double positiveSpeechThreshold = 0.5,
    double negativeSpeechThreshold = 0.35,
    int preSpeechPadFrames = 1,
    int redemptionFrames = 8,
    int frameSamples = 1536,
    int minSpeechFrames = 3,
    bool submitUserSpeechOnPause = false,
  }) {
    lastConfig = {
      'positive': positiveSpeechThreshold,
      'redemption': redemptionFrames,
      'minSpeech': minSpeechFrames,
      'frameSamples': frameSamples,
    };
  }
  @override
  void stopListening() {}

  void emitStart() => _speechStart.add(null);
  void emitEnd() => _speechEnd.add([0.5]);
}

void main() {
  test('pause 1200 ms maps to 13 redemption frames (96 ms per frame)', () {
    final handler = _FakeVadHandler();
    final controller = VadEndpointController(handler: handler, pauseMs: 1200);
    controller.start();
    expect(controller.redemptionFrames, 13, reason: '1200 / 96 = 12.5 -> ceil 13');
    expect(handler.lastConfig?['redemption'], 13);
  });

  test('pause range 0.8-2.0 s maps inside the frame bounds', () {
    for (final pause in [800, 1200, 2000]) {
      final controller = VadEndpointController(handler: _FakeVadHandler(), pauseMs: pause);
      expect(controller.redemptionFrames, inInclusiveRange(9, 21),
          reason: '800 ms -> 9 frames, 2000 ms -> 21 frames');
    }
  });

  test('minimum speech 120 ms maps to 2 frames (short words survive)', () {
    final handler = _FakeVadHandler();
    final controller = VadEndpointController(handler: handler, minSpeechMs: 120);
    controller.start();
    expect(controller.minSpeechFrames, 2);
    expect(handler.lastConfig?['minSpeech'], 2);
  });

  test('speech threshold is 0.45 (Architecture v2.1 §5)', () {
    final handler = _FakeVadHandler();
    final controller = VadEndpointController(handler: handler);
    controller.start();
    expect(handler.lastConfig?['positive'], 0.45);
  });

  test('start is idempotent; stop then start reconfigures', () {
    final handler = _FakeVadHandler();
    final controller = VadEndpointController(handler: handler);
    controller.start();
    controller.start();
    expect(handler.lastConfig, isNotNull);
    controller.stop();
    controller.start();
    expect(handler.lastConfig?['redemption'], 13);
  });

  test('handler events are re-exposed', () async {
    final handler = _FakeVadHandler();
    final controller = VadEndpointController(handler: handler);
    var started = false;
    var ended = false;
    controller.onSpeechStart.listen((_) => started = true);
    controller.onSpeechEnd.listen((_) => ended = true);
    handler.emitStart();
    handler.emitEnd();
    await Future<void>.delayed(Duration.zero);
    expect(started, isTrue);
    expect(ended, isTrue);
  });

  test('amplitudeOfPcm: silence is 0, loud is near 1', () {
    expect(amplitudeOfPcm(Uint8List(3200)), 0);
    // Alternating +32767/-32767 -> RMS at full scale.
    final loud = Uint8List(3200);
    for (var i = 0; i < loud.length; i += 2) {
      final v = (i % 4 == 0) ? 32767 : -32768;
      loud[i] = v & 0xFF;
      loud[i + 1] = (v >> 8) & 0xFF;
    }
    expect(amplitudeOfPcm(loud), greaterThan(0.9));
  });
}
