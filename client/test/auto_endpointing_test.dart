import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/talk_controller.dart';
import 'package:unison_voice/services/amplitude_endpointer.dart';
import 'package:unison_voice/services/audio_capture.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/service_router_protocol.dart';
import 'package:unison_voice/services/session.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/vad_endpoint.dart';

/// One frame of a square wave: its RMS is exactly [rms] of full scale.
Uint8List pcm(double rms, {int ms = 100}) {
  final samples = Int16List(16 * ms);
  final value = (rms * 32767).round();
  for (var i = 0; i < samples.length; i++) {
    samples[i] = i.isEven ? value : -value;
  }
  return samples.buffer.asUint8List();
}

class _Mic implements AudioCapture {
  late void Function(Uint8List pcm) emit;
  int stopped = 0;

  @override
  Future<void> start(void Function(Uint8List pcm) onFrame) async => emit = onFrame;

  @override
  Future<void> stop() async => stopped++;
}

class _Router implements ServiceRouterProtocol {
  int completed = 0;

  @override
  String? get liveHeardText => null;

  @override
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent}) async {
    completed++;
    return const RoutedUtterance(
      result: TranscriptResult(
          raw: 'roh', normalized: 'Roh.', candidates: [], confidence: 0.9),
      source: UtteranceSource.offline,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();  @override
  Uint8List? takeTurnPcm() => null;

  @override
  void discardTurnPcm() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('amplitudeOfPcm is the RMS level, not its square', () {
    expect(amplitudeOfPcm(pcm(0.1)), closeTo(0.1, 0.001));
    expect(amplitudeOfPcm(pcm(0.005)), closeTo(0.005, 0.001));
  });

  group('endpointer levels', () {
    bool run(List<(double, int)> parts, {int pauseMs = 1200}) {
      final ep = AmplitudeEndpointer(pauseMs: pauseMs);
      var ended = false;
      for (final (level, ms) in parts) {
        for (var t = 0; t < ms; t += 100) {
          ended = ep.feed(level, 100) || ended;
        }
      }
      return ended;
    }

    test('quiet speech without auto gain is speech', () {
      expect(run([(0.003, 500), (0.02, 600), (0.003, 1300)]), isTrue);
    });

    test('steady room noise is a pause, not speech', () {
      expect(run([(0.02, 3000), (0.15, 800), (0.02, 1300)]), isTrue);
      expect(run([(0.02, 10000)]), isFalse, reason: 'noise alone never ends');
    });

    test('a vowel held for several seconds is not cut', () {
      expect(run([(0.003, 300), (0.1, 6000)]), isFalse);
    });

    test('a short word in one 128 ms frame counts as speech', () {
      final ep = AmplitudeEndpointer();
      final events = [
        ep.feed(0.2, 128),
        for (var i = 0; i < 10; i++) ep.feed(0, 128),
      ];
      expect(events.where((e) => e), hasLength(1));
    });
  });

  group('TalkController', () {
    late _Mic mic;
    late _Router router;
    late TalkController talk;

    Future<void> speak(double level, int ms) async {
      for (var t = 0; t < ms; t += 100) {
        mic.emit(pcm(level));
      }
      await pumpEventQueue();
    }

    setUp(() {
      mic = _Mic();
      router = _Router();
      talk = TalkController(
        router: router,
        cloudConsent: false,
        capture: mic,
        endpointer: AmplitudeEndpointer(pauseMs: 2000),
      );
      addTearDown(talk.dispose);
    });

    test('ends by itself after the configured pause, once, mic released',
        () async {
      await talk.startListening();
      await speak(0.2, 800);
      await speak(0, 1500);
      expect(talk.state, TalkState.listening, reason: '1.5 s < 2.0 s');
      await speak(0, 600);
      expect(talk.state, isNot(TalkState.listening));
      expect(mic.stopped, 1);
      talk.stopListening(); // the finger lifts afterwards
      await pumpEventQueue();
      expect(router.completed, 1);
    });

    test('silence before the first word never ends the turn', () async {
      await talk.startListening();
      await speak(0, 8000);
      expect(talk.state, TalkState.listening);
    });

    test('releasing the button still ends at once', () async {
      await talk.startListening();
      await speak(0.2, 300);
      talk.stopListening();
      expect(talk.state, TalkState.processing);
    });

    test('a cancelled turn leaves nothing behind for the next one', () async {
      await talk.startListening();
      await speak(0.2, 500);
      talk.cancelListening();
      await talk.startListening();
      await speak(0, 3000);
      expect(talk.state, TalkState.listening);
    });
  });

  test('the pause setting reaches the endpointer', () {
    final talk = defaultTalkController(pauseMs: 800);
    expect(talk.endpointer!.pauseMs, 800);
  });
}
