/// One interface, two engines (Architecture v2.1 §2.5): the UI talks to this
/// abstraction only; cloud and offline implementations sit behind it.
library;

import 'dart:typed_data';

class SessionConfig {
  const SessionConfig({
    required this.deviceToken,
    required this.cloudConsent,
    this.glossary = const [],
    this.correctionPairs = const [],
  });

  final String deviceToken;
  final bool cloudConsent;
  final List<String> glossary;
  final List<Map<String, String>> correctionPairs;
}

class TranscriptResult {
  const TranscriptResult({
    required this.raw,
    required this.normalized,
    required this.candidates,
    required this.confidence,
    required this.prefetchedWav,
  });

  final String raw;
  final String normalized;
  final List<String> candidates;
  final double confidence;

  /// Pre-fetched candidate-1 WAV held silently in RAM; played only after the
  /// user confirms (never auto-played, EU AI Act Art. 14).
  final Uint8List? prefetchedWav;
}

abstract interface class SpeechTranslationService {
  Future<void> start(SessionConfig cfg);

  /// Streams one PCM frame (16 kHz mono s16le, 100–200 ms).
  void addFrame(Uint8List pcm);

  /// Ends the utterance and returns the transcript result
  /// (cloud: utterance_end → transcript_result; offline: local pipeline).
  Future<TranscriptResult> finishUtterance();

  /// Synthesizes an alternative candidate; returns WAV bytes or null.
  Future<Uint8List?> synthesize(String text);

  Future<void> close();
}

/// Connectivity probe abstraction so the router is testable.
abstract interface class ConnectivityProbe {
  Future<bool> isOnline();
}
