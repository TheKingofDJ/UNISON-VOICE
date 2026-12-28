/// Interim hands-free endpointing on PCM amplitude. The `vad` package loads
/// its runtime from an external GitHub-Pages URL (verified 25.12.2026) and is
/// therefore blocked; a self-hosted Silero integration replaces this class
/// (see docs/handover-tasks.md). Hold-to-talk remains the primary mode and
/// does not use endpointing at all.
class AmplitudeEndpointer {
  AmplitudeEndpointer({
    this.pauseMs = 1200,
    this.minSpeechMs = 120,
    this.speechThreshold = 0.06,
    this.noiseFloor = 0.02,
  });

  /// End-of-speech pause (Z-27): 0.8–2.0 s, default 1.2 s.
  final int pauseMs;
  final int minSpeechMs;
  final double speechThreshold;
  final double noiseFloor;

  bool _inSpeech = false;
  int? _speechStartMs;
  int _lastVoiceMs = 0;
  int _clockMs = 0;

  bool get inSpeech => _inSpeech;

  /// Feed one amplitude sample with the frame duration it covers.
  /// Returns true exactly when a speech-end fires (utterance complete).
  bool feed(double amplitude, int frameMs) {
    _clockMs += frameMs;
    final voiced = amplitude > speechThreshold;
    if (voiced) {
      _lastVoiceMs = _clockMs;
      if (!_inSpeech) {
        _inSpeech = true;
        _speechStartMs = _clockMs;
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
  }
}
