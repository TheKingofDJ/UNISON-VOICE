import 'dart:async';
import 'dart:typed_data';

/// A training sample: created ONLY from confirmed output (Speak tapped in
/// mode 2, or mode 1 auto-output) — never from discarded candidates (Z-25).
class TrainingSample {
  TrainingSample({
    required this.id,
    required this.pseudonym,
    required this.transcript,
    required this.correction,
    required this.consentVersion,
    required this.capturedAt,
    this.audioRef,
  });

  final String id;
  final String pseudonym; // device-token hash (16 hex chars), no username
  final String transcript;
  final String correction;
  final String consentVersion;
  final DateTime capturedAt;
  final String? audioRef; // private file path — ONLY with consent_recordings

  TrainingSample withAudioRef(String ref) => TrainingSample(
        id: id,
        pseudonym: pseudonym,
        transcript: transcript,
        correction: correction,
        consentVersion: consentVersion,
        capturedAt: capturedAt,
        audioRef: ref,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'pseudonym': pseudonym,
        'transcript': transcript,
        'correction': correction,
        'consentVersion': consentVersion,
        'capturedAt': capturedAt.toIso8601String(),
        // Text-only export: audio files are deliberately omitted (noted on
        // the "Meine Daten" screen).
      };

  static TrainingSample fromJson(Map<String, dynamic> json) => TrainingSample(
        id: json['id'] as String,
        pseudonym: json['pseudonym'] as String,
        transcript: json['transcript'] as String,
        correction: json['correction'] as String,
        consentVersion: json['consentVersion'] as String,
        capturedAt: DateTime.parse(json['capturedAt'] as String),
      );
}

abstract interface class PersonalProfileStore {
  Future<void> addSample(TrainingSample sample);
  Future<List<TrainingSample>> samples();
  Future<int> sampleCount();
  Future<void> deleteSample(String id);
  Future<void> deleteAllForUser(String pseudonym);

  /// GDPR Art. 17: every pseudonym, audio included; the encrypted store also
  /// closes and deletes its database file.
  Future<void> deleteAll();

  Future<Uint8List> exportAll(String pseudonym); // JSON bytes, text-only
  Future<void> deleteAudio(String audioRef);
  Future<void> attachAudioRef(String sampleId, String audioRef);
  Future<void> close();

  /// Real file deletion for audio; injected by the app shell so the store
  /// stays testable. Never a silent no-op in production.
  set audioDeleter(FutureOr<void> Function(String audioRef) deleter);
}

/// Retention limit per user (oldest deleted first).
const int maxTrainingSamples = 5000;
