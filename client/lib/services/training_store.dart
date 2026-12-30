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
    this.maxAudioBytes = maxStoredAudioBytes,
    DatabaseFactory? databaseFactoryOverride,
    Future<void> Function()? closeHook,
    Future<void> Function()? deleteFileHook,
  })  : _closeHook = closeHook,
        _deleteFileHook = deleteFileHook,
        _factoryOverride = databaseFactoryOverride;

  /// Injectable so tests can verify close/delete without SQLCipher on the VM.
  Future<void> Function()? _closeHook;
  Future<void> Function()? _deleteFileHook;

  final String dbPath;
  final String key;
  final int retentionLimit;

  /// Cap on total stored audio bytes (oldest dropped first).
  final int maxAudioBytes;
  final DatabaseFactory? _factoryOverride;

  late final Database db;
  bool _opened = false;

  Future<void> open() async {
    final factory = _factoryOverride;
    if (factory == null) {
      db = await openDatabase(
        '${dbPath}_training.db',
        password: key,
        version: trainingDbVersion,
        onCreate: (db, version) async => await createTrainingSchemaV2(db),
        onUpgrade: (db, from, to) async =>
            await upgradeTrainingSchema(db, from, to),
      );
    } else {
      // The plain factory (tests) has no version migration plumbing: run the
      // schema helpers directly — they are idempotent.
      db = await factory.openDatabase('${dbPath}_training.db');
      final from = await db.getVersion();
      if (from == 0) {
        await createTrainingSchemaV2(db);
      } else {
        await upgradeTrainingSchema(db, from, trainingDbVersion);
      }
      await db.setVersion(trainingDbVersion);
    }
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
    await _enforceAudioCap();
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
    await db.delete('audio_blobs', where: 'sample_id = ?', whereArgs: [id]);
    await db.delete('training_samples', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> deleteAllForUser(String pseudonym) async {
    final ids = [
      for (final row in await db.query('training_samples',
          where: 'pseudonym = ?', columns: ['id']))
        row['id'] as String,
    ];
    for (final id in ids) {
      await db.delete('audio_blobs', where: 'sample_id = ?', whereArgs: [id]);
    }
    await db.delete('training_samples', where: 'pseudonym = ?', whereArgs: [pseudonym]);
  }

  @override
  Future<void> deleteAll() async {
    if (_opened) {
      await db.delete('audio_blobs');
      await db.delete('training_samples');
    }
    await close();
    final deleteFile = _deleteFileHook;
    if (deleteFile != null) {
      await deleteFile();
    } else if (_factoryOverride != null) {
      // Tests: delete through the same factory that opened the database.
      await _factoryOverride
          .deleteDatabase('${dbPath}_training.db');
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
  Future<void> saveAudio(String sampleId, Uint8List pcm) async {
    await db.insert('audio_blobs',
        {'sample_id': sampleId, 'pcm': pcm},
        conflictAlgorithm: ConflictAlgorithm.replace);
    await _enforceAudioCap();
  }

  @override
  Future<Uint8List?> loadAudio(String sampleId) async {
    final rows = await db.query('audio_blobs',
        where: 'sample_id = ?', whereArgs: [sampleId], columns: ['pcm']);
    if (rows.isEmpty) return null;
    return rows.first['pcm'] as Uint8List?;
  }

  @override
  Future<void> deleteAllAudio() async {
    if (_opened) await db.delete('audio_blobs');
  }

  @override
  Future<void> clearSamples() async {
    if (_opened) {
      await db.delete('audio_blobs');
      await db.delete('training_samples');
    }
  }

  /// Total stored audio over the cap: drop the oldest samples (with their
  /// audio) first.
  Future<void> _enforceAudioCap() async {
    var total = await _audioBytes();
    while (total > maxAudioBytes) {
      final oldest = await db.query('training_samples',
          orderBy: 'captured_at ASC', limit: 1, columns: ['id']);
      if (oldest.isEmpty) break;
      final id = oldest.first['id'] as String;
      await deleteSample(id);
      total = await _audioBytes();
    }
  }

  Future<int> _audioBytes() async {
    final rows = await db.rawQuery(
        'SELECT COALESCE(SUM(LENGTH(pcm)), 0) AS total FROM audio_blobs');
    return (rows.first['total'] as int?) ?? 0;
  }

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
  final int maxAudioBytes;

  MemoryTrainingStore(
      {this.retentionLimit = maxTrainingSamples,
      this.maxAudioBytes = maxStoredAudioBytes});

  /// Test visibility: how many audio blobs are currently stored.
  int get audioLength => _audio.length;

  @override
  Future<void> addSample(TrainingSample sample) async {
    _samples.add(sample);
    if (_samples.length > retentionLimit) {
      await deleteSample(_samples.first.id);
    }
    await _enforceAudioCap();
  }

  /// Total stored audio over the cap: drop the oldest samples first.
  Future<void> _enforceAudioCap() async {
    var total = _audio.values.fold<int>(0, (sum, b) => sum + b.length);
    while (total > maxAudioBytes && _samples.isNotEmpty) {
      await deleteSample(_samples.first.id);
      total = _audio.values.fold<int>(0, (sum, b) => sum + b.length);
    }
  }

  @override
  Future<List<TrainingSample>> samples() async => List.of(_samples);

  @override
  Future<int> sampleCount() async => _samples.length;

  @override
  Future<void> deleteSample(String id) async {
    _audio.remove(id);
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
    _samples.clear();
    _audio.clear();
  }

  @override
  Future<void> close() async {}

  @override
  Future<void> saveAudio(String sampleId, Uint8List pcm) async {
    _audio[sampleId] = pcm;
    await _enforceAudioCap();
  }

  @override
  Future<Uint8List?> loadAudio(String sampleId) async => _audio[sampleId];

  @override
  Future<void> deleteAllAudio() async {
    _audio.clear();
  }

  @override
  Future<void> clearSamples() async {
    _samples.clear();
    _audio.clear();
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

/// Schema version of the training database. v2 adds the encrypted
/// audio_blobs table (audio lives in the database, never as loose files).
const int trainingDbVersion = 2;

const String _trainingSamplesSchema =
    'CREATE TABLE IF NOT EXISTS training_samples ('
    'id TEXT PRIMARY KEY, pseudonym TEXT, transcript TEXT, correction TEXT,'
    'consent_version TEXT, captured_at TEXT, audio_ref TEXT)';

const String _audioBlobsSchema =
    'CREATE TABLE IF NOT EXISTS audio_blobs ('
    'sample_id TEXT PRIMARY KEY, pcm BLOB NOT NULL)';

/// Fresh installs get the full v2 schema directly.
Future<void> createTrainingSchemaV2(Database db) async {
  await db.execute(_trainingSamplesSchema);
  await db.execute(_audioBlobsSchema);
}

/// Existing installs upgrade step by step; v1 databases gain the
/// audio_blobs table and keep their rows.
Future<void> upgradeTrainingSchema(Database db, int from, int to) async {
  if (from < 2 && to >= 2) {
    await db.execute('CREATE TABLE IF NOT EXISTS audio_blobs ('
        'sample_id TEXT PRIMARY KEY, pcm BLOB NOT NULL)');
  }
}
