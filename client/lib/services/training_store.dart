import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common/sqflite.dart' show databaseFactoryOrNull;
import 'package:sqflite_sqlcipher/sqflite.dart';

import 'training_sample.dart';

/// Encrypted training-sample store: a separate SQLCipher database file from
/// the account/profile data (per-user isolation, Art. 17 cascade).
class SqlcipherTrainingStore implements PersonalProfileStore {
  SqlcipherTrainingStore({
    required this.dbPath,
    required this.key,
    this.retentionLimit = maxTrainingSamples,
    Future<void> Function()? closeHook,
    Future<void> Function()? deleteFileHook,
  })  : _closeHook = closeHook,
        _deleteFileHook = deleteFileHook;

  /// Injectable so tests can verify close/delete without SQLCipher on the VM.
  Future<void> Function()? _closeHook;
  Future<void> Function()? _deleteFileHook;

  final String dbPath;
  final String key;
  final int retentionLimit;

  late final Database db;
  bool _opened = false;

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
    _opened = true;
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
    // File first: if it fails, the row still names it and a retry works.
    if (audioRef != null) await deleteAudio(audioRef);
    await db.delete('training_samples', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> deleteAllForUser(String pseudonym) async {
    final rows = await db.query('training_samples',
        where: 'pseudonym = ?', columns: ['audio_ref']);
    for (final row in rows) {
      final ref = row['audio_ref'] as String?;
      if (ref != null) await deleteAudio(ref);
    }
    await db.delete('training_samples', where: 'pseudonym = ?', whereArgs: [pseudonym]);
  }

  @override
  Future<void> attachAudioRef(String sampleId, String audioRef) async {
    await db.update('training_samples', {'audio_ref': audioRef},
        where: 'id = ?', whereArgs: [sampleId]);
  }

  @override
  Future<void> deleteAll() async {
    if (_opened) {
      final refs = await db.query('training_samples', columns: ['audio_ref']);
      for (final row in refs) {
        final ref = row['audio_ref'] as String?;
        if (ref != null) await deleteAudio(ref);
      }
      await db.delete('training_samples');
    }
    await close();
    final deleteFile = _deleteFileHook;
    if (deleteFile != null) {
      await deleteFile();
    } else {
      await deleteDatabase('${dbPath}_training.db');
    }
  }

  @override
  Future<void> close() async {
    if (_closeHook != null) {
      await _closeHook!();
      return;
    }
    if (_opened) await db.close();
    _opened = false;
  }

  @override
  Future<void> deleteAudio(String audioRef) async {
    // Audio files live in the app-private dir; the app shell injects
    // deleteAudioFile, tests inject their own.
    await _audioDeleter?.call(audioRef);
  }

  FutureOr<void> Function(String audioRef)? _audioDeleter;
  set audioDeleter(FutureOr<void> Function(String audioRef) deleter) =>
      _audioDeleter = deleter;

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

  FutureOr<void> Function(String audioRef)? _audioDeleter;
  set audioDeleter(FutureOr<void> Function(String audioRef) deleter) =>
      _audioDeleter = deleter;

  @override
  Future<void> addSample(TrainingSample sample) async {
    _samples.add(sample);
    if (_samples.length > retentionLimit) {
      final ref = _samples.first.audioRef;
      if (ref != null) await deleteAudio(ref);
      _samples.removeAt(0);
    }
  }

  @override
  Future<List<TrainingSample>> samples() async => List.of(_samples);

  @override
  Future<int> sampleCount() async => _samples.length;

  @override
  Future<void> deleteSample(String id) async {
    final ref = _samples.where((s) => s.id == id).map((s) => s.audioRef).firstOrNull;
    if (ref != null) await deleteAudio(ref);
    _samples.removeWhere((s) => s.id == id);
  }

  @override
  Future<void> deleteAllForUser(String pseudonym) async {
    final ids = [
      for (final s in _samples)
        if (s.pseudonym == pseudonym) s.id,
    ];
    for (final id in ids) {
      await deleteSample(id);
    }
  }

  @override
  Future<void> deleteAll() async {
    final refs = _samples.map((s) => s.audioRef).whereType<String>().toList();
    for (final ref in refs) {
      await deleteAudio(ref);
    }
    _samples.clear();
    _audio.clear();
  }

  @override
  Future<void> close() async {}

  @override
  Future<void> deleteAudio(String audioRef) async {
    _audio.remove(audioRef);
    await _audioDeleter?.call(audioRef);
  }

  @override
  Future<void> attachAudioRef(String sampleId, String audioRef) async {
    _audio[audioRef] = Uint8List.fromList([1]);
    final index = _samples.indexWhere((s) => s.id == sampleId);
    if (index >= 0) _samples[index] = _samples[index].withAudioRef(audioRef);
  }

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


/// Opens the training store, migrating a database that was created with the
/// legacy constant key: empty legacy DB → file deleted and recreated with the
/// real key; legacy DB with rows → null (never destroyed — the caller stops
/// and asks); neither key opens → null (do not delete blindly).
class TrainingStoreOpener {
  TrainingStoreOpener({
    required Future<PersonalProfileStore> Function(String key) openWith,
    required Future<void> Function() deleteDbFile,
  })  : _openWith = openWith,
        _deleteDbFile = deleteDbFile;

  static const legacyKey = 'unison_dev_key';

  final Future<PersonalProfileStore> Function(String key) _openWith;
  final Future<void> Function() _deleteDbFile;

  Future<PersonalProfileStore?> open({required String key}) async {
    try {
      return await _openWith(key);
    } on Exception {
      // fall through to the legacy probe
    }
    try {
      final legacy = await _openWith(legacyKey);
      final rows = await legacy.sampleCount();
      if (rows > 0) {
        await legacy.close();
        return null; // data we must not destroy — stop and ask
      }
      await legacy.close();
      await _deleteDbFile();
      return await _openWith(key);
    } on Exception {
      return null; // neither key opens — keep the file, stop and ask
    }
  }
}


/// Deletes the training database file and every audio file in the app's
/// databases directory. Deletion needs no key, so this also removes a
/// database created with the legacy key — even while the session runs on
/// the memory store. Used by "delete all" and account deletion.
Future<void> deleteTrainingArtifacts({
  String dbPath = 'unison_profile',
  String? databasesDirectory,
}) async {
  // No dart:io on web — the browser keeps everything in memory anyway.
  if (kIsWeb) return;
  final base = databasesDirectory ?? await _databasesDirectory();
  await _deleteDatabaseFiles('$base${Platform.pathSeparator}${dbPath}_training.db');
  final dir = Directory(base);
  // The audio/ subfolder with everything in it.
  final audioDir = Directory('${dir.path}${Platform.pathSeparator}audio');
  if (audioDir.existsSync()) await audioDir.delete(recursive: true);
  for (final entity in dir.listSync()) {
    if (entity is File &&
        entity.uri.pathSegments.last.startsWith('audio')) {
      await entity.delete();
    }
  }
}

/// Deletes the profile database file. Close the store first, and delete the
/// file BEFORE its key: a new key could never open the old file.
Future<void> deleteProfileDatabase({
  String dbPath = 'unison_profile',
  String? databasesDirectory,
}) async {
  if (kIsWeb) return;
  final base = databasesDirectory ?? await _databasesDirectory();
  await _deleteDatabaseFiles('$base${Platform.pathSeparator}${dbPath}_sqlcipher.db');
}

/// Deletes one recorded audio file. [audioRef] is relative to the app's
/// databases directory; a file that is already gone is fine.
Future<void> deleteAudioFile(String audioRef, {String? databasesDirectory}) async {
  if (kIsWeb) return;
  final base = databasesDirectory ?? await _databasesDirectory();
  final file = File('$base${Platform.pathSeparator}$audioRef');
  if (file.existsSync()) await file.delete();
}

/// Prefer the globally set factory (ffi in tests); on mobile the SQLCipher
/// plugin owns the path.
Future<String> _databasesDirectory() async =>
    await (databaseFactoryOrNull?.getDatabasesPath() ?? getDatabasesPath());

/// Plain file deletion: works regardless of which key encrypted the file and
/// without the sqflite plugin (journal/wal siblings included).
Future<void> _deleteDatabaseFiles(String path) async {
  for (final suffix in ['', '-journal', '-wal', '-shm']) {
    final file = File('$path$suffix');
    if (file.existsSync()) await file.delete();
  }
}
