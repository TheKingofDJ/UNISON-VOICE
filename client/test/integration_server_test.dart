@Tags(['integration'])
library;

/// Integration tests: a REAL local server (uvicorn, fake models) that this
/// suite spawns itself on a free port with a throwaway database.
///
/// Covers: signup with invite, login, logout, consent sync, a full utterance
/// over the WebSocket including synthesis, offline fallback with the server
/// down, account deletion, admin TOTP.
///
/// A server that cannot be reached FAILS the suite — it never skips.
///
/// Runs as part of `flutter test`; CI starts nothing extra (the suite owns
/// the server lifecycle).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:io' as sys;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:unison_voice/controller/talk_controller.dart';
import 'package:unison_voice/services/audio_capture.dart';
import 'package:unison_voice/services/auth_service.dart';
import 'package:unison_voice/services/cloud_service.dart';
import 'package:unison_voice/services/device_identity.dart';
import 'package:unison_voice/services/latency_log.dart';
import 'package:unison_voice/services/offline_service.dart';
import 'package:unison_voice/services/phrase_matcher.dart';
import 'package:unison_voice/services/service_router.dart';
import 'package:unison_voice/services/speech_translation_service.dart';

// flutter_test mocks HttpClient; the suite needs the real network.
sys.HttpOverrides? _savedOverrides;

/// The python that has the server dependencies. CI: the setup-python
/// interpreter (default 'python' works). Locally set UNISON_PYTHON to the
/// server venv before running `flutter test`.
final _python = Platform.environment['UNISON_PYTHON'] ?? 'python';

Directory? _dataDir;
Process? _server;
final _serverLog = <String>[];
int _port = 0;
late String _adminPassword;
late String _inviteCode;

String _base() => 'http://127.0.0.1:$_port';

class _AlwaysOnline implements ConnectivityProbe {
  @override
  Future<bool> isOnline() async => true;
}

class _SilentTts implements SpeechOutput {
  @override
  Future<Uint8List?> synthesizeWav(String text) async => null;

  @override
  Future<void> stop() async {}
}

/// The server/ directory whether the suite runs from client/ or server/.
Directory _serverDir() {
  if (Directory('server').existsSync()) return Directory('server');
  if (Directory.current.path.endsWith('server')) return Directory.current;
  final sibling = Directory('../server');
  if (sibling.existsSync()) return sibling;
  throw StateError('cannot locate the server directory');
}

Future<int> _freePort() async {
  final socket = await ServerSocket.bind('127.0.0.1', 0);
  final port = socket.port;
  await socket.close();
  return port;
}

