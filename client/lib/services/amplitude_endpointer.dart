import 'dart:math';

/// Ends an utterance after a pause, judged by the RMS level of the mic frames.
/// Chosen over the `vad` package, which loads its runtime from an external
/// GitHub-Pages URL (verified 25.12.2026) and is therefore blocked.
///
/// The room's noise level is learned from the frames. Whenever that is
/// uncertain this class does NOT end the turn: cutting a speaker off is worse
/// than having to release the button, which always ends it as well.
class AmplitudeEndpointer {
  AmplitudeEndpointer({
    this.pauseMs = 1200,
    this.minSpeechMs = 120,
    this.minSpeechLevel = 0.012,
  });

  /// End-of-speech pause (Z-27): 0.8–2.0 s, default 1.2 s.
  final int pauseMs;
  final int minSpeechMs;

  /// Quietest RMS level taken for speech in a silent room (no auto gain).
  final double minSpeechLevel;

  /// Speech is at least this much louder than the room (about 10 dB).
  static const _speechOverNoise = 3.0;

  /// A turn may start with speech, so its first frame is no proof of noise.
  static const _maxFirstNoise = 0.02;

  /// Per second, and only outside speech: a long vowel is not room noise.
  static const _noiseRise = 1.5;

  double? _noise;

  bool _inSpeech = false;
  int? _speechStartMs;
  int _lastVoiceMs = 0;
  int _clockMs = 0;

  bool get inSpeech => _inSpeech;

  /// Feed one amplitude sample with the frame duration it covers.
  /// Returns true exactly when a speech-end fires (utterance complete).
  bool feed(double amplitude, int frameMs) {
    _clockMs += frameMs;
    final voiced = amplitude > _speechLevel(amplitude, frameMs);
    if (voiced) {
      _lastVoiceMs = _clockMs;
      if (!_inSpeech) {
        _inSpeech = true;
        _speechStartMs = _clockMs - frameMs; // this frame is speech, too
      }
      return false;
    }
    if (!_inSpeech) return false;
    final pauseSoFar = _clockMs - _lastVoiceMs;
    final speechLength = (_lastVoiceMs - (_speechStartMs ?? _lastVoiceMs));
    if (pauseSoFar >= pauseMs) {
      _inSpeech = false;
      // Ignore blips shorter than the minimum speech duration.
      return speechLength >= minSpeechMs;
    }
    return false;
  }

  double _speechLevel(double amplitude, int frameMs) {
    // Exact zeros come from a starting or gated mic and say nothing.
    if (amplitude > 0) {
      final noise = _noise;
      if (noise == null) {
        _noise = min(amplitude, _maxFirstNoise);
      } else if (amplitude < noise) {
        _noise = amplitude;
      } else if (!_inSpeech) {
        _noise = min(amplitude, noise * pow(_noiseRise, frameMs / 1000));
      }
    }
    return max(minSpeechLevel, (_noise ?? 0) * _speechOverNoise);
  }

  /// Force-end the current utterance (hold-to-talk release).
  bool forceEnd() {
    final was = _inSpeech;
    _inSpeech = false;
    _speechStartMs = null;
    return was;
  }

  void reset() {
    _inSpeech = false;
    _speechStartMs = null;
    _lastVoiceMs = 0;
    _clockMs = 0;
    _noise = null;
  }
}
