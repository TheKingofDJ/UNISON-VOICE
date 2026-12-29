import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

import 'audio_capture.dart';

/// Real mic capture via the record package: 16 kHz mono s16le, AGC off
/// (preserves soft vocal onsets), echo cancellation on, voice-recognition
/// source on Android (Architecture v2.1 §4, compliance doc §Deliverable 4).
/// On the web the package uses getUserMedia with the same constraints and an
/// AudioWorklet from the app's own assets that resamples to 16 kHz.
/// Device behaviour is verified in the device phase; the interface contract
/// and the synthetic implementation carry the tests.
class RecordAudioCapture implements AudioCapture {
  RecordAudioCapture({AudioRecorder? recorder}) : _injected = recorder;

  // Lazy: the record package's constructor talks to the platform channel
  // asynchronously — on the VM (tests) that surfaces as an unhandled
  // MissingPluginException attributed to an unrelated later test.
  AudioRecorder? _injected;
  AudioRecorder get _recorder => _injected ??= AudioRecorder();
  StreamSubscription<Uint8List>? _subscription;

  @override
  Future<void> start(void Function(Uint8List pcm) onFrame) async {
    if (await _recorder.hasPermission() == false) {
      throw StateError('microphone permission denied');
    }
    final stream = await _recorder.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: 16000,
      numChannels: 1,
      autoGain: false,
      echoCancel: true,
      androidConfig: AndroidRecordConfig(audioSource: AndroidAudioSource.voiceRecognition),
      iosConfig: const IosRecordConfig(),
    ));
    _subscription = stream.listen(onFrame);
  }

  @override
  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    if (await _recorder.isRecording()) {
      await _recorder.stop();
    }
  }
}
