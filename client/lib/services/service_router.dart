import 'dart:async';
import 'dart:typed_data';

import 'offline_service.dart';
import 'service_router_protocol.dart';
import 'speech_translation_service.dart';

enum UtteranceSource { cloud, offline, offlineFallback }

class RoutedUtterance {
  const RoutedUtterance({required this.result, required this.source});
  final TranscriptResult result;
  final UtteranceSource source;
}

/// Chooses cloud or offline per utterance (Architecture v2.1 §3 router) and
/// implements the v3 dual-buffer shadow recording: while streaming online, a
/// local RAM copy of the active utterance is kept; if the cloud does not
/// deliver a result within [ackTimeout], the buffered audio is re-run offline.
class ServiceRouter implements ServiceRouterProtocol {
  ServiceRouter({
    required SpeechTranslationService cloud,
    required SpeechTranslationService offline,
    required ConnectivityProbe connectivity,
    this.deviceToken = '',
    this.glossary = const [],
    this.correctionPairs = const [],
    this.endpointerPauseMs = 1200,
  })  : _cloud = cloud,
        _offline = offline,
        _connectivity = connectivity;

  final SpeechTranslationService _cloud;
  final SpeechTranslationService _offline;
  final ConnectivityProbe _connectivity;

  /// Glossary terms and released correction pairs for the session
  /// (Z-14/Z-15): the cloud pipeline biases recognition and normalization.
  final List<String> glossary;
  final List<Map<String, String>> correctionPairs;

  /// End-of-speech pause from the settings screen (Z-27, 0.8–2.0 s); the
  /// session wiring hands it to the AmplitudeEndpointer.
  final int endpointerPauseMs;

  /// Device token for session_start; injected once onboarding exists.
  final String deviceToken;

  final List<Uint8List> _shadow = [];

  /// The completed turn's audio, kept with its result until it is saved
  /// (confirmation), discarded (cancel), or a new turn begins.
  Uint8List? _turnPcm;

  // v2.1 §16: the offline-cutover timeout is measured against real server
  // response times, not fixed. Before any measurement the constructor's
  // guard applies (session.dart: generous; tests: short).
  static const _defaultAckTimeout = Duration(seconds: 10);
  final List<Duration> _cloudLatencies = [];

  /// Current ACK guard: clamp(3 × median cloud latency, 2 s, 10 s).
  Duration get ackTimeout {
    if (_cloudLatencies.isEmpty) return _defaultAckTimeout;
    final sorted = List.of(_cloudLatencies)..sort((a, b) => a.compareTo(b));
    final median = sorted[sorted.length ~/ 2];
    final scaled = median * 3;
    if (scaled < const Duration(seconds: 2)) return const Duration(seconds: 2);
    if (scaled > const Duration(seconds: 10)) return const Duration(seconds: 10);
    return scaled;
  }

  int get shadowBufferLength => _shadow.length;

  SpeechTranslationService? _active;

  /// The cloud was tried for this turn and failed.
  bool _cloudFailed = false;

  /// Records one frame into the shadow buffer and forwards it to the active
  /// engine while it streams (cloud frames flow DURING recording, not only
  /// after the button is released).
  void recordFrame(Uint8List pcm) {
    _shadow.add(pcm);
    if (identical(_active, _cloud)) _cloud.addFrame(pcm);
  }

  /// Selects the engine for this session and starts it with the session
  /// config (consent gate, connectivity check).
  @override
  Future<void> startSession({required bool cloudConsent}) async {
    _cloudFailed = false;
    final online = cloudConsent && await _connectivity.isOnline();
    var selected = online ? _cloud : _offline;
    try {
      await selected.start(_configFor(selected));
    } on Exception {
      // The cloud engine refused the session (server down): fall back to
      // offline for this session instead of failing the start.
      if (!identical(selected, _cloud)) rethrow;
      _cloudFailed = true;
      selected = _offline;
      await selected.start(_configFor(selected));
    }
    _active = selected;
  }

  SessionConfig _configFor(SpeechTranslationService service) => SessionConfig(
        deviceToken: deviceToken,
        cloudConsent: identical(service, _cloud),
        glossary: glossary,
        correctionPairs: correctionPairs,
      );

  /// Completes the current utterance: cloud with ACK guard, offline fallback.
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent}) async {
    // A session that runs offline has no cloud socket: asking the cloud would
    // only cost the user the whole ACK timeout.
    final online = cloudConsent &&
        !identical(_active, _offline) &&
        await _connectivity.isOnline();
    if (online) {
      final startedAt = DateTime.now();
      try {
        final result = await _cloud
            .finishUtterance()
            .timeout(ackTimeout, onTimeout: () => throw TimeoutException('cloud ack'));
        _cloudLatencies.add(DateTime.now().difference(startedAt));
        _turnPcm = _joinFrames(_shadow);
        _shadow.clear();
        return RoutedUtterance(result: result, source: UtteranceSource.cloud);
      } on Exception {
        // Server error, socket close or ACK timeout: fall back to offline
        // ONCE with the shadowed audio, and keep the offline engine for the
        // following synthesis (v2.1 §16).
        _cloudFailed = true;
        _active = _offline;
      }
    }
    final offlineResult = await _runOffline();
    return RoutedUtterance(
      result: offlineResult,
      source: _cloudFailed ? UtteranceSource.offlineFallback : UtteranceSource.offline,
    );
  }

  /// Synthesis of a confirmed candidate via the active engine (v2.1 round trip).
  Future<Uint8List?> synthesize(String text) async {
    final service = _active ?? _offline;
    return service.synthesize(text);
  }

  /// Stops platform-voice playback (the WAV path goes through the WavPlayer).
  Future<void> stopPlayback() async {
    final service = _active ?? _offline;
    if (service is OfflineSpeechTranslationService) await service.stopPlayback();
  }

  @override
  String? get liveHeardText {
    final service = _active;
    if (service is! OfflineSpeechTranslationService) return null;
    return service.liveTranscript;
  }

  Future<TranscriptResult> _runOffline() async {
    await _offline.start(const SessionConfig(deviceToken: '', cloudConsent: false));
    for (final frame in _shadow) {
      _offline.addFrame(frame);
    }
    _turnPcm = _joinFrames(_shadow);
    _shadow.clear();
    return _offline.finishUtterance();
  }

  /// The completed turn's audio (all recorded frames joined), or null when
  /// there is none or it was already taken/discarded. Taking clears it.
  @override
  Uint8List? takeTurnPcm() {
    final pcm = _turnPcm;
    _turnPcm = null;
    return pcm;
  }

  /// Drop the held copy without saving (cancel path).
  @override
  void discardTurnPcm() => _turnPcm = null;

  static Uint8List _joinFrames(List<Uint8List> frames) {
    final out = BytesBuilder(copy: false);
    for (final frame in frames) {
      out.add(frame);
    }
    return out.toBytes();
  }

  Future<void> close() async {
    await _cloud.close();
    await _offline.close();
  }
}
