import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/device_identity.dart';

class InMemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

void main() {
  test('token is a 64-character hex string', () async {
    final identity = DeviceIdentity(InMemoryKeyValueStore());
    final token = await identity.deviceToken();
    expect(token, hasLength(64));
    expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(token), isTrue);
  });

  test('token is stable across calls and reloads', () async {
    final store = InMemoryKeyValueStore();
    final identity = DeviceIdentity(store);
    final first = await identity.deviceToken();
    final second = await identity.deviceToken();
    final reloaded = DeviceIdentity(store);
    expect(first, second);
    expect(first, await reloaded.deviceToken());
  });

  test('deleteToken forces a fresh token', () async {
    final store = InMemoryKeyValueStore();
    final identity = DeviceIdentity(store);
    final first = await identity.deviceToken();
    await identity.deleteToken();
    expect(await identity.deviceToken(), isNot(first));
  });
}
