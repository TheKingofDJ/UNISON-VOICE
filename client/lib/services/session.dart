import 'package:flutter/foundation.dart' show kIsWeb;

import '../controller/talk_controller.dart';
import 'amplitude_endpointer.dart';
import 'api_config.dart';
import 'cloud_service.dart';
import 'connectivity.dart';
import 'offline_service.dart';
import 'phrase_matcher.dart';
import 'audio_capture.dart';
import 'record_capture.dart';
import 'service_router.dart';
import 'system_voice_tts.dart';

/// Production wiring: the real router over the cloud protocol and the
/// offline engine. Fake backends on both sides until the real models are
/// plugged in (ASR_BACKEND=fake etc., see docs/plugging-in-models.md).
TalkController defaultTalkController({
  bool cloudConsent = true,
  String deviceToken = '',
  List<String> glossary = const [],
  List<Map<String, String>> correctionPairs = const [],
  int pauseMs = 1200,
}) {
  final cloud = CloudSpeechTranslationService(
    socket: WebSocketConnection(),
    serverUri: () => wsTranslateUrl,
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
    tts: PlatformSystemVoiceTts(),
  );
  final router = ServiceRouter(
    cloud: cloud,
    offline: offline,
    connectivity: buildProbe(healthUrl),
    ackTimeout: const Duration(milliseconds: 1200), // v3 ACK guard (configurable)
    deviceToken: deviceToken,
    glossary: glossary,
    correctionPairs: correctionPairs,
    endpointerPauseMs: pauseMs,
  );
  // Mic capture per platform: the record package has no web implementation,
  // so the browser keeps the synthetic source until the getUserMedia capture
  // lands (handover task 7c). Mobile uses the real microphone.
  final AudioCapture capture = kIsWeb ? SyntheticAudioCapture() : RecordAudioCapture();
  return TalkController(
    router: router,
    cloudConsent: cloudConsent,
    capture: capture,
    endpointer: AmplitudeEndpointer(pauseMs: router.endpointerPauseMs),
  );
}
