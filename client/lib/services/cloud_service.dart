import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'speech_translation_service.dart';

/// Transport abstraction so the cloud service is testable without a server.
abstract interface class SocketConnection {
  Future<void> connect(Uri uri);
  void send(dynamic data);
  Stream<dynamic> get messages;
  Future<void> close();
}

class WebSocketConnection implements SocketConnection {
  WebSocketChannel? _channel;
  final _controller = StreamController<dynamic>.broadcast();

  @override
  Future<void> connect(Uri uri) async {
    _channel = WebSocketChannel.connect(uri);
    _channel!.stream.listen(
      (data) => _controller.add(data),
      onError: _controller.addError,
      onDone: () => _controller.close(),
    );
    await _channel!.ready;
  }

  @override
  void send(dynamic data) => _channel!.sink.add(data);

  @override
  Stream<dynamic> get messages => _controller.stream;

  @override
  Future<void> close() async {
    await _channel?.sink.close();
  }
}

/// Cloud engine: implements the /ws/translate protocol from the server side
/// (session_start → PCM frames → utterance_end → transcript_result + WAV).
class CloudSpeechTranslationService implements SpeechTranslationService {
  CloudSpeechTranslationService({
    required SocketConnection socket,
    Uri Function()? serverUri,
  })  : _socket = socket,
        _serverUri = serverUri ?? (() => Uri.parse('ws://localhost:8000/ws/translate'));

  final SocketConnection _socket;
  final Uri Function() _serverUri;
  final _resultCompleter = Completer<TranscriptResult>();
  final _wavCompleter = Completer<Uint8List>();
  final _synthWav = Completer<Uint8List>();
  final _synthEnd = Completer<void>();
  bool _started = false;
  StreamSubscription<dynamic>? _subscription;

  /// Test hook: feed a server JSON message.
  void handleServerMessage(String text) => _onData(text);

  /// Test hook: feed a server binary frame.
  void handleServerBinary(Uint8List bytes) => _onBinary(bytes);

  void _attach() {
    _subscription?.cancel();
    _subscription = _socket.messages.listen(
      (data) {
        if (data is Uint8List) {
          _onBinary(data);
        } else if (data is String) {
          _onData(data);
        }
      },
      onError: (Object e) {
        if (!_resultCompleter.isCompleted) {
          _resultCompleter.completeError(e);
        }
      },
    );
  }

  void _onData(String text) {
    final msg = jsonDecode(text) as Map<String, dynamic>;
    switch (msg['type']) {
      case 'transcript_result':
        final candidates = (msg['candidates'] as List).cast<String>();
        _resultCompleter.complete(TranscriptResult(
          raw: msg['raw'] as String,
          normalized: msg['normalized'] as String,
          candidates: candidates,
          confidence: (msg['confidence'] as num).toDouble(),
          prefetchedWav: msg['has_prefetched_audio'] == true ? null : null,
        ));
      case 'tts_end':
        if (!_synthEnd.isCompleted) _synthEnd.complete();
      default:
        // session_ready / error messages are handled by the session layer.
        break;
    }
  }

  void _onBinary(Uint8List bytes) {
    if (!_wavCompleter.isCompleted) {
      _wavCompleter.complete(bytes);
    }
    if (!_synthWav.isCompleted) {
      _synthWav.complete(bytes);
    }
  }

  @override
  Future<void> start(SessionConfig cfg) async {
    await _socket.connect(_serverUri());
    _attach();
    _socket.send(jsonEncode({
      'type': 'session_start',
      'device_token': cfg.deviceToken,
      'cloud_consent': cfg.cloudConsent,
      'language': 'de',
      'glossary': cfg.glossary,
      'correction_pairs': cfg.correctionPairs,
    }));
    _started = true;
  }

  @override
  void addFrame(Uint8List pcm) {
    if (_started) _socket.send(pcm);
  }

  @override
  Future<TranscriptResult> finishUtterance() async {
    _socket.send(jsonEncode({'type': 'utterance_end'}));
    final result = await _resultCompleter.future;
    // Pre-fetched candidate-1 WAV follows the JSON result (v3 speculative TTS).
    final wav = await _wavCompleter.future
        .timeout(const Duration(seconds: 2), onTimeout: () => Uint8List(0));
    return TranscriptResult(
      raw: result.raw,
      normalized: result.normalized,
      candidates: result.candidates,
      confidence: result.confidence,
      prefetchedWav: wav.isEmpty ? null : wav,
    );
  }

  @override
  Future<Uint8List?> synthesize(String text) async {
    _socket.send(jsonEncode({'type': 'synthesize', 'text': text}));
    final wav = await _synthWav.future;
    await _synthEnd.future;
    return wav;
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _socket.close();
  }
}
