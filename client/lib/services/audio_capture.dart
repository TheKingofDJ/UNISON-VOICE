import 'dart:typed_data';

/// Mic capture abstraction (16 kHz mono s16le, AGC off, echo cancel on).
/// The real implementation uses the record package; tests and the web demo
/// use the synthetic source. Silero VAD endpointing sits on top of this
/// interface (device-phase work, see docs/plugging-in-models.md).
abstract interface class AudioCapture {
  Future<void> start(void Function(Uint8List pcm) onFrame);
  Future<void> stop();
}

/// Synthetic capture used by tests and the web demo: emits a few frames so
/// the whole pipeline can run without a microphone.
class SyntheticAudioCapture implements AudioCapture {
  @override
  Future<void> start(void Function(Uint8List pcm) onFrame) async {
    for (var i = 0; i < 6; i++) {
      onFrame(Uint8List.fromList(List.generate(3200, (b) => b % 256)));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
  }

  @override
  Future<void> stop() async {}
}
