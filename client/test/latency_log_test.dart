import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/talk_controller.dart';
import 'package:unison_voice/services/amplitude_endpointer.dart';
import 'package:unison_voice/services/audio_capture.dart';
import 'package:unison_voice/services/latency_log.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/service_router_protocol.dart';
import 'package:unison_voice/services/speech_translation_service.dart';

class _Mic implements AudioCapture {
  late void Function(Uint8List pcm) emit;

  @override
  Future<void> start(void Function(Uint8List pcm) onFrame) async => emit = onFrame;

  @override
  Future<void> stop() async {}
}

class _SlowRouter implements ServiceRouterProtocol {
  _SlowRouter(this.answerAfter);

  final Duration answerAfter;
  bool fail = false;

  @override
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent}) async {
    await Future<void>.delayed(answerAfter);
    if (fail) throw Exception('no engine');
    return const RoutedUtterance(
      result: TranscriptResult(
          raw: 'geheim', normalized: 'Geheim.', candidates: [], confidence: 0.9),
      source: UtteranceSource.cloud,
    );
  }

  @override
  Future<Uint8List?> synthesize(String text) =>
      Future.delayed(const Duration(milliseconds: 300), () => null);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.isMethod ? Future<void>.value() : null;  @override
  Uint8List? takeTurnPcm() => null;

  @override
  void discardTurnPcm() {}
}

Uint8List _pcm(int value, int ms) => (Int16List(16 * ms)
      ..setAll(0, [for (var i = 0; i < 16 * ms; i++) i.isEven ? value : -value]))
    .buffer
    .asUint8List();

Map<String, Object?> _group(LatencyLog log, String name) =>
    log.report()[name] as Map<String, Object?>;

void main() {
  group('report shape (Z-04)', () {
    test('median and p95 per path, fallback turns apart', () {
      final log = LatencyLog();
      for (var i = 20; i >= 1; i--) {
        log.add(UtteranceSource.cloud, Duration(milliseconds: i * 100));
      }
      for (final ms in [2000, 5000, 4000]) {
        log.add(UtteranceSource.offline, Duration(milliseconds: ms));
      }
      log.add(UtteranceSource.offlineFallback, const Duration(seconds: 11));

      expect(jsonDecode(jsonEncode(log.report())), {
        'measures': 'detected end of speech to intelligible version shown',
        'target_ms': 3000,
        'online': {'turns': 20, 'median_ms': 1050, 'p95_ms': 1900, 'under_target': 20},
        'offline': {'turns': 3, 'median_ms': 4000, 'p95_ms': 5000, 'under_target': 1},
        'cloud_failed_then_offline': {
          'turns': 1, 'median_ms': 11000, 'p95_ms': 11000, 'under_target': 0,
        },
      });
    });

    test('a path without turns reports no numbers instead of zeros', () {
      expect(_group(LatencyLog(), 'online'),
          {'turns': 0, 'median_ms': null, 'p95_ms': null, 'under_target': 0});
    });
  });

  group('what the talk screen measures', () {
    late _Mic mic;
    late LatencyLog log;

    TalkController talkWith(_SlowRouter router) => TalkController(
          router: router,
          cloudConsent: true,
          capture: mic = _Mic(),
          endpointer: AmplitudeEndpointer(pauseMs: 1200),
          latency: log = LatencyLog(),
        );

    Future<void> speakThenPause(TalkController talk) async {
      await talk.startListening();
      mic.emit(_pcm(0, 100));
      for (var i = 0; i < 5; i++) {
        mic.emit(_pcm(9000, 100));
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
      for (var i = 0; i < 12; i++) {
        mic.emit(_pcm(20, 100)); // the pause ends the turn
      }
    }

    test('from the detected end to the result: no speaking, pause or review time',
        () async {
      final talk = talkWith(_SlowRouter(const Duration(milliseconds: 800)));
      await speakThenPause(talk);
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(talk.state, TalkState.result);

      await Future<void>.delayed(const Duration(milliseconds: 300)); // review
      await talk.synthesize('Geheim.');

      final online = _group(log, 'online');
      expect(online['turns'], 1);
      expect(online['median_ms'], inInclusiveRange(790, 1090));
      expect(jsonEncode(log.report()).toLowerCase(), isNot(contains('geheim')));
    });

    test('failed and cancelled turns have no latency', () async {
      final failing = talkWith(_SlowRouter(const Duration(milliseconds: 50))..fail = true);
      await speakThenPause(failing);
      await pumpEventQueue();
      failing.resultFuture.ignore();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(failing.state, TalkState.error);
      expect(_group(log, 'online')['turns'], 0);

      final cancelled = talkWith(_SlowRouter(Duration.zero));
      await cancelled.startListening();
      cancelled.cancelListening();
      expect(_group(log, 'online')['turns'], 0);
    });
  });
}
