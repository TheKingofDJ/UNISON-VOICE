import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'device_identity.dart';
import 'ffi_store.dart';
import '../app_settings.dart';
import 'local_store.dart';
import 'sqlcipher_store.dart';

/// Opens the profile store for the platform:
/// - iOS/Android: SQLCipher, key in the secure storage (Keychain/Keystore),
///   created on first use; user data excluded from cloud backups via the
///   platform backup rules in the runner projects.
/// - Web: in-memory store (documented gap: no SQLCipher in the browser).
class ProfileStoreFactory {
  ProfileStoreFactory({KeyValueStore? storage}) : _storage = storage;

  final KeyValueStore? _storage;

  static const _dbKeyStorageKey = keyProfileDbKey;
  static final Random _random = Random.secure();

  String? _lastKey;

  /// The DB key (for opening the separate training store with the same key).
  String? get lastKey => _lastKey;

  Future<LocalStore> open() async {
    if (kIsWeb) {
      final store = InMemoryLocalStore();
      await store.open();
      return store;
    }
    final keyStore = _storage ?? SecureKeyValueStore();
    var key = await keyStore.read(_dbKeyStorageKey);
    if (key == null || !RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) {
      key = List.generate(32, (_) => _random.nextInt(256))
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      await keyStore.write(_dbKeyStorageKey, key);
    }
    _lastKey = key;
    final store = SqlcipherLocalStore(dbPath: 'unison_profile', key: key);
    await store.open();
    return store;
  }
}
