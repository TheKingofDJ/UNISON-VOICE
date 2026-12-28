import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/service_router.dart';

class _FakeService implements SpeechTranslationService {
  _FakeService(this.label, {this.neverCompletes = false});
  final String label;
  final bool neverCompletes;
  int started = 0;
  final List<Uint8List> frames = [];

  @override
  Future<void> start(SessionConfig cfg) async => started++;

  @override
  void addFrame(Uint8List pcm) => frames.add(pcm);

  @override
  Future<TranscriptResult> finishUtterance() async {
    if (neverCompletes) await Completer<void>().future; // simulates a hung cloud
    return const TranscriptResult(
      raw: 'roh',
      normalized: 'Roh.',
      candidates: ['Roh.'],
      confidence: 0.9,
    );
  }

  @override
  Future<Uint8List?> synthesize(String text) async => null;

  @override
  Future<void> close() async {}
}

class _RefusingService extends _FakeService {
  _RefusingService(super.name, {super.neverCompletes});

  @override
  Future<void> start(SessionConfig cfg) async => throw Exception('refused');
}

class _FakeConnectivity implements ConnectivityProbe {
  _FakeConnectivity(this.online);
  bool online;

  @override
  Future<bool> isOnline() async => online;
}

void main() {
  test('no cloud consent routes to offline only', () async {
    final cloud = _FakeService('cloud');
    final offline = _FakeService('offline');
    final router = ServiceRouter(
      cloud: cloud,
      offline: offline,
      connectivity: _FakeConnectivity(true),
      ackTimeout: const Duration(milliseconds: 50),
    );
    await router.startSession(cloudConsent: false);
    expect(offline.started, 1);
    expect(cloud.started, 0);
  });

  test('consent plus connectivity selects cloud', () async {
    final cloud = _FakeService('cloud');
    final offline = _FakeService('offline');
    final router = ServiceRouter(
      cloud: cloud,
      offline: offline,
      connectivity: _FakeConnectivity(true),
      ackTimeout: const Duration(milliseconds: 50),
    );
    await router.startSession(cloudConsent: true);
    expect(cloud.started, 1);
    expect(offline.started, 0);
  });

  test('consent but offline network selects offline', () async {
    final cloud = _FakeService('cloud');
    final offline = _FakeService('offline');
    final router = ServiceRouter(
      cloud: cloud,
      offline: offline,
      connectivity: _FakeConnectivity(false),
      ackTimeout: const Duration(milliseconds: 50),
    );
    await router.startSession(cloudConsent: true);
    expect(offline.started, 1);
    expect(cloud.started, 0);
  });

  test('an offline turn is not reported as a failed cloud turn', () async {
    for (final (consent, online) in [(false, true), (true, false)]) {
      final router = ServiceRouter(
        cloud: _FakeService('cloud'),
        offline: _FakeService('offline'),
        connectivity: _FakeConnectivity(online),
        ackTimeout: const Duration(milliseconds: 50),
      );
      await router.startSession(cloudConsent: consent);
      final result = await router.completeUtterance(cloudConsent: consent);
      expect(result.source, UtteranceSource.offline);
    }
  });

  test('a cloud that refused the session is not asked again', () async {
    final router = ServiceRouter(
      cloud: _RefusingService('cloud', neverCompletes: true),
      offline: _FakeService('offline'),
      connectivity: _FakeConnectivity(true),
      ackTimeout: const Duration(milliseconds: 50),
    );
    await router.startSession(cloudConsent: true);
    router.recordFrame(Uint8List.fromList([1, 2, 3]));
    final result = await router
        .completeUtterance(cloudConsent: true)
        .timeout(const Duration(seconds: 1)); // not the ACK timeout
    expect(result.source, UtteranceSource.offlineFallback);
  });

  test('cloud timeout falls back to offline with the shadowed frames', () async {
    final cloud = _FakeService('cloud', neverCompletes: true);
    final offline = _FakeService('offline');
    final router = ServiceRouter(
      cloud: cloud,
      offline: offline,
      connectivity: _FakeConnectivity(true),
      ackTimeout: const Duration(milliseconds: 40),
    );
    final frame = Uint8List.fromList(List.generate(3200, (i) => i % 256));
    router.recordFrame(frame); // shadow buffer keeps a local copy
    final result = await router.completeUtterance(cloudConsent: true);
    expect(result.source, UtteranceSource.offlineFallback);
    expect(offline.frames, isNotEmpty);
    expect(offline.started, 1);
  });

  test('healthy cloud run uses the cloud result and clears the shadow buffer', () async {
    final cloud = _FakeService('cloud');
    final offline = _FakeService('offline');
    final router = ServiceRouter(
      cloud: cloud,
      offline: offline,
      connectivity: _FakeConnectivity(true),
      ackTimeout: const Duration(seconds: 5),
    );
    router.recordFrame(Uint8List.fromList([1, 2, 3]));
    final result = await router.completeUtterance(cloudConsent: true);
    expect(result.source, UtteranceSource.cloud);
    // Shadow buffer cleared after success.
    expect(router.shadowBufferLength, 0);
  });
  test('ack timeout starts generous before any measurement', () {
    final router = ServiceRouter(
      cloud: _TimedService(Duration.zero),
      offline: _TimedService(Duration.zero),
      connectivity: _FakeConnectivity(true),
      ackTimeout: const Duration(milliseconds: 1200),
    );
    expect(router.ackTimeout, const Duration(seconds: 10),
        reason: 'v2.1: no fixed 1200 ms; measure instead');
  });

  test('ack timeout scales with measured median, clamped 2s..10s', () async {
    final router = ServiceRouter(
      cloud: _TimedService(const Duration(milliseconds: 300)),
      offline: _TimedService(Duration.zero),
      connectivity: _FakeConnectivity(true),
      ackTimeout: const Duration(milliseconds: 1200),
    );
    await router.startSession(cloudConsent: true);
    await router.completeUtterance(cloudConsent: true); // records ~300 ms
    // 3 x ~300 ms = ~900 ms -> clamped to the 2 s floor.
    expect(router.ackTimeout, const Duration(seconds: 2));
  });


}

class _TimedService implements SpeechTranslationService {
  _TimedService(this.delay);
  final Duration delay;
  int started = 0;

  @override
  Future<void> start(SessionConfig cfg) async => started++;

  @override
  void addFrame(Uint8List pcm) {}

  @override
  Future<TranscriptResult> finishUtterance() async {
    await Future<void>.delayed(delay);
    return const TranscriptResult(raw: 'r', normalized: 'R.', candidates: ['R.'], confidence: 0.9);
  }

  @override
  Future<Uint8List?> synthesize(String text) async => null;

  @override
  Future<void> close() async {}
}
