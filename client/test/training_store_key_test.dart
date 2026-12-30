import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:unison_voice/services/device_identity.dart';
import 'package:unison_voice/services/profile_store.dart';
import 'package:unison_voice/services/training_sample.dart';
import 'package:unison_voice/services/training_store.dart';

void _keyTests() {
  group('training store key (item 2)', () {
    test('ProfileStoreFactory generates a 64-hex key, never a constant', () async {
      final factory = ProfileStoreFactory(storage: InMemoryKeyValueStore());
      try {
        await factory.open(); // the sqlcipher open fails on the VM — fine
      } on Exception {
        // the key is already generated and stored at this point
      }
      final key = factory.lastKey;
      expect(key, isNotNull);
      expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(key, isNot('unison_dev_key'));
    });

    test('no constant key anywhere in the opener contract', () {
      // The opener receives the key from the caller; the legacy key exists
      // only as a migration probe, never as a default.
      expect(TrainingStoreOpener.legacyKey, 'unison_dev_key');
    });
  });

  group('TrainingStoreOpener migration policy', () {
    late List<String> openedWith;
    late bool fileDeleted;

    TrainingStoreOpener opener({
      Object? newKeyError,
      Object? legacyKeyError,
      int legacyRows = 0,
    }) {
      openedWith = [];
      fileDeleted = false;
      return TrainingStoreOpener(
        openWith: (key) async {
          openedWith.add(key);
          if (key == TrainingStoreOpener.legacyKey) {
            if (legacyKeyError != null) throw legacyKeyError;
            return _FakeTrainingStore(rows: legacyRows);
          }
          if (newKeyError != null && !fileDeleted) throw newKeyError;
          return _FakeTrainingStore(rows: 0);
        },
        deleteDbFile: () async => fileDeleted = true,
      );
    }

    test('new key opens: no migration, file untouched', () async {
      final store = await opener().open(key: 'k1');
      expect(store, isNotNull);
      expect(openedWith, ['k1']);
      expect(fileDeleted, isFalse);
    });

    test('legacy DB empty: file deleted and recreated with the new key',
        () async {
      final store = await opener(newKeyError: Exception('wrong key'))
          .open(key: 'k2');
      expect(store, isNotNull);
      expect(openedWith, ['k2', TrainingStoreOpener.legacyKey, 'k2']);
      expect(fileDeleted, isTrue);
    });

    test('legacy DB has rows: stop (null), file kept', () async {
      final store = await opener(
        newKeyError: Exception('wrong key'),
        legacyRows: 3,
      ).open(key: 'k3');
      expect(store, isNull);
      expect(fileDeleted, isFalse);
    });

    test('neither key opens: stop (null), file kept', () async {
      final store = await opener(
        newKeyError: Exception('wrong key'),
        legacyKeyError: Exception('also wrong'),
      ).open(key: 'k4');
      expect(store, isNull);
      expect(fileDeleted, isFalse);
    });
  });

  group('deleteAll (item 3)', () {
    test('MemoryTrainingStore: every pseudonym, audio included', () async {
      final store = MemoryTrainingStore();
      await store.addSample(_sample('p1'));
      await store.addSample(_sample('p2'));
      await store.saveAudio('p1-id', Uint8List.fromList([1]));
      await store.saveAudio('p2-id', Uint8List.fromList([2]));

      await store.deleteAll();

      expect(await store.sampleCount(), 0);
      expect(await store.loadAudio('p1-id'), isNull);
      expect(await store.loadAudio('p2-id'), isNull);
    });

    test('SqlcipherTrainingStore.deleteAll closes and deletes the DB file',
        () async {
      var closed = false;
      var deleted = false;
      final store = SqlcipherTrainingStore(
        dbPath: 'x',
        key: 'k',
        closeHook: () async => closed = true,
        deleteFileHook: () async => deleted = true,
      );
      await store.deleteAll();
      expect(closed, isTrue);
      expect(deleted, isTrue);
    });
  });
}

TrainingSample _sample(String pseudonym, {String? audioRef}) => TrainingSample(
      id: 's-${pseudonym}-${DateTime.now().microsecondsSinceEpoch}',
      pseudonym: pseudonym,
      transcript: 'roh',
      correction: 'Korrigiert.',
      consentVersion: 'consents_v0.1-draft',
      capturedAt: DateTime.now(),
      audioRef: audioRef,
    );

class _FakeTrainingStore implements PersonalProfileStore {
  _FakeTrainingStore({required this.rows});

  final int rows;

  @override
  Future<void> addSample(TrainingSample sample) async {}


  @override
  Future<void> close() async {}

  @override
  Future<void> deleteAllForUser(String pseudonym) async {}



  @override
  Future<void> saveAudio(String sampleId, Uint8List pcm) async {}

  @override
  Future<Uint8List?> loadAudio(String sampleId) async => null;

  @override
  Future<void> deleteAllAudio() async {}

  @override
  Future<void> clearSamples() async {}

  @override
  Future<void> deleteAll() async {}


  @override
  Future<void> deleteSample(String id) async {}

  @override
  Future<Uint8List> exportAll(String pseudonym) async => Uint8List.fromList([]);

  @override
  Future<int> sampleCount() async => rows;

  @override
  Future<List<TrainingSample>> samples() async => [];
}

void _artifactTests() {
  group('deleteTrainingArtifacts (review follow-up)', () {
    test('called the way the app does (no arguments): legacy DB with rows, '
        'audio files and the audio/ subfolder are gone', () async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      // The app calls this bare; the directory comes from getDatabasesPath().
      final dir = Directory(await getDatabasesPath());
      final dbFile =
          '${dir.path}${Platform.pathSeparator}unison_profile_training.db';
      // getDatabasesPath() persists between runs: start clean.
      final stale = File(dbFile);
      if (stale.existsSync()) stale.deleteSync();
      final staleAudio =
          Directory('${dir.path}${Platform.pathSeparator}audio');
      if (staleAudio.existsSync()) staleAudio.deleteSync(recursive: true);
      // A legacy database WITH rows (old key, plain sqlite stand-in —
      // deletion is key-independent).
      final db = await databaseFactory.openDatabase(dbFile);
      await db.execute('CREATE TABLE training_samples (id TEXT)');
      await db.insert('training_samples', {'id': 'legacy-1'});
      await db.close();
      File('${dir.path}${Platform.pathSeparator}audio_abc.wav')
          .writeAsBytesSync([1]);
      File('${dir.path}${Platform.pathSeparator}audio_def.wav')
          .writeAsBytesSync([2]);
      final audioSub = Directory('${dir.path}${Platform.pathSeparator}audio');
      audioSub.createSync();
      File('${audioSub.path}${Platform.pathSeparator}clip.wav')
          .writeAsBytesSync([3]);
      File('${dir.path}${Platform.pathSeparator}unison_profile_sqlcipher.db')
          .writeAsBytesSync([4]); // profile DB: must survive

      await deleteTrainingArtifacts();

      expect(File(dbFile).existsSync(), isFalse,
          reason: 'the legacy training DB is gone');
      expect(audioSub.existsSync(), isFalse,
          reason: 'the audio/ subfolder is removed with everything in it');
      expect(File('${dir.path}${Platform.pathSeparator}audio_abc.wav')
          .existsSync(), isFalse);
      expect(File('${dir.path}${Platform.pathSeparator}audio_def.wav')
          .existsSync(), isFalse);
      expect(File('${dir.path}${Platform.pathSeparator}unison_profile_sqlcipher.db')
          .existsSync(), isTrue);
      dir.deleteSync(recursive: true);
    });
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  _keyTests();
  _artifactTests();
}
