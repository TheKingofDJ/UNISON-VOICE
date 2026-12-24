import 'dart:typed_data';

import '../controller/talk_controller.dart';
import 'speech_translation_service.dart';
import 'cloud_service.dart';
import 'connectivity.dart';
import 'offline_service.dart';
import 'phrase_matcher.dart';
import 'service_router.dart';

/// Production wiring: the real router over the cloud protocol and the
/// offline engine. Fake backends on both sides until the real models are
/// plugged in (ASR_BACKEND=fake etc., see docs/plugging-in-models.md).
const _serverHost = 'localhost:8000';

TalkController defaultTalkController() {
  final cloud = CloudSpeechTranslationService(
    socket: WebSocketConnection(),
    serverUri: () => Uri.parse('ws://$_serverHost/ws/translate'),
  );
  final offline = OfflineSpeechTranslationService(
    matcher: PhraseMatcher(
      phrases: const [
        'Ich brauche Hilfe',
        'Zwei Brötchen bitte',
        'Ich möchte einen Termin vereinbaren',
      ],
      vocabulary: const ['Hilfe', 'Brötchen', 'Termin', 'Arzt'],
    ),
    tts: SystemVoiceTts(),
  );
  final router = ServiceRouter(
    cloud: cloud,
    offline: offline,
    connectivity: buildProbe(Uri.parse('http://$_serverHost/health')),
    ackTimeout: const Duration(milliseconds: 1200), // v3 ACK guard (configurable)
  );
  return TalkController(router: router, cloudConsent: true);
}

/// Placeholder for the platform system voice (flutter_tts wiring lands with
/// the platform audio phase); the web demo needs no audio to show the flow.
class SystemVoiceTts implements SpeechOutput {
  @override
  Future<Uint8List?> synthesizeWav(String text) async => null;
}
