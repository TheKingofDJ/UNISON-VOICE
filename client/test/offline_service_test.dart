import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/offline_service.dart';
import 'package:unison_voice/services/phrase_matcher.dart';
import 'package:unison_voice/services/speech_translation_service.dart';

class _CapturingTts implements SpeechOutput {
  String? spoken;

  @override
  Future<Uint8List?> synthesizeWav(String text) async {
    spoken = text;
    return Uint8List.fromList(utf8.encode('RIFF-fake'));
  }

  @override
  Future<void> stop() async {}
}

void main() {
  test('offline utterance: frames -> fake ASR -> phrase matcher -> candidates', () async {
    final tts = _CapturingTts();
    final service = OfflineSpeechTranslationService(
      matcher: PhraseMatcher(
        phrases: ['Ich brauche Hilfe', 'Zwei Brötchen bitte'],
        vocabulary: ['Hilfe', 'Brötchen'],
      ),
      tts: tts,
    );
    await service.start(const SessionConfig(deviceToken: '', cloudConsent: false));
    service.addFrame(Uint8List.fromList(List.generate(3200, (i) => i % 256)));

    final result = await service.finishUtterance();
    expect(result.raw, isNotEmpty, reason: 'fake ASR provides a raw transcript');
    expect(result.candidates.length, lessThanOrEqualTo(3));
    expect(result.confidence, lessThanOrEqualTo(1.0));
  });

  test('synthesize speaks through the offline TTS and returns WAV', () async {
    final tts = _CapturingTts();
    final service = OfflineSpeechTranslationService(
      matcher: PhraseMatcher(phrases: const [], vocabulary: const []),
      tts: tts,
    );
    await service.start(const SessionConfig(deviceToken: '', cloudConsent: false));
    final wav = await service.synthesize('Ich brauche Hilfe');
    expect(tts.spoken, 'Ich brauche Hilfe');
    expect(wav, isNotNull);
  });
}
