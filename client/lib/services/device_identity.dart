import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Minimal key-value abstraction so identity works in tests and on web
/// (web: flutter_secure_storage falls back to encrypted local storage).
abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureKeyValueStore implements KeyValueStore {
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Generates and persists the per-device token used to authenticate
/// WebSocket sessions (prototype-grade; see docs/threat-model.md).
class DeviceIdentity {
  static const _tokenKey = 'device_token';
  static final Random _random = Random.secure();

  final KeyValueStore store;
  String? _cached;

  DeviceIdentity(this.store);

  Future<String> deviceToken() async {
    final existing = _cached ?? await store.read(_tokenKey);
    if (existing != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(existing)) {
      _cached = existing;
      return existing;
    }
    final token = _generate();
    await store.write(_tokenKey, token);
    _cached = token;
    return token;
  }

  Future<void> deleteToken() async {
    _cached = null;
    await store.delete(_tokenKey);
  }

  static String _generate() =>
      List.generate(32, (_) => _random.nextInt(256)).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// In-memory key-value store for tests and the web demo.
class InMemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}
