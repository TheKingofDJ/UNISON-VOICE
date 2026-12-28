import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/cloud_service.dart';
import 'package:unison_voice/services/speech_translation_service.dart';

class _FakeSocket implements SocketConnection {
  final List<dynamic> sent = [];
  final List<Uri> connectedTo = [];
  final incoming = StreamController<dynamic>.broadcast();
  final List<void Function(dynamic)> dataListeners = [];
  bool open = true;

  @override
  Future<void> connect(Uri uri) async => connectedTo.add(uri);

  @override
  void send(dynamic data) => sent.add(data);

  @override
  Stream<dynamic> get messages => incoming.stream;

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

  test('each session connects with a fresh ticket', () async {
    final socket = _FakeSocket();
    var issued = 0;
    final service = CloudSpeechTranslationService(
      socket: socket,
      serverUri: () => Uri.parse('ws://localhost:8000/ws/translate'),
      ticket: () async => 'T-${++issued}',
    );
    await service.start(_cfg());
    await service.start(_cfg());
    expect(socket.connectedTo.map((u) => u.toString()), [
      'ws://localhost:8000/ws/translate?ticket=T-1',
      'ws://localhost:8000/ws/translate?ticket=T-2',
    ]);
  });

  test('a socket closed while speaking fails the turn at once, the next works', () async {
    final socket = _FakeSocket();
    final service = CloudSpeechTranslationService(socket: socket);
    await service.start(_cfg());
    socket.incoming.addError(ServerErrorException('socket_closed'));
    await pumpEventQueue();
    await expectLater(service.finishUtterance().timeout(const Duration(seconds: 1)),
        throwsA(isA<ServerErrorException>()));

    await service.start(_cfg());
    final result = service.finishUtterance();
    service.handleServerMessage(jsonEncode({
      'type': 'transcript_result', 'raw': 'r', 'normalized': 'n',
      'candidates': <String>[], 'confidence': 0.5,
    }));
    expect((await result).normalized, 'n');
  });

  test('without a ticket the device token is the fallback', () async {
    final socket = _FakeSocket();
    final service = CloudSpeechTranslationService(
      socket: socket,
      serverUri: () => Uri.parse('ws://localhost:8000/ws/translate'),
      ticket: () async => null,
    );
    await service.start(_cfg());
    expect(socket.connectedTo.single.toString(), 'ws://localhost:8000/ws/translate');
    expect(jsonDecode(socket.sent.first as String)['device_token'], 'a' * 64);
  });

  test('utterance_end returns parsed transcript result and WAV', () async {
    final socket = _FakeSocket();
    final service = CloudSpeechTranslationService(socket: socket);
    await service.start(_cfg());

    Future(() {
      service.handleServerMessage(jsonEncode({
        'type': 'transcript_result',
        'raw': 'ich bin roh',
        'normalized': 'Ich bin roh.',
        'candidates': ['Ich bin roh.', 'A', 'B'],
        'confidence': 0.8,
        'latency_ms': {'asr': 1, 'llm': 2},
      }));
    });

    final result = await service.finishUtterance();
    expect(result.raw, 'ich bin roh');
    expect(result.normalized, 'Ich bin roh.');
    expect(result.candidates.length, 3);
    expect(result.confidence, 0.8);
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

  test('a second utterance returns the SECOND transcript, not the first',
      () async {
    final socket = _FakeSocket();
    final service = CloudSpeechTranslationService(socket: socket);
    await service.start(_cfg());

    service.handleServerMessage(jsonEncode({
      'type': 'transcript_result',
      'raw': 'erste',
      'normalized': 'Erste.',
      'candidates': ['Erste.'],
      'confidence': 0.8,
    }));
    final first = await service.finishUtterance();
    expect(first.raw, 'erste');

    service.handleServerMessage(jsonEncode({
      'type': 'transcript_result',
      'raw': 'zweite',
      'normalized': 'Zweite.',
      'candidates': ['Zweite.'],
      'confidence': 0.9,
    }));
    final second = await service.finishUtterance();
    expect(second.raw, 'zweite');
  });

  test('a second synthesize returns the SECOND audio, not the first',
      () async {
    final socket = _FakeSocket();
    final service = CloudSpeechTranslationService(socket: socket);
    await service.start(_cfg());
    final firstWav = Uint8List.fromList([1]);
    final secondWav = Uint8List.fromList([2]);

    service.handleServerBinary(firstWav);
    service.handleServerMessage(jsonEncode({'type': 'tts_end'}));
    await service.synthesize('erste');

    Future(() {
      service.handleServerBinary(secondWav);
      service.handleServerMessage(jsonEncode({'type': 'tts_end'}));
    });
    final second = await service.synthesize('zweite');
    expect(second, secondWav);
  });

  test('a server error fails the pending utterance immediately, not by timeout',
      () async {
    final socket = _FakeSocket();
    final service = CloudSpeechTranslationService(socket: socket);
    await service.start(_cfg());

    final pending = service.finishUtterance();
    service.handleServerMessage(
        jsonEncode({'type': 'error', 'code': 'consent_required'}));
    await expectLater(pending, throwsA(anything));
  });

  test('a server error fails a pending synthesize immediately', () async {
    final socket = _FakeSocket();
    final service = CloudSpeechTranslationService(socket: socket);
    await service.start(_cfg());

    final pending = service.synthesize('Hallo');
    service.handleServerMessage(
        jsonEncode({'type': 'error', 'code': 'tts_failed'}));
    await expectLater(pending, throwsA(anything));
  });
}
