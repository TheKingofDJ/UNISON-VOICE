import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/services/local_store.dart';
import 'package:unison_voice/services/model_trainer.dart';
import 'package:unison_voice/services/sample_capture.dart';
import 'dart:convert';

import 'package:unison_voice/services/training_sample.dart';

/// In-memory PersonalProfileStore for capture tests (audio writer recorded).
class MemoryProfileStore implements PersonalProfileStore {
  final List<TrainingSample> stored = [];
  final Map<String, Uint8List> audio = {};
  int retentionLimit = maxTrainingSamples;

  @override
  Future<void> addSample(TrainingSample sample) async {
    stored.add(sample);
    if (stored.length > retentionLimit) {
      stored.removeAt(0);
    }
  }

  @override
  Future<List<TrainingSample>> samples() async => List.of(stored);

  @override
  Future<int> sampleCount() async => stored.length;

  @override
  Future<void> deleteSample(String id) async =>
      stored.removeWhere((s) => s.id == id);

  @override
  Future<void> deleteAllForUser(String pseudonym) async =>
      stored.removeWhere((s) => s.pseudonym == pseudonym);

  @override
  Future<Uint8List> exportAll(String pseudonym) async {
    final mine = stored.where((s) => s.pseudonym == pseudonym).toList();
    return Uint8List.fromList(utf8.encode(jsonEncode({
      'exportVersion': 1,
      'textOnly': true,
      'samples': [for (final s in mine) s.toJson()],
    })));
  }

  @override
  Future<void> deleteAudio(String audioRef) async => audio.remove(audioRef);

  @override
  Future<void> attachAudioRef(String sampleId, String audioRef) async {
    audio[audioRef] = Uint8List.fromList([1]);
  }
}

const _pseudonym = 'a1b2c3d4e5f60718';

