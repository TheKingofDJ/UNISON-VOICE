import 'dart:typed_data';

import 'speech_translation_service.dart';
import 'service_router.dart';

/// Narrow interface the UI controller depends on; lets widget tests stub the
/// router without touching connectivity or sockets.
abstract interface class ServiceRouterProtocol {
  Future<SpeechTranslationService> selectForSession({required bool cloudConsent});
  void recordFrame(Uint8List pcm);
  Future<RoutedUtterance> completeUtterance({required bool cloudConsent});
  int get shadowBufferLength;
}
