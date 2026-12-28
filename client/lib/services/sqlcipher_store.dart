import 'package:sqflite_sqlcipher/sqflite.dart';

import 'db_store_base.dart';

/// Encrypted local store (SQLCipher) for iOS/Android. The key lives in the
/// secure storage (Keychain/Keystore) and is created on first use. Web keeps
/// the in-memory store — documented gap (no SQLCipher in the browser).
class SqlcipherLocalStore extends DbStoreBase {
  SqlcipherLocalStore({required this.dbPath, required this.key});

  final String dbPath;
  final String key;

  @override
  late final Database db;

  @override
  Future<void> open() async {
    db = await openDatabase(
      '${dbPath}_sqlcipher.db',
      password: key,
      version: 1,
      onCreate: _createSchema,
    );
  }
}

/// Creates the profile schema; shared by every store variant.
Future<void> _createSchema(Database db, int version) async {
  await db.execute('CREATE TABLE glossary (id INTEGER PRIMARY KEY, term TEXT, note TEXT)');
  await db.execute(
      'CREATE TABLE correction_pairs (id INTEGER PRIMARY KEY, raw TEXT, intended TEXT, released INTEGER)');
  await db.execute('CREATE TABLE phrases (id INTEGER PRIMARY KEY, text TEXT, favourite INTEGER)');
  await db.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT)');
}
