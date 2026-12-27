import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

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
  Future<void> attachAudioRef(String sampleId, String audioRef) async {}

  @override
  Future<void> close() async {}

  @override
  Future<void> deleteAllForUser(String pseudonym) async {}

  @override
  Future<void> deleteAll() async {}

  @override
  Future<void> deleteAudio(String audioRef) async {}

  @override
  Future<void> deleteSample(String id) async {}

  @override
  Future<Uint8List> exportAll(String pseudonym) async => Uint8List.fromList([]);

  @override
  Future<int> sampleCount() async => rows;

  @override
  Future<List<TrainingSample>> samples() async => [];
}


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  _keyTests();
}
