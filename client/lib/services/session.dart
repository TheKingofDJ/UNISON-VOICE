import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;

import '../controller/talk_controller.dart';
import 'amplitude_endpointer.dart';
import 'api_config.dart';
import 'audio_capture.dart';
import 'cloud_service.dart';
import 'connectivity.dart';
import 'latency_log.dart';
import 'offline_service.dart';
import 'phrase_matcher.dart';
import 'record_capture.dart';
import 'service_router.dart';
import 'system_voice_tts.dart';

/// Off unless built with --dart-define=UNISON_LATENCY_REPORT=true: prints the
/// Z-04 report after each turn. One log per app run, across Talk screens.
final _latencyLog = const bool.fromEnvironment('UNISON_LATENCY_REPORT')
    ? LatencyLog(onReport: (report) => debugPrint('unison_latency ${jsonEncode(report)}'))
    : null;

/// Production wiring: the real router over the cloud protocol and the
/// offline engine. Fake backends on both sides until the real models are
/// plugged in (ASR_BACKEND=fake etc., see docs/plugging-in-models.md).
TalkController defaultTalkController({
  bool cloudConsent = true,
  String deviceToken = '',
  List<String> glossary = const [],
  List<Map<String, String>> correctionPairs = const [],
  int pauseMs = 1200,
  AudioCapture? capture,
  Future<String?> Function()? wsTicket,
}) {
  final cloud = CloudSpeechTranslationService(
    socket: WebSocketConnection(),
    serverUri: () => wsTranslateUrl,
    ticket: wsTicket,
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
  return TalkController(
    router: router,
    cloudConsent: cloudConsent,
    capture: capture ?? RecordAudioCapture(),
    endpointer: AmplitudeEndpointer(pauseMs: router.endpointerPauseMs),
    latency: _latencyLog,
  );
}
