import 'local_store.dart';
import 'package:sqflite_common/sqlite_api.dart';

/// Shared SQL logic for profile stores. Subclasses choose how the Database is
/// opened: SQLCipher with a password on mobile (SqlcipherLocalStore), plain
/// ffi in tests. The schema and behaviour are identical.
abstract class DbStoreBase implements LocalStore {
  Database get db;

  @override
  Future<int> addGlossary(String term, String? note) async =>
      db.insert('glossary', {'term': term, 'note': note});

  @override
  Future<List<GlossaryEntry>> glossary() async {
    final rows = await db.query('glossary', orderBy: 'id');
    return rows
        .map((r) => GlossaryEntry(id: r['id'] as int, term: r['term'] as String, note: r['note'] as String?))
        .toList();
  }

  @override
  Future<void> updateGlossary(int id, String term, String? note) async =>
      db.update('glossary', {'term': term, 'note': note}, where: 'id = ?', whereArgs: [id]);

  @override
  Future<void> deleteGlossary(int id) async => db.delete('glossary', where: 'id = ?', whereArgs: [id]);

  @override
  Future<int> addCorrectionPair(String raw, String intended) async =>
      db.insert('correction_pairs', {'raw': raw, 'intended': intended, 'released': 0});

  @override
  Future<List<CorrectionPair>> correctionPairs() async {
    final rows = await db.query('correction_pairs', orderBy: 'id');
    return rows
        .map((r) => CorrectionPair(
              id: r['id'] as int,
              raw: r['raw'] as String,
              intended: r['intended'] as String,
              released: (r['released'] as int) == 1,
            ))
        .toList();
  }

  @override
  Future<void> setCorrectionPairReleased(int id, bool released) async =>
      db.update('correction_pairs', {'released': released ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  @override
  Future<void> deleteCorrectionPair(int id) async =>
      db.delete('correction_pairs', where: 'id = ?', whereArgs: [id]);

  @override
  Future<int> addPhrase(String text, {bool favourite = false}) async =>
      db.insert('phrases', {'text': text, 'favourite': favourite ? 1 : 0});

  @override
  Future<List<Phrase>> phrases() async {
    final rows = await db.query('phrases', orderBy: 'id');
    return rows
        .map((r) => Phrase(
              id: r['id'] as int,
              text: r['text'] as String,
              favourite: (r['favourite'] as int) == 1,
            ))
        .toList();
  }

  @override
  Future<void> deletePhrase(int id) async => db.delete('phrases', where: 'id = ?', whereArgs: [id]);

  @override
  Future<String?> setting(String key) async {
    final rows = await db.query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  @override
  Future<void> setSetting(String key, String value) async =>
      db.insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> deleteSetting(String key) async =>
      db.delete('settings', where: 'key = ?', whereArgs: [key]);

  @override
  Future<void> deleteAllData() async {
    await db.delete('glossary');
    await db.delete('correction_pairs');
    await db.delete('phrases');
    // The unsent consent queue and the last account survive: a withdrawal
    // made offline must still reach the server after a local wipe.
    await db.delete(
      'settings',
      where: 'key != ? AND key NOT LIKE ?',
      whereArgs: [lastAccountSettingKey, '$consentQueueSettingPrefix%'],
    );
  }

  @override
  Future<void> close() async => db.close();
}
