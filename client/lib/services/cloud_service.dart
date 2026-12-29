import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_config.dart' show wsTranslateUrl;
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
    // Repeated utterances must not leak sockets: drop the old channel first.
    final previous = _channel;
    if (previous != null) {
      _channel = null;
      try {
        await previous.sink.close();
      } on Exception {
        // already gone
      }
    }
    final channel = WebSocketChannel.connect(uri);
    _channel = channel;
    channel.stream.listen(
      (data) => _controller.add(data),
      onError: _controller.addError,
      onDone: () {
        // [messages] outlives a socket: the next turn opens a new one. Only
        // the current socket's end is news — e.g. a rejected ticket.
        if (!identical(_channel, channel)) return;
        _controller.addError(ServerErrorException('socket_closed'));
      },
    );
    // A stalled handshake must not hang the session start forever: the
    // router falls back to offline when this throws.
    await channel.ready.timeout(const Duration(seconds: 30));
  }

  @override
  void send(dynamic data) {
    final channel = _channel;
    if (channel == null || channel.closeCode != null) {
      return; // closed socket: never add to a closed stream
    }
    try {
      channel.sink.add(data);
    } on Exception {
      // socket died mid-frame; the router falls back offline
    }
  }

  @override
  Stream<dynamic> get messages => _controller.stream;

  @override
  Future<void> close() async {
    final channel = _channel;
    _channel = null;
    await channel?.sink.close();
  }
}

/// Cloud engine: implements the /ws/translate protocol from the server side
/// (session_start → PCM frames → utterance_end → transcript_result + WAV).
class CloudSpeechTranslationService implements SpeechTranslationService {
  CloudSpeechTranslationService({
    required SocketConnection socket,
    Uri Function()? serverUri,
    Future<String?> Function()? ticket,
  })  : _socket = socket,
        _ticket = ticket,
        _serverUri = serverUri ?? (() => wsTranslateUrl);

  final SocketConnection _socket;
  final Uri Function() _serverUri;

  /// Single-use ticket of the signed-in account; null (no account, or the
  /// request failed) leaves the device token to open the session.
  final Future<String?> Function()? _ticket;

  /// Why the current socket is unusable, if it is.
  Object? _socketError;
  Completer<TranscriptResult> _resultCompleter = Completer<TranscriptResult>();
  Completer<Uint8List> _synthWav = Completer<Uint8List>();
  Completer<void> _synthEnd = Completer<void>();
  bool _started = false;
  StreamSubscription<dynamic>? _subscription;

  /// Test hook: feed a server JSON message.
  void handleServerMessage(String text) => _onData(text);

  /// Test hook: feed a server binary frame.
  void handleServerBinary(Uint8List bytes) => _onBinary(bytes);

  /// A turn is pending only while its caller awaits it — failing a completer
  /// nobody awaits would surface as an unhandled zone error.
  bool _utterancePending = false;
  bool _synthPending = false;

  /// A server error must fail the active turn immediately — hanging until
  /// timeout is the demo bug this guards against.
  void _failPending(Object error) {
    if (_utterancePending && !_resultCompleter.isCompleted) {
      _resultCompleter.completeError(error);
    }
    if (_synthPending) {
      // Fail exactly one link of the chain: the un-awaited second completer
      // would surface as an unhandled zone error.
      if (!_synthWav.isCompleted) {
        _synthWav.completeError(error);
      } else if (!_synthEnd.isCompleted) {
        _synthEnd.completeError(error);
      }
    }
  }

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
        _socketError = e;
        _failPending(e);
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
        ));
      case 'tts_end':
        if (!_synthEnd.isCompleted) _synthEnd.complete();
      case 'error':
        // A server error must fail the pending turn immediately — hanging
        // until timeout is the demo bug this guards against.
        _failPending(ServerErrorException(msg['code']?.toString() ?? 'error'));
      default:
        // session_ready messages are handled by the session layer.
        break;
    }
  }

  void _onBinary(Uint8List bytes) {
    if (!_synthWav.isCompleted) {
      _synthWav.complete(bytes);
    }
  }

  @override
  Future<void> start(SessionConfig cfg) async {
    final ticket = await _ticket?.call();
    final uri = _serverUri();
    await _socket.connect(
        ticket == null ? uri : uri.replace(queryParameters: {'ticket': ticket}));
    _socketError = null;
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
    // Closed while the user spoke: no answer will come, do not wait for one.
    if (_socketError != null) throw ServerErrorException('socket_closed');
    _socket.send(jsonEncode({'type': 'utterance_end'}));
    // v2.1 flow: result only; audio comes via synthesize after confirmation.
    // The completer is renewed once this turn resolves — a second utterance
    // must never resolve with the first turn's transcript.
    _utterancePending = true;
    try {
      return await _resultCompleter.future;
    } finally {
      _utterancePending = false;
      _resultCompleter = Completer<TranscriptResult>();
    }
  }

  @override
  Future<Uint8List?> synthesize(String text) async {
    final wav = _synthWav;
    final end = _synthEnd;
    _synthPending = true;
    _socket.send(jsonEncode({'type': 'synthesize', 'text': text}));
    try {
      final bytes = await wav.future;
      await end.future;
      return bytes;
    } finally {
      _synthPending = false;
      // Renew for the next turn even on error — stale audio is the bug.
      if (identical(_synthWav, wav)) {
        _synthWav = Completer<Uint8List>();
        _synthEnd = Completer<void>();
      }
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _socket.close();
  }
}

/// The server reported an error for the current turn (e.g. consent_required).
class ServerErrorException implements Exception {
  ServerErrorException(this.code);

  final String code;

  @override
  String toString() => 'ServerErrorException($code)';
}
