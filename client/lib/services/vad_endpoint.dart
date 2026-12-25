import 'dart:typed_data';

import 'package:vad/src/vad_handler_base.dart';

/// Maps the user-configurable pause to Silero VAD parameters and re-emits
/// the handler's events (Architecture v2.1 §5: threshold 0.4–0.5, minimum
/// speech 100–150 ms, end-of-speech pause 0.8–2.0 s, default 1.2 s).
/// One VAD frame = 1536 samples @ 16 kHz ≈ 96 ms.
class VadEndpointController {
  VadEndpointController({
    required VadHandlerBase handler,
    this.pauseMs = 1200,
    this.minSpeechMs = 120,
    double speechThreshold = 0.45,
  }) : _handler = handler,
       _speechThreshold = speechThreshold;

  final VadHandlerBase _handler;
  final int pauseMs;
  final int minSpeechMs;
  final double _speechThreshold;

  static const int frameSamples = 1536;
  static const int sampleRate = 16000;

  /// Milliseconds one VAD frame covers.
  static double get frameMs => frameSamples * 1000 / sampleRate; // 96 ms

  /// Pause length (0.8–2.0 s) expressed in redemption frames.
  int get redemptionFrames => (pauseMs / frameMs).ceil();

  /// Minimum speech duration (100–150 ms) in frames; short words like "Ja"
  /// must survive (v2.1: v1's 250 ms dropped them).
  int get minSpeechFrames => (minSpeechMs / frameMs).ceil();

  bool _started = false;

  /// Streams re-exposed for the session layer.
  Stream<void> get onSpeechStart => _handler.onSpeechStart;
  Stream<List<double>> get onSpeechEnd => _handler.onSpeechEnd;
  Stream<String> get onError => _handler.onError;

  void start() {
    if (_started) return;
    _started = true;
    _handler.startListening(
      positiveSpeechThreshold: _speechThreshold,
      negativeSpeechThreshold: _speechThreshold - 0.15,
      redemptionFrames: redemptionFrames,
      minSpeechFrames: minSpeechFrames,
      frameSamples: frameSamples,
    );
  }

  void stop() {
    if (!_started) return;
    _started = false;
    _handler.stopListening();
  }

  void dispose() {
    stop();
    _handler.dispose();
  }
}

/// RMS amplitude (0..1) of a 16 kHz mono s16le PCM frame — drives the
/// waveform while listening.
double amplitudeOfPcm(Uint8List pcm) {
  if (pcm.isEmpty) return 0;
  var sumSquares = 0;
  var count = 0;
  for (var i = 0; i + 1 < pcm.length; i += 2) {
    final sample = (pcm[i] | (pcm[i + 1] << 8)).toSigned(16);
    sumSquares += sample * sample;
    count++;
  }
  if (count == 0) return 0;
  final rms = (sumSquares / count).abs().toDouble();
  return (rms / 32768).clamp(0.0, 1.0);
}
