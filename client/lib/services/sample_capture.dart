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

  int? _lastCapturedTurn;

  /// Returns true when a sample was stored. At most once per turn: speaking
  /// again on the same turn does not duplicate (the turnId comes from the
  /// TalkController and increases with every new turn).
  Future<bool> onConfirmed(String transcript, String confirmedText,
      {required int turnId, Uint8List? utterancePcm}) async {
    if (!consents.storeAllowed) return false;
    if (_lastCapturedTurn != null && turnId <= _lastCapturedTurn!) {
      return false; // this turn was already captured
    }
    _lastCapturedTurn = turnId;
    final sample = TrainingSample(
      id: '${DateTime.now().millisecondsSinceEpoch}_${_counter++}',
      pseudonym: pseudonym,
      transcript: transcript,
      correction: confirmedText,
      consentVersion: consentVersion,
      capturedAt: now?.call() ?? DateTime.now(),
    );
    await profileStore.addSample(sample);
    // Audio lives INSIDE the encrypted database, and only with the
    // recordings consent; otherwise the RAM buffer is simply released.
    if (consents.recordingsAllowed && utterancePcm != null) {
      await profileStore.saveAudio(sample.id, utterancePcm);
    }
    return true;
  }

  /// Reacts to consent changes: withdrawing the recordings consent deletes
  /// the stored audio; withdrawing the storage consent deletes samples and
  /// audio (Art. 7(3): revocation must be as easy as granting). Only real
  /// on→off transitions act — never the initial load or a re-sync. The
  /// database stays open and usable (rows are cleared, not the file).
  /// Enforces the CURRENT consent state once: a revocation that happened
  /// while the app was not running (or before this service existed) is
  /// applied at startup instead of being missed by the edge-triggered
  /// listener.
  Future<void> reconcileConsents() async {
    if (!consents.storeAllowed) {
      await profileStore.clearSamples();
    } else if (!consents.recordingsAllowed) {
      await profileStore.deleteAllAudio();
    }
  }

  void listenToConsents() {
    // The baseline is the state at registration (after the initial load):
    // only a real on→off transition purges, never the load or a re-sync
    // that arrives with the same values.
    var hadStore = consents.storeAllowed;
    var hadRecordings = consents.recordingsAllowed;
    consents.addListener(() async {
      final storeNow = consents.storeAllowed;
      final recordingsNow = consents.recordingsAllowed;
      try {
        if (hadStore && !storeNow) {
          await profileStore.clearSamples();
        } else if (hadRecordings && !recordingsNow) {
          await profileStore.deleteAllAudio();
        }
      } finally {
        hadStore = storeNow;
        hadRecordings = recordingsNow;
      }
    });
  }
}
