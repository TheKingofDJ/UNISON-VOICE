import 'dart:typed_data';

import 'phrase_matcher.dart';
import 'speech_translation_service.dart';

/// Speech output abstraction: fake/system voice now; sherpa_onnx 2.0.2
/// (Apache-2.0) + de_DE-thorsten-medium later (Architecture v3).
abstract interface class SpeechOutput {
  /// Speaks the text and returns the audio as WAV bytes (or null when the
  /// platform plays directly without returning audio).
  Future<Uint8List?> synthesizeWav(String text);

  /// Stops an in-flight platform voice immediately (Z-20).
  Future<void> stop();
}

/// Offline engine: same client interface as the cloud path (Architecture
/// v2.1 §3). MVP offline is reduced: fake ASR now (whisper.cpp later),
/// phrase-matcher normalization, no language model on the device.
class OfflineSpeechTranslationService implements SpeechTranslationService {
  OfflineSpeechTranslationService({
    required PhraseMatcher matcher,
    required SpeechOutput tts,
    OfflineAsr? asr,
  })  : _matcher = matcher,
        _tts = tts,
        _asr = asr ?? FakeOfflineAsr();

  final PhraseMatcher _matcher;
  final SpeechOutput _tts;
  final OfflineAsr _asr;

  final List<String> _rawTranscripts = [];

  /// Live transcript while listening (speech detected); null before speech.
  /// The real whisper.cpp binding will stream partial hypotheses here.
  String? _liveTranscript;
  String? get liveTranscript => _liveTranscript;

  @override
  Future<void> start(SessionConfig cfg) async {
    _rawTranscripts.clear();
    _liveTranscript = null;
  }

  @override
  void addFrame(Uint8List pcm) {
    // The fake ASR derives its transcript from frame content; the real
    // whisper.cpp binding will accumulate audio here instead.
    _rawTranscripts.add('frame${_rawTranscripts.length}');
    _liveTranscript = _asr.transcribe(_rawTranscripts.length);
  }

  @override
  Future<TranscriptResult> finishUtterance() async {
    final raw = _rawTranscripts.isEmpty ? '' : _asr.transcribe(_rawTranscripts.length);
    final candidates = await _matcher.match(raw);
    final normalized = candidates.isNotEmpty ? candidates.first : raw;
    return TranscriptResult(
      raw: raw,
      normalized: normalized,
      candidates: candidates,
      confidence: candidates.isEmpty ? 0.0 : 0.6,
    );
  }

  @override
  Future<Uint8List?> synthesize(String text) => _tts.synthesizeWav(text);

  /// Stops the platform voice (Stop/Cancel while it speaks).
  Future<void> stopPlayback() => _tts.stop();

  @override
  Future<void> close() async {}
}

/// Offline ASR abstraction: fake now, whisper.cpp (ggml-base/q5_1) later.
abstract class OfflineAsr {
  String transcribe(int frameCount);
}

class FakeOfflineAsr extends OfflineAsr {
  static const _samples = ['ich brauche hilfe', 'zwei brötchen bitte', 'termin vereinbaren'];

  @override
  String transcribe(int frameCount) => _samples[frameCount % _samples.length];
}
