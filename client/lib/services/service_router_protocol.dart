import 'dart:typed_data';

import 'speech_translation_service.dart';
import 'service_router.dart';

/// Narrow interface the UI controller depends on; lets widget tests stub the
/// router without touching connectivity or sockets.
abstract interface class ServiceRouterProtocol {
  /// Selects the engine for this session and starts it.
  Future<void> startSession({required bool cloudConsent});
  void recordFrame(Uint8List pcm);
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent});
  Future<Uint8List?> synthesize(String text);

  /// Stops platform-voice playback (Stop/Cancel on the Result screen).
  Future<void> stopPlayback();

  /// Shuts the engines and the socket down (screen exit, dispose).
  Future<void> close();

  /// Live transcript while speech is detected; null when nothing is heard.
  String? get liveHeardText;

  int get shadowBufferLength;
}
