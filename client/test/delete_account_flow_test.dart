import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:unison_voice/services/auth_service.dart';
import 'package:unison_voice/services/device_identity.dart';

/// Security-review fix: local data must be wiped ONLY after the server
/// confirms the deletion password. Wrong password or offline keeps everything.
void main() {
  test('deleteAccount returns null on server confirmation', () async {
    final service = AuthService(
      baseUrl: 'http://localhost:8000',
      storage: InMemoryKeyValueStore(),
      httpClient: MockClient((request) async {
        expect(request.url.path, '/auth/me/delete');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['password'], 'GutesPasswort!23');
        return http.Response(jsonEncode({'deleted': true}), 200);
      }),
    );
    final error = await service.deleteAccount('pilot01', 'GutesPasswort!23');
    expect(error, isNull);
    expect(await service.hasSession, isFalse, reason: 'token cleared after deletion');
  });

  test('deleteAccount reports invalid_credentials and keeps the token', () async {
    final store = InMemoryKeyValueStore();
    await store.write('account_session_token', 'TOKEN123');
    final service = AuthService(
      baseUrl: 'http://localhost:8000',
      storage: store,
      httpClient: MockClient((request) async =>
          http.Response(jsonEncode({'detail': 'invalid_credentials'}), 401)),
    );
    final error = await service.deleteAccount('pilot01', 'Falsch!12345678');
    expect(error, 'invalid_credentials');
    expect(await service.hasSession, isTrue,
        reason: 'wrong password must NOT clear the session');
  });

  test('deleteAccount reports offline and keeps the token', () async {
    final store = InMemoryKeyValueStore();
    await store.write('account_session_token', 'TOKEN123');
    final service = AuthService(
      baseUrl: 'http://localhost:8000',
      storage: store,
      httpClient: MockClient((request) async => throw Exception('offline')),
    );
    final error = await service.deleteAccount('pilot01', 'GutesPasswort!23');
    expect(error, 'offline');
    expect(await service.hasSession, isTrue,
        reason: 'offline must NOT clear the session');
  });

  test('deleteAccount reports rate_limited', () async {
    final service = AuthService(
      baseUrl: 'http://localhost:8000',
      storage: InMemoryKeyValueStore(),
      httpClient: MockClient((request) async =>
          http.Response(jsonEncode({'detail': 'rate_limited'}), 429)),
    );
    final error = await service.deleteAccount('pilot01', 'GutesPasswort!23');
    expect(error, 'rate_limited');
  });
}
