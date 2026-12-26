import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:unison_voice/services/api_config.dart' show apiBaseUrl;
import 'package:unison_voice/services/cloud_service.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Integration: the real cloud protocol client against the real local server
/// (native uvicorn with fake backends). Skips when no server is running so
/// `flutter test` stays green offline.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cloud service completes the v2.1 round trip against the native server',
      () async {
    final socket = WebSocketConnection();
    final service = CloudSpeechTranslationService(
      socket: socket,
      serverUri: () => Uri.parse('ws://localhost:8000/ws/translate'),
    );

    try {
      await service.start(SessionConfig(
        deviceToken: 'c' * 64,
        cloudConsent: true,
        glossary: ['Brötchen'],
      ));
    } catch (_) {
      // Loud, visible skip: an invisible no-op hides a broken integration.
      // ignore: avoid_print
      print('SKIP integration_native_server_test: no server on $apiBaseUrl — start uvicorn to run it.');
      return;
    }

    try {
      // Stream two 100 ms frames, then end the utterance.
      service.addFrame(Uint8List.fromList(List.generate(3200, (i) => i % 256)));
      service.addFrame(Uint8List.fromList(List.generate(3200, (i) => i % 256)));

      final result = await service.finishUtterance().timeout(const Duration(seconds: 10));
      expect(result.raw, isNotEmpty);
      expect(result.normalized, isNotEmpty);
      expect(result.candidates.length, lessThanOrEqualTo(3));
      expect(result.confidence, inInclusiveRange(0, 1));

      // v2.1: audio only after confirmation, via the synthesize round trip.
      final wav = await service.synthesize('Kann ich bitte zwei Brötchen haben')
          .timeout(const Duration(seconds: 10));
      expect(wav, isNotNull);
      expect(wav!.sublist(0, 4), 'RIFF'.codeUnits);
    } finally {
      await service.close();
    }
  }, timeout: const Timeout(Duration(seconds: 30)));
}
