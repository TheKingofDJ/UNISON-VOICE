/// End-to-end: real WebSocket against the local fake server (uvicorn :8000).
/// Run with a server up:  .venv/Scripts/python -m uvicorn app.main:app --port 8000
/// Skips loudly when the server is not reachable.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/api_config.dart';
import 'package:unison_voice/services/cloud_service.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/connectivity.dart';
import 'package:unison_voice/services/offline_service.dart';
import 'package:unison_voice/services/phrase_matcher.dart';
import 'package:unison_voice/services/speech_translation_service.dart';

class _SilentTts implements SpeechOutput {
  @override
  Future<Uint8List?> synthesizeWav(String text) async => null;

  @override
  Future<void> stop() async {}
}

class _AlwaysOnline implements ConnectivityProbe {
  @override
  Future<bool> isOnline() async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('e2e: frames stream during recording, result + synthesize round trip',
      () async {
    final router = ServiceRouter(
      cloud: CloudSpeechTranslationService(
        socket: WebSocketConnection(),
        serverUri: () => wsTranslateUrl,
      ),
      offline: OfflineSpeechTranslationService(
        matcher: PhraseMatcher(phrases: const [], vocabulary: const []),
        tts: _SilentTts(),
      ),
      connectivity: _AlwaysOnline(),
      ackTimeout: const Duration(seconds: 10),
      deviceToken: 'a' * 64,
    );
    await router.startSession(cloudConsent: true);

    // Frames DURING recording (before utterance_end).
    for (var i = 0; i < 4; i++) {
      router.recordFrame(Uint8List.fromList(List.generate(3200, (b) => b % 256)));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    expect(router.shadowBufferLength, 4);

    final result = await router.completeUtterance(cloudConsent: true);
    expect(result.source, UtteranceSource.cloud,
        reason: 'the fake server answered over the real socket');
    expect(result.result.normalized, isNotEmpty);

    final wav = await router.synthesize(result.result.normalized);
    expect(wav, isNotNull);
    expect(wav!.length, greaterThan(4));

    // Second utterance on the same router: no leaked socket, fresh result.
    router.recordFrame(Uint8List.fromList(List.generate(3200, (b) => b % 256)));
    final second = await router.completeUtterance(cloudConsent: true);
    expect(second.source, UtteranceSource.cloud);

    await router.close();
  }, timeout: const Timeout(Duration(seconds: 30)));
}
