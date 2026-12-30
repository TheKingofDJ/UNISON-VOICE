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
  Future<void> close();

  /// Audio lives INSIDE the encrypted database (BLOB), never as a loose
  /// file — encrypted at rest with the same key or not stored at all.
  Future<void> saveAudio(String sampleId, Uint8List pcm);
  Future<Uint8List?> loadAudio(String sampleId);
  Future<void> deleteAllAudio();

  /// Clears samples and audio rows but keeps the database open and usable —
  /// for consent withdrawals (the app continues after a revocation).
  Future<void> clearSamples();
}

/// Retention limit per user (oldest deleted first).
const int maxTrainingSamples = 5000;

/// Cap on TOTAL stored audio bytes; when it is exceeded, the oldest samples
/// (with their audio) are dropped first. ~100 MB ≈ 100 clips of 30 s at
/// 16 kHz mono s16le.
const int maxStoredAudioBytes = 100 * 1024 * 1024;