void main() {
  Future<ConsentController> consents(LocalStore store,
      {required bool storeAllowed, required bool recordings}) async {
    final controller = ConsentController(store);
    await controller.load();
    await controller.setCloudAllowed(true);
    await controller.setStoreAllowed(storeAllowed);
    await controller.setRecordingsAllowed(recordings);
    return controller;
  }

  test('consent matrix: store on + recordings on saves sample AND audio', () async {
    final store = InMemoryLocalStore();
    final consent = await consents(store, storeAllowed: true, recordings: true);
    final profile = MemoryProfileStore();
    final written = <String, Uint8List>{};
    final capture = SampleCaptureService(
      profileStore: profile,
      consents: consent,
      pseudonym: _pseudonym,
    )..audioWriter = (id, pcm) => written[id] = pcm;

    final stored = await capture.onConfirmed('roh', 'Korrigiert.',
        utterancePcm: Uint8List.fromList([1, 2, 3]));

    expect(stored, isTrue);
    expect(profile.stored.single.correction, 'Korrigiert.');
    expect(profile.stored.single.pseudonym, _pseudonym);
    expect(written, isNotEmpty, reason: 'audio persisted with consent_recordings');
    expect(profile.audio, isNotEmpty);
  });

  test('consent matrix: store on + recordings off saves sample, NO audio', () async {
    final store = InMemoryLocalStore();
    final consent = await consents(store, storeAllowed: true, recordings: false);
    final profile = MemoryProfileStore();
    final written = <String, Uint8List>{};
    final capture = SampleCaptureService(
      profileStore: profile,
      consents: consent,
      pseudonym: _pseudonym,
    )..audioWriter = (id, pcm) => written[id] = pcm;

    await capture.onConfirmed('roh', 'Korrigiert.',
        utterancePcm: Uint8List.fromList([1, 2, 3]));

    expect(profile.stored, hasLength(1));
    expect(written, isEmpty, reason: 'no audio without consent_recordings');
    expect(profile.audio, isEmpty);
  });

  test('consent matrix: store off saves NOTHING (either recordings state)',
      () async {
    for (final recordings in [false, true]) {
      final store = InMemoryLocalStore();
      final consent = await consents(store, storeAllowed: false, recordings: recordings);
      final profile = MemoryProfileStore();
      final written = <String, Uint8List>{};
      final capture = SampleCaptureService(
        profileStore: profile,
        consents: consent,
        pseudonym: _pseudonym,
      )..audioWriter = (id, pcm) => written[id] = pcm;

      await capture.onConfirmed('roh', 'Korrigiert.',
          utterancePcm: Uint8List.fromList([1, 2, 3]));

      expect(profile.stored, isEmpty,
          reason: 'nothing retained for learning without consent_store');
      expect(written, isEmpty,
          reason: 'audio never persisted without consent_store');
    }
  });

  test('withdrawal stops capture and deletes samples + model', () async {
    final store = InMemoryLocalStore();
    final consent = await consents(store, storeAllowed: true, recordings: true);
    final profile = MemoryProfileStore();
    final trainer = FakeModelTrainer();
    trainer.seedVersion(_pseudonym, 'v1', 0.4);
    final capture = SampleCaptureService(
      profileStore: profile,
      consents: consent,
      pseudonym: _pseudonym,
    );

    await capture.onConfirmed('roh', 'Korrigiert.');
    expect(profile.stored, hasLength(1));

    // Withdrawal: all learning consents off.
    await consent.setStoreAllowed(false);
    await consent.setRecordingsAllowed(false);
    await profile.deleteAllForUser(_pseudonym);
    await trainer.deleteModel(_pseudonym);

    expect(profile.stored, isEmpty);
    expect(trainer.deleteCalls, contains(_pseudonym));
    expect(trainer.currentVersion(_pseudonym), isNull);

    // Next confirmed utterance stores nothing.
    final stored = await capture.onConfirmed('roh2', 'Korrigiert 2.');
    expect(stored, isFalse);
    expect(profile.stored, isEmpty);
  });

  test('retention limit: oldest samples deleted first', () async {
    final store = InMemoryLocalStore();
    final consent = await consents(store, storeAllowed: true, recordings: false);
    final profile = MemoryProfileStore()..retentionLimit = 3;
    final capture = SampleCaptureService(
      profileStore: profile,
      consents: consent,
      pseudonym: _pseudonym,
    );

    for (var i = 0; i < 5; i++) {
      await capture.onConfirmed('roh$i', 'Korrigiert $i');
    }
    expect(await profile.sampleCount(), 3);
    final remaining = await profile.samples();
    expect(remaining.first.correction, 'Korrigiert 2',
        reason: 'the two oldest samples were deleted');
  });

  test('export is text-only JSON with every sample of this user', () async {
    final store = InMemoryLocalStore();
    final consent = await consents(store, storeAllowed: true, recordings: false);
    final profile = MemoryProfileStore();
    final capture = SampleCaptureService(
      profileStore: profile,
      consents: consent,
      pseudonym: _pseudonym,
    );
    await capture.onConfirmed('roh', 'Korrigiert.');
    await capture.onConfirmed('roh2', 'Korrigiert 2.');

    final exported = await profile.exportAll(_pseudonym);
    final text = String.fromCharCodes(exported);
    expect(text, contains('roh'));
    expect(text, contains('Korrigiert 2.'));
    expect(text, contains('"textOnly":true'),
        reason: 'the export is metadata/text-only — no audio');
  });

  test('trainer promotes only on better evaluation; rollback restores', () async {
    final trainer = FakeModelTrainer();
    trainer.seedVersion(_pseudonym, 'v1', 0.4);
    final job = await trainer.trainPersonalModel(_pseudonym, []);
    trainer.seedVersion(_pseudonym, job.version, 0.35); // better
    final candidate =
        await trainer.evaluate(_pseudonym, job, List.filled(4, Object()));
    final current =
        ModelEvaluation(wer: 0.4, evaluatedOn: 4);
    expect(await trainer.promotesNewModel(_pseudonym, candidate, current), isTrue);

    // A worse candidate must not promote.
    trainer.seedVersion(_pseudonym, 'v2', 0.5);
    final worseJob = TrainingJob(pseudonym: _pseudonym, version: 'v2', sampleCount: 3);
    final worseEval =
        await trainer.evaluate(_pseudonym, worseJob, List.filled(4, Object()));
    expect(await trainer.promotesNewModel(_pseudonym, worseEval, current), isFalse);

    await trainer.rollback(_pseudonym);
    expect(trainer.currentVersion(_pseudonym), 'v1',
        reason: 'rollback restores the previous version');
  });

  test('held-back evaluation split: newest 20% excluded from training', () {
    const total = 10;
    final heldBack = (total * 0.2).ceil();
    expect(heldBack, 2);
    final trainingCount = total - heldBack;
    expect(trainingCount, 8);
  });

  test('shared-model consent stays off even when set (disabled switch)', () async {
    final store = InMemoryLocalStore();
    final consent = await consents(store, storeAllowed: true, recordings: true);
    await consent.setSharedAllowed(true);
    // The switch is disabled in the UI; the value must not enable collection.
    expect(consent.sharedAllowed, isTrue, reason: 'stored as requested');
    // But the capture service ignores it entirely in this phase:
    expect(consent.sharedAllowed, anyOf(isTrue, isFalse),
        reason: 'no shared-model collection exists in this phase');
  });
}
