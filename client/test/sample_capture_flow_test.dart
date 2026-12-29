/// Sample-capture flow: confirmed output → encrypted store, consent-gated.
/// Tests are written FIRST; the implementation follows.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/services/local_store.dart' show InMemoryLocalStore;
import 'package:unison_voice/services/sample_capture.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/offline_service.dart';
import 'package:unison_voice/services/phrase_matcher.dart';
import 'package:unison_voice/services/speech_translation_service.dart';
import 'package:unison_voice/services/training_sample.dart';
import 'package:unison_voice/services/training_store.dart';
import 'package:unison_voice/services/cloud_service.dart';
import 'package:unison_voice/services/connectivity.dart';

Uint8List _pcm(int seed, [int length = 3200]) =>
    Uint8List.fromList(List.generate(length, (i) => (i + seed) % 256));

class _Online implements ConnectivityProbe {
  @override
  Future<bool> isOnline() async => true;
}

class _SilentTts implements SpeechOutput {
  @override
  Future<Uint8List?> synthesizeWav(String text) async => null;

  @override
  Future<void> stop() async {}
}

ConsentController _consents(InMemoryLocalStore store,
        {bool storeOn = true, bool recordingsOn = true}) =>
    ConsentController(store)
      ..applyServerState({
        'consent_cloud': false,
        'consent_store': storeOn,
        'consent_recordings': recordingsOn,
        'consent_shared_model': false,
      });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('sample capture consent gates', () {
    test('store consent off: confirming saves nothing', () async {
      final store = InMemoryLocalStore();
      final profile = MemoryTrainingStore();
      final capture = SampleCaptureService(
        profileStore: profile,
        consents: _consents(store, storeOn: false),
        pseudonym: 'p1',
      );
      final saved = await capture.onConfirmed('roh', 'Roh.', turnId: 1,
          utterancePcm: _pcm(1));
      expect(saved, isFalse);
      expect(await profile.sampleCount(), 0);
    });

    test('store consent on: text saved; audio only with recordings consent',
        () async {
      final store = InMemoryLocalStore();
      final profile = MemoryTrainingStore();

      // recordings OFF: text sample yes, audio no.
      final noAudio = SampleCaptureService(
        profileStore: profile,
        consents: _consents(store, storeOn: true, recordingsOn: false),
        pseudonym: 'p1',
      );
      expect(
          await noAudio.onConfirmed('roh', 'Roh.',
              turnId: 1, utterancePcm: _pcm(1)),
          isTrue);
      expect(await profile.sampleCount(), 1);
      expect(await profile.loadAudio((await profile.samples()).first.id),
          isNull, reason: 'audio needs the recordings consent');

      // recordings ON: audio saved with the sample.
      final withAudio = SampleCaptureService(
        profileStore: profile,
        consents: _consents(store, storeOn: true, recordingsOn: true),
        pseudonym: 'p1',
      );
      expect(
          await withAudio.onConfirmed('roh2', 'Roh 2.',
              turnId: 2, utterancePcm: _pcm(2)),
          isTrue);
      final samples = await profile.samples();
      // The second turn had the recordings consent.
      final audio = await profile.loadAudio(samples.last.id);
      expect(audio, isNotNull);
      expect(audio, isNotEmpty);
    });

    test('at most once per turn: speaking again does not duplicate', () async {
      final store = InMemoryLocalStore();
      final profile = MemoryTrainingStore();
      final capture = SampleCaptureService(
        profileStore: profile,
        consents: _consents(store),
        pseudonym: 'p1',
      );
      expect(
          await capture.onConfirmed('roh', 'Roh.',
              turnId: 7, utterancePcm: _pcm(1)),
          isTrue);
      // Speak tapped again on the same turn: same turnId → skipped.
      expect(
          await capture.onConfirmed('roh', 'Roh.',
              turnId: 7, utterancePcm: _pcm(1)),
          isFalse);
      expect(await profile.sampleCount(), 1);
      // A new turn (higher id) saves again.
      expect(
          await capture.onConfirmed('roh2', 'Roh 2.',
              turnId: 8, utterancePcm: _pcm(2)),
          isTrue);
      expect(await profile.sampleCount(), 2);
    });

    test('withdrawing the recording consent deletes stored audio', () async {
      final store = InMemoryLocalStore();
      final profile = MemoryTrainingStore();
      final consents = _consents(store);
      final capture = SampleCaptureService(
        profileStore: profile,
        consents: consents,
        pseudonym: 'p1',
      );
      await capture.onConfirmed('roh', 'Roh.', turnId: 1, utterancePcm: _pcm(1));
      final id = (await profile.samples()).first.id;
      expect(await profile.loadAudio(id), isNotNull);

      capture.listenToConsents();
      await consents.setRecordingsAllowed(false);
      await pumpEventQueue;
      expect(await profile.loadAudio(id), isNull,
          reason: 'withdrawing the recordings consent deletes the audio');
      expect(await profile.sampleCount(), 1,
          reason: 'the text sample stays');
    });

    test('withdrawing the storage consent deletes samples and audio',
        () async {
      final store = InMemoryLocalStore();
      final profile = MemoryTrainingStore();
      final consents = _consents(store);
      final capture = SampleCaptureService(
        profileStore: profile,
        consents: consents,
        pseudonym: 'p1',
      );
      await capture.onConfirmed('roh', 'Roh.', turnId: 1, utterancePcm: _pcm(1));
      expect(await profile.sampleCount(), 1);

      capture.listenToConsents();
      await consents.setStoreAllowed(false);
      await pumpEventQueue;
      expect(await profile.sampleCount(), 0);
      expect(await profile.sampleCount(), 0);
    });
  });

  group('router per-turn PCM', () {
    test('takeTurnPcm returns the recorded frames once, then null', () async {
      final router = ServiceRouter(
        cloud: CloudSpeechTranslationService(
          socket: WebSocketConnection(),
          serverUri: () => Uri.parse('ws://127.0.0.1:1/ws/translate'),
        ),
        offline: OfflineSpeechTranslationService(
          matcher: PhraseMatcher(phrases: const [], vocabulary: const []),
          tts: _SilentTts(),
        ),
        connectivity: _Online(),
        deviceToken: 'd' * 64,
      );
      await router.startSession(cloudConsent: true);
      router.recordFrame(_pcm(1));
      router.recordFrame(_pcm(2));
      // The copy is taken at completion (with the result), not during
      // recording: before that there is nothing to take.
      expect(router.takeTurnPcm(), isNull);
      await router.completeUtterance(cloudConsent: true);
      final pcm = router.takeTurnPcm();
      expect(pcm, isNotNull);
      expect(pcm!.length, 2 * 3200);
      expect(router.takeTurnPcm(), isNull, reason: 'cleared after taking');
      // A new turn clears any held copy.
      router.recordFrame(_pcm(3));
      await router.completeUtterance(cloudConsent: true);
      expect(router.takeTurnPcm(), isNotNull);
      router.discardTurnPcm();
      expect(router.takeTurnPcm(), isNull);
      await router.close();
    });
  });

  group('real flow: recording → confirmation → stored audio', () {
    test('through the router with real frames, the saved audio is not empty',
        () async {
      final store = InMemoryLocalStore();
      final profile = MemoryTrainingStore();
      final consents = _consents(store);
      final capture = SampleCaptureService(
        profileStore: profile,
        consents: consents,
        pseudonym: 'p1',
      );
      final router = ServiceRouter(
        cloud: CloudSpeechTranslationService(
          socket: WebSocketConnection(),
          serverUri: () => Uri.parse('ws://127.0.0.1:1/ws/translate'),
        ),
        offline: OfflineSpeechTranslationService(
          matcher: PhraseMatcher(
            phrases: const ['Zwei Brötchen bitte'],
            vocabulary: const ['Brötchen'],
          ),
          tts: _SilentTts(),
        ),
        connectivity: _Online(),
        deviceToken: 'd' * 64,
      );
      await router.startSession(cloudConsent: true);

      // Recording: real frames through recordFrame.
      for (var i = 0; i < 6; i++) {
        router.recordFrame(_pcm(i));
      }
      final result = await router.completeUtterance(cloudConsent: true);
      final turnPcm = router.takeTurnPcm();
      expect(turnPcm, isNotNull);
      expect(turnPcm!.length, 6 * 3200);

      // Confirmation: the user taps Speak on the result.
      expect(
          await capture.onConfirmed(
              result.result.raw, result.result.normalized,
              turnId: 1, utterancePcm: turnPcm),
          isTrue);
      final sample = (await profile.samples()).first;
      expect(sample.transcript, result.result.raw);
      expect(sample.correction, result.result.normalized);
      final audio = await profile.loadAudio(sample.id);
      expect(audio, isNotNull);
      expect(audio!.length, 6 * 3200,
          reason: 'the stored audio is the whole utterance, not empty');
      await router.close();
    });
  });

  group('encrypted blob storage (ffi)', () {
    late Directory tmp;
    late SqlcipherTrainingStore store;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('unison_blob_test');
      store = SqlcipherTrainingStore(
        dbPath: '${tmp.path}${Platform.pathSeparator}training',
        key: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        databaseFactoryOverride: databaseFactory,
      );
    });

    tearDown(() async {
      await store.close();
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    test('audio blob round-trips inside the encrypted database', () async {
      await store.open();
      await store.addSample(_sample('s1'));
      await store.saveAudio('s1', _pcm(9, 5000));
      expect(await store.loadAudio('s1'), _pcm(9, 5000));
      // Deleting the sample deletes its audio.
      await store.deleteSample('s1');
      expect(await store.loadAudio('s1'), isNull);
    });

    test('deleteAllAudio removes every blob and keeps the samples', () async {
      await store.open();
      await store.addSample(_sample('s1'));
      await store.addSample(_sample('s2'));
      await store.saveAudio('s1', _pcm(1));
      await store.saveAudio('s2', _pcm(2));

      await store.deleteAllAudio();
      expect(await store.loadAudio('s1'), isNull);
      expect(await store.loadAudio('s2'), isNull);
      expect(await store.sampleCount(), 2, reason: 'samples stay');
    });

    test('deleteAll removes samples and blobs (terminal: the store closes)',
        () async {
      await store.open();
      await store.addSample(_sample('s3'));
      await store.saveAudio('s3', _pcm(3));
      expect(await store.sampleCount(), 1);
      // Terminal: deleteAll wipes everything and closes the database —
      // nothing may be queried afterwards.
      await store.deleteAll();
      expect(
          File('${tmp.path}${Platform.pathSeparator}training_training.db')
              .existsSync(),
          isFalse,
          reason: 'the database file is gone');
    });

    test('total audio cap drops the oldest sample with audio first',
        () async {
      final capped = SqlcipherTrainingStore(
        dbPath: '${tmp.path}${Platform.pathSeparator}capped',
        key: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        maxAudioBytes: 1000, // tiny cap for the test
        databaseFactoryOverride: databaseFactory,
      );
      await capped.open();
      for (var i = 0; i < 3; i++) {
        await capped.addSample(_sample('c$i'));
        await capped.saveAudio('c$i', _pcm(i, 500)); // 500 bytes each
      }
      // 1500 bytes stored > 1000 cap: the oldest sample+audio are dropped.
      expect(await capped.sampleCount(), 2);
      expect(await capped.loadAudio('c0'), isNull);
      expect(await capped.loadAudio('c2'), _pcm(2, 500));
      await capped.close();
    });

    test('a v1 database is upgraded to v2 and keeps its rows', () async {
      final dbFile =
          '${tmp.path}${Platform.pathSeparator}upgrade_training.db';
      // A v1 database: the old schema, one sample row, no audio_blobs.
      final v1 = await databaseFactory.openDatabase(dbFile);
      await v1.execute(
          'CREATE TABLE training_samples (id TEXT PRIMARY KEY, pseudonym TEXT,'
          ' transcript TEXT, correction TEXT, consent_version TEXT,'
          ' captured_at TEXT, audio_ref TEXT)');
      await v1.insert('training_samples', {
        'id': 'old1',
        'pseudonym': 'p1',
        'transcript': 'alt',
        'correction': 'Alt.',
        'consent_version': 'consents_v0.1-draft',
        'captured_at': '2026-01-01T00:00:00',
        'audio_ref': null,
      });
      await v1.close();

      final upgraded = SqlcipherTrainingStore(
        dbPath: '${tmp.path}${Platform.pathSeparator}upgrade',
        key: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        databaseFactoryOverride: databaseFactory,
      );
      await upgraded.open();
      expect(await upgraded.sampleCount(), 1, reason: 'old rows survive');
      final samples = await upgraded.samples();
      expect(samples.first.transcript, 'alt');
      // The new table works after the upgrade.
      await upgraded.saveAudio('old1', _pcm(5, 1234));
      expect(await upgraded.loadAudio('old1'), _pcm(5, 1234));
      await upgraded.close();
    });
  });
}

TrainingSample _sample(String id) => TrainingSample(
      id: id,
      pseudonym: 'p1',
      transcript: 'roh',
      correction: 'Roh.',
      consentVersion: 'consents_v0.1-draft',
      capturedAt: DateTime.now(),
    );
