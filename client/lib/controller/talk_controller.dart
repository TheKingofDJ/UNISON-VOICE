import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import '../services/amplitude_endpointer.dart';
import '../services/audio_capture.dart';
import '../services/latency_log.dart';
import 'output_mode.dart';
import '../services/vad_endpoint.dart';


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
    this.endpointer,
    this.latency,
  })  : _router = router,
        _cloudConsent = cloudConsent,
        _capture = capture;

  final ServiceRouterProtocol _router;
  final bool _cloudConsent;
  final bool simulateError;

  /// Ends the utterance after the configured pause (Z-27); null leaves the
  /// end to the button alone. The button always works as well.
  final AmplitudeEndpointer? endpointer;

  /// Collects the time from the detected end of speech to the shown result
  /// (Z-04); null measures nothing.
  final LatencyLog? latency;
  final _sinceEndOfSpeech = Stopwatch();

  /// Real mic capture; null keeps the synthetic source (tests, web demo
  /// without microphone permission).
  final AudioCapture? _capture;
  StreamSubscription<void>? _captureSub;

  /// The capture instance started for the current utterance; stopped and
  /// released on button release, cancel, error, screen exit and dispose —
  /// a mic that keeps recording is a privacy bug, never a state.
  AudioCapture? _activeCapture;
  StreamController<Uint8List>? _captureSink;

  /// The mic start in progress. It can wait on a permission prompt for as
  /// long as the user likes, so the turn may be over before the mic opens.
  Future<void>? _opening;
  bool _micOpen = false;

  /// Changes whenever a turn starts or ends.
  int _turn = 0;

  /// Test hook: the bridge stream from the mic is closed after a stop.
  bool get isCaptureStreamClosed => _captureSink == null || _captureSink!.isClosed;

  /// Completes when the mic is fully released (tests await this instead of
  /// guessing with sleeps).
  Future<void> get captureReleased => _released ?? Future.value();
  Future<void>? _released;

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
  OutputMode get outputMode => _outputMode;
  OutputMode _outputMode = OutputMode.review;

  set outputMode(OutputMode mode) {
    _outputMode = mode;
  }

  List<double> get amplitudes => List.unmodifiable(_amplitudes);

  /// Live transcript while speech is detected (offline engine); null otherwise.
  String? get heardText {
    if (_state != TalkState.listening) return null;
    return _router.liveHeardText;
  }

  /// False between the press and the first real audio frame: the UI must
  /// not claim "Ich höre zu" while the microphone is still opening (the
  /// first frames can arrive up to seconds after recording began).
  bool _micReady = false;
  bool get micReady => _micReady;

  /// Turn IDs are unique across ALL talk controllers (a library-level
  /// counter): the sample capture's once-per-turn guard must never swallow
  /// a second session's first turn.
  static int _globalTurnCounter = 0;
  int get turn => _turn;

  /// Latest amplitude level (0..1) — drives the sine wave while listening.
  double get level => _amplitudes.isEmpty ? 0.0 : _amplitudes.last;
  Future<TranscriptResult> get resultFuture =>
      _pending?.future ?? Future.value(const TranscriptResult(raw: '', normalized: '', candidates: [], confidence: 0));

  Future<void> startListening() async {
    if (_state == TalkState.listening) return;
    final previousRelease = _released;
    final turn = ++_globalTurnCounter;
    _turn = turn;
    _state = TalkState.listening;
    notifyListeners();
    try {
      await previousRelease;
      if (turn != _turn) return;
      await _router.startSession(cloudConsent: _cloudConsent);
      if (turn != _turn) return; // released meanwhile: never open the mic

      final capture = _capture;
      if (capture != null) {
        // Real mic: every PCM frame goes to the router (shadow buffer + engine)
        // and its RMS drives the waveform.
        _activeCapture = capture;
        final sink = StreamController<Uint8List>();
        _captureSink = sink;
        await (_opening = capture.start((frame) {
          if (!sink.isClosed) sink.add(frame);
        }));
        if (turn != _turn) return; // _shutdownCapture closes it again
        _micOpen = true;
        endpointer?.reset();
        _captureSub = sink.stream.listen((frame) {
          if (!_micReady) {
            _micReady = true;
            notifyListeners();
          }
          _router.recordFrame(frame);
          final level = amplitudeOfPcm(frame);
          _amplitudes.add(level);
          notifyListeners();
          final frameMs = frame.length ~/ _bytesPerMs;
          if (endpointer?.feed(level, frameMs) ?? false) stopListening();
        });
      } else {
      // Synthetic source (tests, web demo without mic permission): amplitude
      // frames every 90 ms keep the sine wave moving while the button is held.
      final random = Random();
      _micReady = true; // synthetic frames are immediate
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
    } on Object {
      if (turn != _turn) return; // the turn is over: nothing to report
      // Start failed (permission, session): release whatever opened and
      // surface the error state — never leave the mic half-started. No
      // rethrow: the UI already shows the error state.
      await (_released = _shutdownCapture());
      _state = TalkState.error;
      notifyListeners();
    }
  }

  /// Stops and releases the mic, closes the bridge stream. Safe to call
  /// from any state.
  Future<void> _shutdownCapture() async {
    _turn++;
    _micOpen = false;
    final opening = _opening;
    _opening = null;
    for (final timer in _frameTimerDisposers) {
      timer.cancel();
    }
    _frameTimerDisposers.clear();
    await _captureSub?.cancel();
    _captureSub = null;
    final sink = _captureSink;
    _captureSink = null;
    // Not awaited: close() on a never-listened controller completes only
    // when a consumer drains it — the isClosed flag is what matters here.
    if (sink != null) unawaited(sink.close());
    final capture = _activeCapture;
    _activeCapture = null;
    try {
      await opening; // a mic that opens late must still be closed
    } on Object {
      // it never opened
    }
    await capture?.stop();
  }

  /// Release of the hold-to-talk button: end of utterance. Idempotent —
  /// a second trigger (button + long-press end) must not restart processing.
  void stopListening() {
    if (_state != TalkState.listening) return;
    if (_capture != null && !_micOpen) return cancelListening(); // no audio yet
    _sinceEndOfSpeech
      ..reset()
      ..start();
    _released = _shutdownCapture();
    _state = TalkState.processing;
    notifyListeners();
    _pending = Completer<TranscriptResult>();
    _complete();
  }

  /// Leaving the Talk screen or logging out mid-utterance: release the mic
  /// and discard the partial utterance without processing it.
  void cancelListening() {
    if (_state != TalkState.listening) return;
    _released = _shutdownCapture();
    _state = TalkState.idle;
    _amplitudes.clear();
    notifyListeners();
  }

  /// 16 kHz, mono, 16 bit.
  static const _bytesPerMs = 32;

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
      latency?.add(routed.source, _sinceEndOfSpeech.elapsed);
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

  String confirmedText(int index) {
    final result = _result;
    if (result == null) return '';
    if (index == 0) return result.normalized;
    if (index < result.candidates.length) return result.candidates[index];
    return result.normalized;
  }

  /// Synthesizes the confirmed text via the router (v2.1 round trip).
  Future<Uint8List?> synthesize(String text) => _router.synthesize(text);

  /// Stops platform-voice playback (Stop/Cancel on the Result screen).
  Future<void> stopPlayback() => _router.stopPlayback();

  /// The completed turn's audio for the sample capture (taken clears it).
  Uint8List? takeTurnPcm() => _router.takeTurnPcm();

  /// Drop the held audio without saving (Cancel on the Result screen).
  void discardTurnPcm() => _router.discardTurnPcm();

  /// Test hooks mirroring the real turn lifecycle without a microphone.
  void recordFrameForTest(Uint8List frame) => _router.recordFrame(frame);

  void completeForTest() {
    unawaited(_complete());
  }

  void startForTest() {
    _turn++;
    _router.discardTurnPcm();
  }

  void reset() {
    _state = TalkState.idle;
    _result = null;
    _amplitudes.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _released = _shutdownCapture();
    unawaited(_router.close()); // engines + socket must not outlive the screen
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
