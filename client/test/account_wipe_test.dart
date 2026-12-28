import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/training_sample.dart';
import 'package:unison_voice/services/training_store.dart';

/// Audio deletion reaches real files.
void main() {
  late Directory dir;
  String at(String name) => '${dir.path}${Platform.pathSeparator}$name';

  setUp(() => dir = Directory.systemTemp.createTempSync('unison_wipe'));
  tearDown(() => dir.deleteSync(recursive: true));

  group('audio files', () {
    late MemoryTrainingStore store;

    Future<File> addWithAudio(String id, {String pseudonym = 'p1'}) async {
      await store.addSample(TrainingSample(
        id: id,
        pseudonym: pseudonym,
        transcript: 'roh',
        correction: 'Korrigiert.',
        consentVersion: 'v',
        capturedAt: DateTime(2026, 12, 28),
      ));
      final file = File(at('audio${Platform.pathSeparator}$id.pcm'))
        ..createSync(recursive: true);
      await store.attachAudioRef(id, 'audio/$id.pcm');
      return file;
    }

    setUp(() {
      store = MemoryTrainingStore(retentionLimit: 2);
      store.audioDeleter =
          (ref) => deleteAudioFile(ref, databasesDirectory: dir.path);
    });

    test('deleteSample removes exactly its file before it returns', () async {
      final gone = await addWithAudio('a');
      final kept = await addWithAudio('b');
      await store.deleteSample('a');
      expect(gone.existsSync(), isFalse);
      expect(kept.existsSync(), isTrue);
    });

    test('deleteAllForUser removes the files of that pseudonym', () async {
      final gone = await addWithAudio('a');
      final kept = await addWithAudio('b', pseudonym: 'p2');
      await store.deleteAllForUser('p1');
      expect(gone.existsSync(), isFalse);
      expect(kept.existsSync(), isTrue);
    });

    test('the retention limit removes the file with the oldest sample',
        () async {
      final oldest = await addWithAudio('a');
      await addWithAudio('b');
      await addWithAudio('c');
      expect(await store.sampleCount(), 2);
      expect(oldest.existsSync(), isFalse);
    });

    test('a file that is already gone is not an error', () async {
      (await addWithAudio('a')).deleteSync();
      await store.deleteSample('a');
      expect(await store.sampleCount(), 0);
    });

    test('a failed file deletion keeps the sample so it can be retried',
        () async {
      await addWithAudio('a');
      store.audioDeleter = (_) async => throw const FileSystemException('busy');
      await expectLater(
          store.deleteSample('a'), throwsA(isA<FileSystemException>()));
      expect(await store.sampleCount(), 1);
    });
  });
}
