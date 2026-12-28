import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/local_store.dart';

void main() {
  late LocalStore store;

  setUp(() async {
    store = InMemoryLocalStore();
    await store.open();
  });

  test('glossary entries round-trip with add/edit/delete', () async {
    final id = await store.addGlossary('Brötchen', 'Bakery item');
    expect((await store.glossary()).first.term, 'Brötchen');

    await store.updateGlossary(id, 'Brötchen', 'Round bread roll');
    final afterEdit = await store.glossary();
    expect(afterEdit.single.note, 'Round bread roll');

    await store.deleteGlossary(id);
    expect(await store.glossary(), isEmpty);
  });

  test('correction pairs store raw and intended plus released flag', () async {
    final id = await store.addCorrectionPair('arzt gegangen', 'zum Arzt gegangen');
    final pairs = await store.correctionPairs();
    expect(pairs.single.raw, 'arzt gegangen');
    expect(pairs.single.intended, 'zum Arzt gegangen');
    expect(pairs.single.released, isFalse, reason: 'learning uses only released data (Z-25)');

    await store.setCorrectionPairReleased(id, true);
    expect((await store.correctionPairs()).single.released, isTrue);
  });

  test('phrases and favourites round-trip', () async {
    final id = await store.addPhrase('Ich brauche Hilfe', favourite: true);
    final phrases = await store.phrases();
    expect(phrases.single.text, 'Ich brauche Hilfe');
    expect(phrases.single.favourite, isTrue);

    await store.deletePhrase(id);
    expect(await store.phrases(), isEmpty);
  });

  test('settings round-trip with output mode defaulting to review', () async {
    expect(await store.setting('output_mode'), isNull);
    await store.setSetting('output_mode', 'review');
    expect(await store.setting('output_mode'), 'review');
  });

  test('deleteAllData wipes every table', () async {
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
}
