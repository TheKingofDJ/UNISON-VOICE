import 'dart:typed_data';

import '../app_settings.dart' as settings;
import '../controller/consent_controller.dart';
import 'training_sample.dart';

/// Captures a training sample AFTER playback starts (never delaying Speak or
/// Stop, Z-20) and only when the consents allow it. Best-effort wording: the
/// in-RAM utterance buffer is released after use — no claim of guaranteed
/// cryptographic RAM erasure.
class SampleCaptureService {
  SampleCaptureService({
    required this.profileStore,
    required this.consents,
    required this.pseudonym,
    this.consentVersion = settings.consentVersion,
    this.now,
  });

  final PersonalProfileStore profileStore;
  final ConsentController consents;
  final String pseudonym;
  final String consentVersion;
  final DateTime Function()? now;

  int _counter = 0;

  /// Returns true when a sample was stored.
  Future<bool> onConfirmed(String transcript, String confirmedText,
      {Uint8List? utterancePcm}) async {
    if (!consents.storeAllowed) return false;
    final sample = TrainingSample(
      id: '${DateTime.now().millisecondsSinceEpoch}_${_counter++}',
      pseudonym: pseudonym,
      transcript: transcript,
      correction: confirmedText,
      consentVersion: consentVersion,
      capturedAt: now?.call() ?? DateTime.now(),
      audioRef: null, // audio persistence is handled by the caller below
    );
    await profileStore.addSample(sample);
    // Audio is persisted ONLY with the recordings consent; otherwise the RAM
    // buffer is simply released (best effort, no erasure claim).
    if (consents.recordingsAllowed && utterancePcm != null) {
      await _persistAudio(sample.id, utterancePcm);
    }
    return true;
  }

  Future<void> _persistAudio(String sampleId, Uint8List pcm) async {
    // The audio writer is injected (platform file IO); tests verify the call.
    if (_audioWriter != null) {
      _audioWriter!(sampleId, pcm);
      await profileStore.attachAudioRef(sampleId, 'audio/$sampleId.pcm');
    }
  }

  void Function(String sampleId, Uint8List pcm)? _audioWriter;
  set audioWriter(void Function(String sampleId, Uint8List pcm) writer) =>
      _audioWriter = writer;
}