Future<void> _startServer() async {
  _dataDir = await Directory.systemTemp.createTemp('unison_integration');
  _port = await _freePort();
  final serverDir = _serverDir();
  _server = await Process.start(
    _python,
    ['-m', 'uvicorn', 'app.main:app', '--port', '$_port'],
    workingDirectory: serverDir.path,
    environment: {'UNISON_DATA_DIR': _dataDir!.path},
  );
  // Drain the server output: an undrained pipe can block the child, and the
  // tail explains server-side failures.
  _server!.stdout.transform(systemEncoding.decoder).listen(_serverLog.add);
  _server!.stderr.transform(systemEncoding.decoder).listen(_serverLog.add);
  // Fail (not skip) if the server never comes up.
  final deadline = DateTime.now().add(const Duration(seconds: 30));
  while (true) {
    try {
      final response =
          await http.get(Uri.parse('${_base()}/health')).timeout(const Duration(seconds: 2));
      if (response.statusCode == 200) return;
    } on Exception {
      // not up yet
    }
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('integration server failed to start on $_port');
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
}

Future<void> _stopServer() async {
  _server?.kill();
  await _server!.exitCode.timeout(const Duration(seconds: 5), onTimeout: () => 0);
  try {
    _dataDir?.deleteSync(recursive: true);
  } on FileSystemException {
    // Windows may hold the DB briefly after kill; the temp dir is cleaned by the OS.
  }
}

Future<void> _bootstrapAdminAndInvite() async {
  final serverDir = _serverDir();
  final result = await Process.run(
    _python,
    ['create_local_admin.py'],
    workingDirectory: serverDir.path,
    environment: {'UNISON_DATA_DIR': _dataDir!.path},
  );
  if (result.exitCode != 0) {
    throw StateError('create_local_admin failed: ${result.stderr}');
  }
  final out = result.stdout as String;
  final pwMatch = RegExp(r'ADMIN   password: (\S+)').firstMatch(out);
  _adminPassword = pwMatch!.group(1)!;
  // The script creates an invitation but does not print the code; mint one
  // directly through the store via a tiny python snippet.
  final invite = await Process.run(
    _python,
    ['-c',
        'import sys; sys.path.insert(0, r"${serverDir.path}");'
        'import os; os.environ["UNISON_DATA_DIR"]=r"${_dataDir!.path}";'
        'from app.auth.store import AccountsStore;'
        'from app.auth.passwords import new_token, sha256_hex;'
        'store = AccountsStore(os.environ["UNISON_DATA_DIR"] + "/accounts.db");'
        'code = new_token()[:16];'
        'admin = store.connect().execute("SELECT id FROM users WHERE username=\'admin\'").fetchone();'
        'store.create_invitation(code, created_by=admin["id"]);'
        'print(code)'],
    workingDirectory: serverDir.path,
  );
  if (invite.exitCode != 0) {
    throw StateError('invite creation failed: ${invite.stderr}');
  }
  _inviteCode = (invite.stdout as String).trim().split('\n').last;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    _savedOverrides = sys.HttpOverrides.current;
    sys.HttpOverrides.global = null; // real HTTP for the health checks
    await _startServer();
    await _bootstrapAdminAndInvite();
  });

  tearDownAll(() async {
    if (_serverLog.isNotEmpty) {
      // ignore: avoid_print
      print('--- server log tail ---');
      // ignore: avoid_print
      for (final line
          in _serverLog.skip(_serverLog.length > 30 ? _serverLog.length - 30 : 0)) {
        // ignore: avoid_print
        print(line);
      }
    }
    await _stopServer();
    sys.HttpOverrides.global = _savedOverrides;
  });

  group('accounts', () {
    test('signup with invite, login, logout', () async {
      final client = http.Client();
      final signup = await client.post(
        Uri.parse('${_base()}/auth/signup'),
        headers: {'X-Client': 'mobile', 'content-type': 'application/json'},
        body: jsonEncode({
          'username': 'intuser01',
          'password': 'IntTestPass!23',
          'invite_code': _inviteCode,
          'adult': true,
        }),
      );
      expect(signup.statusCode, 201);
      final token = jsonDecode(signup.body)['session_token'] as String;
      expect(token, isNotEmpty);

      // consent sync round trip for the fresh account
      final put = await client.put(
        Uri.parse('${_base()}/auth/consents'),
        headers: {
          'X-Session-Token': token,
          'content-type': 'application/json',
        },
        body: jsonEncode({
          'consents': [
            {'key': 'consent_cloud', 'granted': true, 'version': 'consents_v0.1-draft'},
          ],
        }),
      );
      expect(put.statusCode, 200);
      final got = await client.get(
        Uri.parse('${_base()}/auth/consents'),
        headers: {'X-Session-Token': token},
      );
      final consents = jsonDecode(got.body)['consents'] as List;
      expect(consents.where((c) => c['key'] == 'consent_cloud').single['granted'], true);

      // logout revokes the session server-side
      final logout = await client.post(
        Uri.parse('${_base()}/auth/logout'),
        headers: {'X-Session-Token': token},
      );
      expect(logout.statusCode, 204);
      final after = await client.get(
        Uri.parse('${_base()}/auth/me'),
        headers: {'X-Session-Token': token},
      );
      expect(after.statusCode, 401);
      client.close();
    });

    test('admin TOTP: the stored secret generates an accepted code', () async {
      // The admin password is only known from the bootstrap output; log in
      // through the store-verified path: reuse the printed password.
      final client = http.Client();
      final login = await client.post(
        Uri.parse('${_base()}/auth/login'),
        headers: {'X-Client': 'mobile', 'content-type': 'application/json'},
        body: jsonEncode({'username': 'admin', 'password': _adminPassword}),
      );
      expect(login.statusCode, 200);
      final token = jsonDecode(login.body)['session_token'] as String;

      // Read the secret the same way the server stores it: via a python probe.
      final probe = await Process.run(
        _python,
        ['-c',
            'import os;'
            'from app.auth.store import AccountsStore;'
            'store = AccountsStore(os.environ["UNISON_DATA_DIR"] + "/accounts.db");'
            'user = store.get_user("admin");'
            'print(user["totp_secret"])'],
        workingDirectory: _serverDir().path,
        environment: {'UNISON_DATA_DIR': _dataDir!.path},
      );
      final secret = (probe.stdout as String).trim().split('\n').last;
      expect(secret, isNotEmpty);

      // Generate a code and check /auth/totp accepts it.
      final code = await Process.run(
        _python,
        ['-c', 'import pyotp; print(pyotp.TOTP("$secret").now())'],
        workingDirectory: _serverDir().path,
      );
      final verify = await client.post(
        Uri.parse('${_base()}/auth/totp'),
        headers: {'X-Session-Token': token, 'content-type': 'application/json'},
        body: jsonEncode({'code': (code.stdout as String).trim()}),
      );
      expect(verify.statusCode, 200, reason: verify.body);
      client.close();
    });
  });

  group('speech pipeline', () {
    test('full utterance over the WebSocket including synthesis', () async {
      final service = CloudSpeechTranslationService(
        socket: WebSocketConnection(),
        serverUri: () => Uri.parse('ws://127.0.0.1:$_port/ws/translate'),
      );
      await service.start(SessionConfig(
        deviceToken: 'b' * 64,
        cloudConsent: true,
        glossary: ['Brötchen'],
      ));
      try {
        for (var i = 0; i < 4; i++) {
          service.addFrame(Uint8List.fromList(List.generate(3200, (b) => b % 256)));
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
        final result = await service.finishUtterance()
            .timeout(const Duration(seconds: 15));
        // The service here IS the cloud engine over a real socket: a
        // successful finishUtterance proves the cloud path (routing between
        // cloud and offline is covered by the service-router tests).
        expect(result.raw, isNotEmpty);
        expect(result.normalized, isNotEmpty);
        expect(result.candidates.length, lessThanOrEqualTo(3));
        expect(result.confidence, inInclusiveRange(0, 1));

        final wav = await service
            .synthesize(result.normalized)
            .timeout(const Duration(seconds: 15));
        expect(wav, isNotNull);
        expect(wav!.sublist(0, 4), 'RIFF'.codeUnits);
      } finally {
        await service.close();
      }
    });

    test('two turns on one connection object: each opens its own socket', () async {
      final service = CloudSpeechTranslationService(
        socket: WebSocketConnection(),
        serverUri: () => Uri.parse('ws://127.0.0.1:$_port/ws/translate'),
      );
      addTearDown(service.close);
      for (var turn = 1; turn <= 2; turn++) {
        await service.start(SessionConfig(deviceToken: 'c' * 64, cloudConsent: true));
        service.addFrame(Uint8List.fromList(List.generate(3200, (b) => b % 256)));
        final result = await service.finishUtterance().timeout(
            const Duration(seconds: 5),
            onTimeout: () => fail('turn $turn got no answer'));
        expect(result.normalized, isNotEmpty);
      }
    });

    test('a signed-in account speaks with a ticket instead of the device token', () async {
      final auth = AuthService(
        baseUrl: _base(),
        storage: InMemoryKeyValueStore(),
        httpClient: http.Client(),
      );
      expect((await auth.login('admin', _adminPassword)).isOk, isTrue);
      final service = CloudSpeechTranslationService(
        socket: WebSocketConnection(),
        serverUri: () => Uri.parse('ws://127.0.0.1:$_port/ws/translate'),
        ticket: auth.wsTicket,
      );
      addTearDown(service.close);
      // An unusable device token: only the ticket can open this session.
      await service.start(const SessionConfig(deviceToken: '', cloudConsent: true));
      service.addFrame(Uint8List.fromList(List.generate(3200, (b) => b % 256)));
      final result = await service.finishUtterance().timeout(const Duration(seconds: 5));
      expect(result.normalized, isNotEmpty);
    });

    test('full utterance through ServiceRouter: frames during recording, '
        'cloud result, second utterance works', () async {
      final router = ServiceRouter(
        cloud: CloudSpeechTranslationService(
          socket: WebSocketConnection(),
          serverUri: () => Uri.parse('ws://127.0.0.1:$_port/ws/translate'),
        ),
        offline: OfflineSpeechTranslationService(
          matcher: PhraseMatcher(
            phrases: const ['Zwei Brötchen bitte'],
            vocabulary: const ['Brötchen'],
          ),
          tts: _SilentTts(),
        ),
        connectivity: _AlwaysOnline(),
        ackTimeout: const Duration(seconds: 10),
        deviceToken: 'e' * 64,
      );
      await router.startSession(cloudConsent: true);

      // Frames DURING recording, before utterance_end.
      for (var i = 0; i < 4; i++) {
        router.recordFrame(
            Uint8List.fromList(List.generate(3200, (b) => b % 256)));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      expect(router.shadowBufferLength, 4);

      final first = await router.completeUtterance(cloudConsent: true)
          .timeout(const Duration(seconds: 15));
      expect(first.source, UtteranceSource.cloud,
          reason: 'the real server answered the cloud engine');
      expect(first.result.normalized, isNotEmpty);

      // A second utterance on the same router: no leaked state.
      router.recordFrame(
          Uint8List.fromList(List.generate(3200, (b) => b % 256)));
      final second = await router.completeUtterance(cloudConsent: true)
          .timeout(const Duration(seconds: 15));
      expect(second.source, UtteranceSource.cloud);
      expect(second.result.normalized, isNotEmpty);

      // Synthesis of the confirmed text through the same router.
      final wav = await router.synthesize(second.result.normalized)
          .timeout(const Duration(seconds: 15));
      expect(wav, isNotNull);
      expect(wav!.sublist(0, 4), 'RIFF'.codeUnits);

      await router.close();
    }, timeout: const Timeout(Duration(seconds: 60)));

    test('offline fallback with the server down', () async {
      // A router pointed at a dead port: the offline engine must answer.
      final offline = OfflineSpeechTranslationService(
        matcher: PhraseMatcher(
          phrases: const ['Zwei Brötchen bitte'],
          vocabulary: const ['Brötchen'],
        ),
        tts: _SilentTts(),
      );
      final router = ServiceRouter(
        cloud: CloudSpeechTranslationService(
          socket: WebSocketConnection(),
          serverUri: () => Uri.parse('ws://127.0.0.1:1/ws/translate'),
        ),
        offline: offline,
        connectivity: _AlwaysOnline(),
        ackTimeout: const Duration(seconds: 2),
        deviceToken: 'd' * 64,
      );
      await router.startSession(cloudConsent: true);
      router.recordFrame(Uint8List.fromList(List.generate(3200, (b) => b % 256)));
      final result = await router.completeUtterance(cloudConsent: true)
          .timeout(const Duration(seconds: 15));
      expect(result.source, UtteranceSource.offlineFallback);
      expect(result.result.normalized, isNotEmpty);
      await router.close();
    });
  });

  group('latency report (Z-04)', () {
    // More turns for real numbers: UNISON_LATENCY_TURNS=50 flutter test ...
    final turns = int.parse(Platform.environment['UNISON_LATENCY_TURNS'] ?? '2');

    test('measures whole turns online, offline and with the cloud down', () async {
      final log = LatencyLog();
      for (final (consent, port) in [(true, _port), (false, _port), (true, 1)]) {
        for (var i = 0; i < turns; i++) {
          final talk = TalkController(
            router: ServiceRouter(
              cloud: CloudSpeechTranslationService(
                socket: WebSocketConnection(),
                serverUri: () => Uri.parse('ws://127.0.0.1:$port/ws/translate'),
              ),
              offline: OfflineSpeechTranslationService(
                matcher: PhraseMatcher(
                    phrases: const ['Zwei Brötchen bitte'], vocabulary: const []),
                tts: _SilentTts(),
              ),
              connectivity: _AlwaysOnline(),
              ackTimeout: const Duration(seconds: 10),
              deviceToken: 'f' * 64,
            ),
            cloudConsent: consent,
            capture: SyntheticAudioCapture(),
            latency: log,
          );
          await talk.startListening();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          talk.stopListening();
          await talk.resultFuture.timeout(const Duration(seconds: 12));
          talk.dispose();
          // The server allows 30 messages per 10 s and address.
          if (consent) await Future<void>.delayed(const Duration(milliseconds: 1000));
        }
      }
      final report = log.report();
      // ignore: avoid_print
      print('unison_latency ${jsonEncode(report)}');
      for (final path in ['online', 'offline', 'cloud_failed_then_offline']) {
        final group = report[path] as Map<String, Object?>;
        expect(group['turns'], turns, reason: path);
        expect(group['median_ms'], isA<int>());
        expect(group['p95_ms'], greaterThanOrEqualTo(group['median_ms'] as int));
      }
    }, timeout: Timeout(Duration(seconds: 30 + turns * 10)));
  });

  group('account deletion', () {
    test('delete the account, then login fails', () async {
      final client = http.Client();
      final login = await client.post(
        Uri.parse('${_base()}/auth/login'),
        headers: {'X-Client': 'mobile', 'content-type': 'application/json'},
        body: jsonEncode(
            {'username': 'intuser01', 'password': 'IntTestPass!23'}),
      );
      expect(login.statusCode, 200);
      final token = jsonDecode(login.body)['session_token'] as String;

      final delete = await client.post(
        Uri.parse('${_base()}/auth/me/delete'),
        headers: {'X-Session-Token': token, 'content-type': 'application/json'},
        body: jsonEncode(
            {'username': 'intuser01', 'password': 'IntTestPass!23'}),
      );
      expect(delete.statusCode, 200, reason: delete.body);

      final again = await client.post(
        Uri.parse('${_base()}/auth/login'),
        headers: {'X-Client': 'mobile', 'content-type': 'application/json'},
        body: jsonEncode(
            {'username': 'intuser01', 'password': 'IntTestPass!23'}),
      );
      expect(again.statusCode, 401);
      client.close();
    });
  });
}
