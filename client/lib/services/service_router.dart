import 'dart:async';
import 'dart:typed_data';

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
    required Duration ackTimeout,
    this.deviceToken = '',
  })  : _cloud = cloud,
        _offline = offline,
        _connectivity = connectivity,
        _ackTimeout = ackTimeout;

  final SpeechTranslationService _cloud;
  final SpeechTranslationService _offline;
  final ConnectivityProbe _connectivity;
  final Duration _ackTimeout;

  /// Device token for session_start; injected once onboarding exists.
  final String deviceToken;

  String get _deviceToken => deviceToken;

  final List<Uint8List> _shadow = [];
  bool _cloudActive = false;

  int get shadowBufferLength => _shadow.length;

  /// Records one frame into the shadow buffer and forwards it to the active
  /// engine when streaming.
  void recordFrame(Uint8List pcm) {
    _shadow.add(pcm);
    if (_cloudActive) _cloud.addFrame(pcm);
  }

  /// Selects the engine for this session and starts it with the session
  /// config (consent gate, connectivity check).
  @override
  Future<void> startSession({required bool cloudConsent}) async {
    final online = cloudConsent && await _connectivity.isOnline();
    final selected = online ? _cloud : _offline;
    await selected.start(_configFor(selected));
  }

  SessionConfig _configFor(SpeechTranslationService service) => SessionConfig(
        deviceToken: _deviceToken,
        cloudConsent: identical(service, _cloud),
      );

  /// Completes the current utterance: cloud with ACK guard, offline fallback.
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent}) async {
    final online = cloudConsent && await _connectivity.isOnline();
    if (online) {
      _cloudActive = true;
      try {
        final result = await _cloud
            .finishUtterance()
            .timeout(_ackTimeout, onTimeout: () => throw TimeoutException('cloud ack'));
        _shadow.clear();
        _cloudActive = false;
        return RoutedUtterance(result: result, source: UtteranceSource.cloud);
      } on TimeoutException {
        _cloudActive = false;
        // Fall through to the offline path with the shadowed audio.
      }
    }
    final offlineResult = await _runOffline();
    return RoutedUtterance(result: offlineResult, source: UtteranceSource.offlineFallback);
  }

  Future<TranscriptResult> _runOffline() async {
    await _offline.start(const SessionConfig(deviceToken: '', cloudConsent: false));
    for (final frame in _shadow) {
      _offline.addFrame(frame);
    }
    _shadow.clear();
    return _offline.finishUtterance();
  }

  Future<void> close() async {
    await _cloud.close();
    await _offline.close();
  }
}
