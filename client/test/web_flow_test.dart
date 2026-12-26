import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:unison_voice/services/auth_service.dart';
import 'package:unison_voice/services/device_identity.dart';

/// Step 3 web flow: signed-in returning users skip straight to the app
/// (cookie survives refresh); the login screen offers "Ohne Konto fortfahren".
void main() {
  test('me() with a valid session cookie returns the username (returning user)',
      () async {
    final service = AuthService(
      baseUrl: 'http://localhost:8000',
      storage: InMemoryKeyValueStore(),
      webCookieSession: true,
      httpClient: MockClient((request) async {
        expect(request.url.path, '/auth/me');
        // On web the __Host- cookie rides automatically; no header needed.
        expect(request.headers.containsKey('X-Session-Token'), isFalse);
        return http.Response(jsonEncode({'username': 'pilot01', 'role': 'user'}), 200);
      }),
    );
    expect(await service.me(), 'pilot01');
  });

  test('me() with no cookie returns null (first visit → login step)', () async {
    final service = AuthService(
      baseUrl: 'http://localhost:8000',
      storage: InMemoryKeyValueStore(),
      webCookieSession: true,
      httpClient: MockClient((request) async =>
          http.Response(jsonEncode({'detail': 'unauthorized'}), 401)),
    );
    expect(await service.me(), isNull);
  });

  test('me() offline keeps the flow decision open without crashing', () async {
    final service = AuthService(
      baseUrl: 'http://localhost:8000',
      storage: InMemoryKeyValueStore(),
      webCookieSession: true,
      httpClient: MockClient((request) async => throw Exception('offline')),
    );
    expect(await service.me(), isNull);
  });
}
