import 'dart:typed_data';

import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';

import 'offline_service.dart';

/// System voice of the phone (Architecture v2.1 §4, offline TTS proposal;
/// sherpa_onnx is the App-Store-legal upgrade path, Architecture v3).
class PlatformSystemVoiceTts implements SpeechOutput {
  final FlutterTts _tts = FlutterTts();

  PlatformSystemVoiceTts() {
    // Best effort: on the VM (tests) and before the plugin is ready these
    // calls throw; the errors must not surface as unrelated test failures.
    unawaited(_tts.setLanguage('de-DE').catchError((_) {}));
    _tts.setStartHandler(() => _speaking = true);
    _tts.setCompletionHandler(() => _speaking = false);
    _tts.setCancelHandler(() => _speaking = false);
  }

  bool _speaking = false;

  bool get isSpeaking => _speaking;

  Future<void> stop() => _tts.stop();

  @override
  Future<Uint8List?> synthesizeWav(String text) async {
    await _tts.speak(text);
    return null;
  }
}
