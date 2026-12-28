import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/amplitude_endpointer.dart';

/// Feeds `frames` amplitude samples of 96 ms each (one VAD-equivalent frame).
List<bool> feed(AmplitudeEndpointer ep, List<double> amplitudes,
    {int frameMs = 96}) {
  return [for (final a in amplitudes) ep.feed(a, frameMs)];
}

void main() {
  test('speech then 1.2 s pause fires speech-end once', () {
    final ep = AmplitudeEndpointer();
    final loud = List<double>.filled(5, 0.5); // 480 ms speech
    final silence = List<double>.filled(14, 0.0); // 1344 ms silence
    final events = feed(ep, [...loud, ...silence]);
    expect(events.where((e) => e).length, 1, reason: 'exactly one speech-end');
    expect(ep.inSpeech, isFalse);
  });

  test('short pause does not cut the utterance (dysarthric pauses)', () {
    final ep = AmplitudeEndpointer();
    final sequence = <double>[
      ...List<double>.filled(5, 0.5), // speech
      ...List<double>.filled(5, 0.0), // 480 ms pause < 1200 ms
      ...List<double>.filled(5, 0.5), // speech continues
    ];
    expect(feed(ep, sequence).any((e) => e), isFalse,
        reason: 'a 480 ms pause must not end the utterance');
    expect(ep.inSpeech, isTrue);
  });

  test('blips below the minimum speech duration are ignored', () {
    final ep = AmplitudeEndpointer(minSpeechMs: 120);
    // One voiced frame (96 ms) then a long pause -> no speech-end event.
    final events = feed(ep, [0.5, ...List<double>.filled(16, 0.0)]);
    expect(events.any((e) => e), isFalse,
        reason: '96 ms < 120 ms minimum speech');
  });

  test('configurable pause: 800 ms and 2000 ms both respected', () {
    final short = AmplitudeEndpointer(pauseMs: 800);
    final events = feed(short,
        [...List<double>.filled(3, 0.5), ...List<double>.filled(10, 0.0)]);
    expect(events.any((e) => e), isTrue, reason: '800 ms pause ends the utterance');

    final long = AmplitudeEndpointer(pauseMs: 2000);
    final events2 = feed(long,
        [...List<double>.filled(3, 0.5), ...List<double>.filled(14, 0.0)]);
    expect(events2.any((e) => e), isFalse, reason: '1344 ms < 2000 ms pause');
  });

  test('forceEnd ends the utterance immediately (hold-to-talk release)', () {
    final ep = AmplitudeEndpointer();
    feed(ep, [0.5, 0.5]);
    expect(ep.forceEnd(), isTrue);
    expect(ep.inSpeech, isFalse);
  });

  test('reset clears the internal clock', () {
    final ep = AmplitudeEndpointer();
    feed(ep, List<double>.filled(10, 0.0));
    ep.reset();
    expect(ep.inSpeech, isFalse);
    // After reset, a fresh pause window applies; speech must exceed the
    // 120 ms minimum (3 frames = 288 ms) for the end to fire.
    final events = feed(ep, [...List<double>.filled(3, 0.5), ...List<double>.filled(13, 0.0)]);
    expect(events.any((e) => e), isTrue);
  });
}
