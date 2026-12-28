import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:unison_voice/services/auth_service.dart';
import 'package:unison_voice/services/device_identity.dart';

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
    final service = _service(_jsonHandler((request) async {
      if (request.url.path.endsWith('/auth/logout')) {
        throw Exception('offline');
      }
      return http.Response(jsonEncode({'session_token': 'T'}), 200);
    }));
    await service.login('pilot01', 'GutesPasswort!23');
    expect(await service.hasSession, isTrue);
    // The logout POST itself fails (offline) — the local token still goes.
    await service.logout();
    expect(await service.hasSession, isFalse);
  });

  test('me returns the username for a live session', () async {
    final seenHeaders = <String, String>{};
    final service = _service(_jsonHandler((request) async {
      seenHeaders.addAll(request.headers);
      if (request.url.path.endsWith('/auth/login')) {
        return http.Response(jsonEncode({'session_token': 'T'}), 200);
      }
      return http.Response(jsonEncode({'username': 'pilot01', 'role': 'user'}), 200);
    }));
    await service.login('pilot01', 'GutesPasswort!23');
    expect(await service.me(), 'pilot01');
    expect(seenHeaders['X-Session-Token'], 'T',
        reason: 'the stored session token rides the request');
  });

  test('401 on me clears the token (silent offline degradation)', () async {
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

  group('WebSocket ticket', () {
    http.Response answer(http.Request request) => switch (request.url.path) {
          '/auth/login' => http.Response(jsonEncode({'session_token': 'S1'}), 200),
          '/auth/me' => http.Response(jsonEncode({'username': 'pilot01'}), 200),
          '/auth/logout' => http.Response('', 204),
          '/auth/ws-ticket' => http.Response(jsonEncode({'ticket': 'T1', 'expires_in': 30}), 200),
          _ => http.Response('', 404),
        };

    AuthService web(MockClient handler) => AuthService(
          baseUrl: _base,
          storage: InMemoryKeyValueStore(),
          httpClient: handler,
          webCookieSession: true,
        );

    test('is requested with the account session', () async {
      http.Request? asked;
      final service = _service(_jsonHandler((request) {
        if (request.url.path == '/auth/ws-ticket') asked = request;
        return answer(request);
      }));
      await service.login('pilot01', 'GutesPasswort!23');
      expect(await service.wsTicket(), 'T1');
      expect(asked!.method, 'POST');
      expect(asked!.headers['X-Session-Token'], 'S1');
    });

    test('is not requested without an account', () async {
      final service = _service(_jsonHandler((_) => fail('no request expected')));
      expect(await service.wsTicket(), isNull);
    });

    test('on the web only while the cookie session is known to be live', () async {
      final paths = <String>[];
      final service = web(_jsonHandler((request) {
        paths.add(request.url.path);
        return answer(request);
      }));
      expect(await service.wsTicket(), isNull);
      expect(paths, isEmpty);
      await service.me();
      expect(await service.wsTicket(), 'T1');
      await service.logout();
      expect(await service.wsTicket(), isNull);
    });

    test('any failure means no ticket, never an error', () async {
      for (final fail in <http.Response Function()>[
        () => http.Response(jsonEncode({'detail': 'unauthorized'}), 401),
        () => http.Response(jsonEncode({'detail': 'Not Found'}), 404),
        () => http.Response('<html>captive portal</html>', 200),
        () => http.Response('{}', 200),
        () => throw Exception('offline'),
      ]) {
        final service = _service(_jsonHandler((request) =>
            request.url.path == '/auth/ws-ticket' ? fail() : answer(request)));
        await service.login('pilot01', 'GutesPasswort!23');
        expect(await service.wsTicket(), isNull);
      }
    });
  });

  group('logout while offline is revoked on the next contact', () {
    late InMemoryKeyValueStore storage;
    late bool online;
    late List<String?> revoked;
    late List<String> paths;
    var issued = 0;

    AuthService build({bool web = false}) => AuthService(
          baseUrl: _base,
          storage: storage,
          webCookieSession: web,
          httpClient: MockClient((request) async {
            if (!online) throw http.ClientException('offline');
            paths.add(request.url.path);
            switch (request.url.path) {
              case '/auth/login':
                return http.Response(
                    jsonEncode({'session_token': 'T${++issued}'}), 200);
              case '/auth/logout':
                revoked.add(request.headers['X-Session-Token']);
                return http.Response('', 204);
              default:
                return http.Response(jsonEncode({'username': 'pilot01'}), 200);
            }
          }),
        );

    setUp(() {
      storage = InMemoryKeyValueStore();
      online = true;
      revoked = [];
      paths = [];
      issued = 0;
    });

    test('the queued token survives a restart and is revoked by me()', () async {
      final service = build();
      await service.login('pilot01', 'GutesPasswort!23');
      online = false;
      await service.logout();
      expect(await service.hasSession, isFalse);
      expect(revoked, isEmpty);

      online = true;
      final restarted = build();
      expect(await restarted.me(), isNull, reason: 'still logged out');
      await pumpEventQueue();
      expect(revoked, ['T1']);

      await restarted.me();
      await pumpEventQueue();
      expect(revoked, ['T1'], reason: 'revoked once, then forgotten');
    });

    test('a later login revokes the old session, never the new one', () async {
      final service = build();
      await service.login('pilot01', 'GutesPasswort!23');
      online = false;
      await service.logout();
      online = true;
      await service.login('pilot01', 'GutesPasswort!23');
      await pumpEventQueue();
      expect(revoked, ['T1']);
      expect(await service.me(), 'pilot01');
      await pumpEventQueue();
      expect(revoked, ['T1']);
    });

    test('several offline logouts are all revoked', () async {
      await storage.write('account_session_token', 'A');
      online = false;
      await build().logout();
      await storage.write('account_session_token', 'B');
      await build().logout();
      online = true;
      await build().flushPendingRevocations();
      expect(revoked, ['A', 'B']);
    });

    test('a logout during a running revocation joins that run', () async {
      await storage.write('account_session_token', 'B');
      await storage.write('pending_session_revocations', jsonEncode(['A']));
      final gate = Completer<void>();
      final service = AuthService(
        baseUrl: _base,
        storage: storage,
        httpClient: MockClient((request) async {
          await gate.future;
          revoked.add(request.headers['X-Session-Token']);
          return http.Response('', 204);
        }),
      );
      final running = service.flushPendingRevocations();
      await pumpEventQueue();
      final loggedOut = service.logout();
      await pumpEventQueue();
      gate.complete();
      await Future.wait([running, loggedOut]);
      expect(revoked, ['A', 'B']);
      expect(storage.data, isEmpty);
    });

    test('an answer that is not from the logout endpoint keeps the token queued',
        () async {
      await storage.write('account_session_token', 'A');
      final portal = AuthService(
        baseUrl: _base,
        storage: storage,
        httpClient: MockClient((_) async => http.Response('<html>', 200)),
      );
      await portal.logout();
      await build().flushPendingRevocations();
      expect(revoked, ['A']);
    });

    test('online logout revokes at once and leaves nothing queued', () async {
      final service = build();
      await service.login('pilot01', 'GutesPasswort!23');
      await service.logout();
      expect(revoked, ['T1']);
      expect(storage.data, isEmpty);
    });

    test('web: the cookie session stays logged out until it is revoked',
        () async {
      online = false;
      await build(web: true).logout();

      final reloaded = build(web: true);
      expect(await reloaded.me(), isNull);
      expect((await reloaded.login('pilot01', 'GutesPasswort!23')).error, 'offline');

      online = true;
      expect(await reloaded.me(), 'pilot01',
          reason: 'the mock has no cookies; only the order matters here');
      expect(paths, ['/auth/logout', '/auth/me'],
          reason: 'the old cookie is revoked before anything uses it');
    });
  });
}
