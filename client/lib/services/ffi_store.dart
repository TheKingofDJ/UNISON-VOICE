import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'db_store_base.dart';

/// ffi-backed store with the same schema and behaviour as the encrypted
/// mobile store. Used on the VM (integration tests) and available for
/// desktop targets; no encryption — SQLCipher native libs are mobile-only.
class FfiLocalStore extends DbStoreBase {
  FfiLocalStore({required this.dbPath});

  final String dbPath;

  @override
  late final Database db;

  @override
  Future<void> open() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(
      '${dbPath}_test.db',
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: _createSchema,
      ),
    );
  }
}

Future<void> _createSchema(Database db, int version) async {
  await db.execute('CREATE TABLE glossary (id INTEGER PRIMARY KEY, term TEXT, note TEXT)');
  await db.execute(
      'CREATE TABLE correction_pairs (id INTEGER PRIMARY KEY, raw TEXT, intended TEXT, released INTEGER)');
  await db.execute('CREATE TABLE phrases (id INTEGER PRIMARY KEY, text TEXT, favourite INTEGER)');
  await db.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT)');
}
