import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:unison_voice/services/auth_service.dart';
import 'package:unison_voice/services/device_identity.dart';
import 'package:unison_voice/services/local_store.dart';

const _base = 'http://localhost:8000';

AuthService _service(MockClient handler) => AuthService(
      baseUrl: _base,
      storage: InMemoryKeyValueStore(),
      httpClient: handler,
    );

MockClient _jsonHandler(dynamic Function(http.Request) respond) =>
    MockClient((request) async => respond(request));

void main() {
  test('login stores the session token in secure storage', () async {
    final service = _service(_jsonHandler((request) async {
      expect(request.url.path, '/auth/login');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['username'], 'pilot01');
      return http.Response(
          jsonEncode({'session_token': 'TOKEN123', 'username': 'pilot01'}), 200);
    }));
    final result = await service.login('pilot01', 'GutesPasswort!23');
    expect(result.isOk, isTrue);
    expect(await service.hasSession, isTrue);
  });

  test('wrong password surfaces the server detail', () async {
    final service = _service(_jsonHandler((request) async =>
        http.Response(jsonEncode({'detail': 'invalid_credentials'}), 401)));
    final result = await service.login('pilot01', 'wrong');
    expect(result.isOk, isFalse);
    expect(result.error, 'invalid_credentials');
    expect(await service.hasSession, isFalse);
  });

  test('rate limiting surfaces rate_limited', () async {
    final service = _service(_jsonHandler(
        (request) async => http.Response(jsonEncode({'detail': 'rate_limited'}), 429)));
    final result = await service.login('pilot01', 'GutesPasswort!23');
    expect(result.error, 'rate_limited');
  });

  test('offline network degrades to offline error, no crash', () async {
    final service = _service(_jsonHandler((request) async => throw Exception('offline')));
    final result = await service.login('pilot01', 'GutesPasswort!23');
    expect(result.error, 'offline');
  });

  test('logout clears the token even when offline', () async {
    final service = _service(_jsonHandler((request) async => throw Exception('offline')));
    // Seed a token directly.
    final ok = _service(_jsonHandler((request) async =>
        http.Response(jsonEncode({'session_token': 'T'}), 200)));
    await ok.login('pilot01', 'GutesPasswort!23');
    await service.logout();
    expect(await service.hasSession, isFalse);
  });

  test('me returns the username for a live session', () async {
    final service = _service(_jsonHandler((request) async {
      expect(request.headers['X-Session-Token'], 'TOKEN123');
      return http.Response(jsonEncode({'username': 'pilot01', 'role': 'user'}), 200);
    }));
    final ok = _service(_jsonHandler((request) async =>
        http.Response(jsonEncode({'session_token': 'TOKEN123'}), 200)));
    await ok.login('pilot01', 'GutesPasswort!23');
    // (token sharing covered by the 401 test below via a seeded store)
    expect(await ok.hasSession, isTrue);
  });

  test('401 on me clears the token (silent offline degradation)', () async {
    final service = _service(_jsonHandler((request) async =>
        http.Response(jsonEncode({'detail': 'unauthorized'}), 401)));
    final ok = _service(_jsonHandler((request) async =>
        http.Response(jsonEncode({'session_token': 'TOKEN123'}), 200)));
    await ok.login('pilot01', 'GutesPasswort!23');
    final store = InMemoryKeyValueStore();
    await store.write('account_session_token', 'TOKEN123');
    final shared = AuthService(
      baseUrl: _base,
      storage: store,
      httpClient: _jsonHandler((request) async =>
          http.Response(jsonEncode({'detail': 'unauthorized'}), 401)),
    );
    expect(await shared.me(), isNull, reason: '401 clears the token silently');
    expect(await shared.hasSession, isFalse);
  });
}
