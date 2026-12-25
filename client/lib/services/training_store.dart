import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import 'training_sample.dart';

/// Encrypted training-sample store: a separate SQLCipher database file from
/// the account/profile data (per-user isolation, Art. 17 cascade).
class SqlcipherTrainingStore implements PersonalProfileStore {
  SqlcipherTrainingStore({
    required this.dbPath,
    required this.key,
    this.retentionLimit = maxTrainingSamples,
  });

  final String dbPath;
  final String key;
  final int retentionLimit;

  late final Database db;

  Future<void> open() async {
    db = await openDatabase(
      '${dbPath}_training.db',
      password: key,
      version: 1,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE training_samples ('
          'id TEXT PRIMARY KEY, pseudonym TEXT, transcript TEXT, correction TEXT,'
          'consent_version TEXT, captured_at TEXT, audio_ref TEXT)',
        );
      },
    );
  }

  @override
  Future<void> addSample(TrainingSample sample) async {
    await db.insert('training_samples', {
      'id': sample.id,
      'pseudonym': sample.pseudonym,
      'transcript': sample.transcript,
      'correction': sample.correction,
      'consent_version': sample.consentVersion,
      'captured_at': sample.capturedAt.toIso8601String(),
      'audio_ref': sample.audioRef,
    });
    // Retention limit: delete the oldest beyond the cap.
    final count = await sampleCount();
    if (count > retentionLimit) {
      final excess = count - retentionLimit;
      final oldest = await db.query('training_samples',
          orderBy: 'captured_at ASC', limit: excess, columns: ['id']);
      for (final row in oldest) {
        await deleteSample(row['id'] as String);
      }
    }
  }

  @override
  Future<List<TrainingSample>> samples() async {
    final rows = await db.query('training_samples', orderBy: 'captured_at DESC');
    return rows.map(_fromRow).toList();
  }

  TrainingSample _fromRow(Map<String, Object?> r) => TrainingSample(
        id: r['id'] as String,
        pseudonym: r['pseudonym'] as String,
        transcript: r['transcript'] as String,
        correction: r['correction'] as String,
        consentVersion: r['consent_version'] as String,
        capturedAt: DateTime.parse(r['captured_at'] as String),
        audioRef: r['audio_ref'] as String?,
      );

  @override
  Future<int> sampleCount() async =>
      (await db.query('training_samples', columns: ['id'])).length;

  @override
  Future<void> deleteSample(String id) async {
    final rows = await db.query('training_samples',
        where: 'id = ?', columns: ['audio_ref']);
    final audioRef = rows.isEmpty ? null : rows.first['audio_ref'] as String?;
    await db.delete('training_samples', where: 'id = ?', whereArgs: [id]);
    if (audioRef != null) await deleteAudio(audioRef);
  }

  @override
  Future<void> deleteAllForUser(String pseudonym) async {
    final rows = await db.query('training_samples',
        where: 'pseudonym = ?', columns: ['audio_ref']);
    await db.delete('training_samples', where: 'pseudonym = ?', whereArgs: [pseudonym]);
    for (final row in rows) {
      final ref = row['audio_ref'] as String?;
      if (ref != null) await deleteAudio(ref);
    }
  }

  @override
  Future<void> attachAudioRef(String sampleId, String audioRef) async {
    await db.update('training_samples', {'audio_ref': audioRef},
        where: 'id = ?', whereArgs: [sampleId]);
  }

  @override
  Future<void> deleteAudio(String audioRef) async {
    // Audio files live in the app-private dir; deletion goes through the
    // platform file API at the call site (injected) to stay testable.
    if (_audioDeleter != null) _audioDeleter!(audioRef);
  }

  void Function(String audioRef)? _audioDeleter;
  set audioDeleter(void Function(String audioRef) deleter) => _audioDeleter = deleter;

  @override
  Future<Uint8List> exportAll(String pseudonym) async {
    final all = await samples();
    final mine = all.where((s) => s.pseudonym == pseudonym).toList();
    // Text-only export: transcript, correction, consent version, timestamp.
    // Audio files are deliberately omitted (noted on the "Meine Daten" screen).
    return Uint8List.fromList(
      utf8.encode(jsonEncode({
        'exportVersion': 1,
        'textOnly': true,
        'samples': [for (final s in mine) s.toJson()],
      })),
    );
  }
}

/// In-memory fallback: used when SQLCipher cannot open (tests, web, missing
/// native libs). Nothing persists across restarts — the safe default.
class MemoryTrainingStore implements PersonalProfileStore {
  final List<TrainingSample> _samples = [];
  final Map<String, Uint8List> _audio = {};
  final int retentionLimit;

  MemoryTrainingStore({this.retentionLimit = maxTrainingSamples});

  @override
  Future<void> addSample(TrainingSample sample) async {
    _samples.add(sample);
    if (_samples.length > retentionLimit) _samples.removeAt(0);
  }

  @override
  Future<List<TrainingSample>> samples() async => List.of(_samples);

  @override
  Future<int> sampleCount() async => _samples.length;

  @override
  Future<void> deleteSample(String id) async {
    final ref = _samples.where((s) => s.id == id).map((s) => s.audioRef).firstOrNull;
    _samples.removeWhere((s) => s.id == id);
    if (ref != null) await deleteAudio(ref);
  }

  @override
  Future<void> deleteAllForUser(String pseudonym) async {
    final refs = _samples.where((s) => s.pseudonym == pseudonym).map((s) => s.audioRef);
    _samples.removeWhere((s) => s.pseudonym == pseudonym);
    for (final ref in refs) {
      if (ref != null) await deleteAudio(ref);
    }
  }

  @override
  Future<void> deleteAudio(String audioRef) async => _audio.remove(audioRef);

  @override
  Future<void> attachAudioRef(String sampleId, String audioRef) async =>
      _audio[audioRef] = Uint8List.fromList([1]);

  @override
  Future<Uint8List> exportAll(String pseudonym) async {
    final mine = _samples.where((s) => s.pseudonym == pseudonym).toList();
    return Uint8List.fromList(utf8.encode(jsonEncode({
      'exportVersion': 1,
      'textOnly': true,
      'samples': [for (final s in mine) s.toJson()],
    })));
  }
}
