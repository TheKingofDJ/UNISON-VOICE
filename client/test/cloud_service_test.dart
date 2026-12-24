import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/cloud_service.dart';
import 'package:unison_voice/services/speech_translation_service.dart';

class _FakeSocket implements SocketConnection {
  final List<dynamic> sent = [];
  final List<void Function(dynamic)> dataListeners = [];
  bool open = true;

  @override
  Future<void> connect(Uri uri) async {}

  @override
  void send(dynamic data) => sent.add(data);

  @override
  Stream<dynamic> get messages => Stream.fromIterable(const []);

  @override
  Future<void> close() async => open = false;
}

SessionConfig _cfg() => SessionConfig(
      deviceToken: 'a' * 64,
      cloudConsent: true,
      glossary: ['Brötchen'],
      correctionPairs: const [{'raw': 'arzt gegangen', 'intended': 'zum Arzt gegangen'}],
    );

void main() {
  test('start sends session_start with token and consent', () async {
    final socket = _FakeSocket();
    final service = CloudSpeechTranslationService(socket: socket);
    await service.start(_cfg());
    final sent = socket.sent.whereType<String>().map((s) => jsonDecode(s) as Map<String, dynamic>).toList();
    final start = sent.firstWhere((m) => m['type'] == 'session_start');
    expect(start['device_token'], 'a' * 64);
    expect(start['cloud_consent'], isTrue);
    expect(start['glossary'], ['Brötchen']);
    expect(start['correction_pairs'], isNotEmpty);
  });

  test('utterance_end returns parsed transcript result and WAV', () async {
    final socket = _FakeSocket();
    final service = CloudSpeechTranslationService(socket: socket);
    await service.start(_cfg());

    // Simulate server replies.
    final wav = Uint8List.fromList([...utf8.encode('RIFF....WAVE'), ...List.filled(16, 0)]);
    Future(() {
      socket.dataListeners.add((_) {});
      service.handleServerMessage(jsonEncode({
        'type': 'transcript_result',
        'raw': 'ich bin roh',
        'normalized': 'Ich bin roh.',
        'candidates': ['Ich bin roh.', 'A', 'B'],
        'confidence': 0.8,
        'has_prefetched_audio': true,
        'latency_ms': {'asr': 1, 'llm': 2, 'tts': 3},
      }));
      service.handleServerBinary(wav);
    });

    final result = await service.finishUtterance();
    expect(result.raw, 'ich bin roh');
    expect(result.normalized, 'Ich bin roh.');
    expect(result.candidates.length, 3);
    expect(result.confidence, 0.8);
    expect(result.prefetchedWav, isNotNull);
    expect(result.prefetchedWav!.sublist(0, 4), utf8.encode('RIFF'));
  });

  test('synthesize sends text and returns WAV', () async {
    final socket = _FakeSocket();
    final service = CloudSpeechTranslationService(socket: socket);
    await service.start(_cfg());
    final wavBytes = Uint8List.fromList(List.generate(32, (i) => i));
    Future(() {
      service.handleServerBinary(wavBytes);
      service.handleServerMessage(jsonEncode({'type': 'tts_end', 'latency_ms': 5}));
    });
    final wav = await service.synthesize('Alternative zwei');
    expect(wav, wavBytes);
    final sent = socket.sent.whereType<String>().map((s) => jsonDecode(s) as Map<String, dynamic>).toList();
    final synth = sent.firstWhere((m) => m['type'] == 'synthesize');
    expect(synth['text'], 'Alternative zwei');
  });

  test('frames are sent as binary after consent', () async {
    final socket = _FakeSocket();
    final service = CloudSpeechTranslationService(socket: socket);
    await service.start(_cfg());
    service.addFrame(Uint8List.fromList([1, 2, 3]));
    expect(socket.sent.whereType<Uint8List>(), isNotEmpty);
  });
}
