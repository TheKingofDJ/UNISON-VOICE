import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import '../services/audio_capture.dart';
import '../services/vad_endpoint.dart';


import '../services/service_router.dart';
import '../services/service_router_protocol.dart';
import '../services/speech_translation_service.dart';

enum TalkState { idle, listening, processing, result, error }

/// Drives the Talk screen: hold-to-talk, live waveform amplitudes,
/// processing state, and the routed utterance result.
class TalkController extends ChangeNotifierBase {
  TalkController({
    required ServiceRouterProtocol router,
    required bool cloudConsent,
    this.simulateError = false,
    AudioCapture? capture,
  })  : _router = router,
        _cloudConsent = cloudConsent,
        _capture = capture;

  final ServiceRouterProtocol _router;
  final bool _cloudConsent;
  final bool simulateError;

  /// Real mic capture; null keeps the synthetic source (tests, web demo
  /// without microphone permission).
  final AudioCapture? _capture;
  StreamSubscription<void>? _captureSub;

  TalkState _state = TalkState.idle;
  TranscriptResult? _result;
  final _amplitudes = <double>[];
  final _frameTimerDisposers = <Timer>[];
  Completer<TranscriptResult>? _pending;

  TalkState get state => _state;
  TranscriptResult? get result => _result;
  bool get isOffline => !_cloudConsent;

  /// Output mode key ('direct' | 'review' | 'display'); review is the
  /// default (Z-06). Wired to the settings store in the platform phase.
  String get outputMode => _outputMode;
  String _outputMode = 'review';

  set outputMode(String mode) {
    assert(['direct', 'review', 'display'].contains(mode));
    _outputMode = mode;
  }

  List<double> get amplitudes => List.unmodifiable(_amplitudes);

  /// Live transcript while speech is detected (offline engine); null otherwise.
  String? get heardText {
    if (_state != TalkState.listening) return null;
    return _router.liveHeardText;
  }

  /// Latest amplitude level (0..1) — drives the sine wave while listening.
  double get level => _amplitudes.isEmpty ? 0.0 : _amplitudes.last;
  Future<TranscriptResult> get resultFuture =>
      _pending?.future ?? Future.value(const TranscriptResult(raw: '', normalized: '', candidates: [], confidence: 0));

  Future<void> startListening() async {
    if (_state == TalkState.listening) return;
    _state = TalkState.listening;
    notifyListeners();
    await _router.startSession(cloudConsent: _cloudConsent);

    final capture = _capture;
    if (capture != null) {
      // Real mic: every PCM frame goes to the router (shadow buffer + engine)
      // and its RMS drives the waveform.
      _captureSub = (await _streamCapture(capture)).listen((frame) {
        _router.recordFrame(frame);
        _amplitudes.add(amplitudeOfPcm(frame));
        notifyListeners();
      });
    } else {
      // Synthetic source (tests, web demo without mic permission): amplitude
      // frames every 90 ms keep the sine wave moving while the button is held.
      final random = Random();
      // First frame lands immediately so the waveform starts without dead time.
      _router.recordFrame(Uint8List.fromList(List.generate(3200, (_) => random.nextInt(256))));
      _amplitudes.add(0.3 + random.nextDouble() * 0.6);
      notifyListeners();
      _frameTimerDisposers.add(Timer.periodic(const Duration(milliseconds: 90), (_) {
        _router.recordFrame(Uint8List.fromList(List.generate(3200, (_) => random.nextInt(256))));
        _amplitudes.add(0.3 + random.nextDouble() * 0.6);
        notifyListeners();
      }));
    }
  }

  /// Release of the hold-to-talk button: end of utterance. Idempotent —
  /// a second trigger (button + long-press end) must not restart processing.
  void stopListening() {
    if (_state != TalkState.listening) return;
    for (final timer in _frameTimerDisposers) {
      timer.cancel();
    }
    _frameTimerDisposers.clear();
    _captureSub?.cancel();
    _captureSub = null;
    _state = TalkState.processing;
    notifyListeners();
    _pending = Completer<TranscriptResult>();
    _complete();
  }

  static const _minProcessingDisplay = Duration(milliseconds: 600);

  Future<void> _complete() async {
    final processingStarted = DateTime.now();
    try {
      if (simulateError) {
        throw StateError('simulated backend failure');
      }
      final routed = await _router.completeUtterance(cloudConsent: _cloudConsent);
      // The processing screen must be visible (demo handoff §2.5); a late
      // result must never appear before the minimum display time.
      final remaining = _minProcessingDisplay - (DateTime.now().difference(processingStarted));
      if (remaining > Duration.zero && _state == TalkState.processing) {
        await Future<void>.delayed(remaining);
      }
      if (_state != TalkState.processing) {
        return; // cancelled meanwhile: drop the late result (Z-20)
      }
      _result = routed.result;
      _state = TalkState.result;
      _pending!.complete(_result!);
    } on Exception catch (e) {
      _state = TalkState.error;
      _pending!.completeError(e);
    } on Error catch (e) {
      _state = TalkState.error;
      _pending!.completeError(e);
    }
    notifyListeners();
  }

  Stream<Uint8List> _streamCapture(AudioCapture capture) async* {
    // AudioCapture pushes via callback; bridge it into a stream so the
    // subscription lifecycle stays in one place.
    final controller = StreamController<Uint8List>();
    await capture.start(controller.add);
    await for (final frame in controller.stream) {
      yield frame;
    }
  }

  /// User picked a candidate / confirmed; returns the text to speak.
  String confirmedText(int index) {
    final result = _result;
    if (result == null) return '';
    if (index == 0) return result.normalized;
    if (index < result.candidates.length) return result.candidates[index];
    return result.normalized;
  }

  /// Synthesizes the confirmed text via the router (v2.1 round trip).
  Future<Uint8List?> synthesize(String text) => _router.synthesize(text);

  void reset() {
    _state = TalkState.idle;
    _result = null;
    _amplitudes.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    for (final timer in _frameTimerDisposers) {
      timer.cancel();
    }
    _captureSub?.cancel();
    super.dispose();
  }
}

/// Minimal ChangeNotifier stand-in to keep the controller free of Flutter
/// imports (pure Dart, fully unit-testable).
class ChangeNotifierBase {
  final List<void Function()> _listeners = [];

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void notifyListeners() {
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  void dispose() => _listeners.clear();
}
