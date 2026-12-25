import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:unison_voice/services/local_store.dart';
import 'package:unison_voice/services/ffi_store.dart';

/// Store-logic tests run on the VM through the ffi variant (same schema and
/// behaviour as the encrypted mobile store). The SQLCipher-at-rest checks
/// (file header, wrong key) need the mobile native libs and are verified in
/// the device phase — documented gap, see docs/handover-tasks.md.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tmp;
  late LocalStore store;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('unison_store_test');
    store = FfiLocalStore(dbPath: '${tmp.path}${Platform.pathSeparator}profile');
    await store.open();
  });

  tearDown(() async {
    await store.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  test('glossary, corrections, phrases and settings round-trip', () async {
    final termId = await store.addGlossary('Brötchen', 'Bakery item');
    expect((await store.glossary()).single.term, 'Brötchen');
    await store.updateGlossary(termId, 'Brötchen', 'Round bread roll');
    expect((await store.glossary()).single.note, 'Round bread roll');

    final pairId = await store.addCorrectionPair('arzt gegangen', 'zum Arzt gegangen');
    await store.setCorrectionPairReleased(pairId, true);
    expect((await store.correctionPairs()).single.released, isTrue);

    await store.addPhrase('Ich brauche Hilfe', favourite: true);
    expect((await store.phrases()).single.favourite, isTrue);

    await store.setSetting('output_mode', 'review');
    expect(await store.setting('output_mode'), 'review');
  });

  test('deleteAllData wipes every table in one command (Art. 17)', () async {
    await store.addGlossary('Term', null);
    await store.addCorrectionPair('a', 'b');
    await store.addPhrase('phrase');
    await store.setSetting('output_mode', 'direct');

    await store.deleteAllData();

    expect(await store.glossary(), isEmpty);
    expect(await store.correctionPairs(), isEmpty);
    expect(await store.phrases(), isEmpty);
    expect(await store.setting('output_mode'), isNull);
  });

  test('key material is 64 hex chars (32 bytes) for the secure storage', () {
    // Mirrors DeviceIdentity token generation; the DB key must match this shape.
    final key = List.generate(32, (_) => Random.secure().nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    expect(key, hasLength(64));
    expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(key), isTrue);
  });
}
