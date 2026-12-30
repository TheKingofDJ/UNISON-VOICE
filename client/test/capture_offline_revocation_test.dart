/// The real app, end to end: saved samples, an offline withdrawal, a
/// restart, a reconnect. The consent stays off, the queued withdrawal
/// reaches the account before the older server value is read, and the
/// samples and audio stay gone — nothing is saved again.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:unison_voice/app_router.dart';
import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/services/auth_service.dart';
import 'package:unison_voice/services/audio_capture.dart';
import 'package:unison_voice/services/device_identity.dart';
import 'package:unison_voice/services/local_store.dart' show InMemoryLocalStore;
import 'package:unison_voice/services/training_store.dart';

/// A fake microphone: emits real PCM frames after start.
class _FakeMic implements AudioCapture {
  final List<void Function(Uint8List pcm)> _listeners = [];
  Timer? _timer;
  int _frame = 0;

  @override
  Future<void> start(void Function(Uint8List pcm) onFrame) async {
    _listeners.add(onFrame);
    _timer = Timer.periodic(const Duration(milliseconds: 60), (_) {
      _frame++;
      for (final listener in _listeners) {
        listener(Uint8List.fromList(
            List.generate(3200, (i) => (i + _frame * 7) % 256)));
      }
    });
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    _listeners.clear(); // a disposed controller must not receive frames
  }
}

/// A fake Unison backend that can go offline.
class _FakeServer {
  bool online = true;
  final Map<String, bool> consents = {};

  http.Client client() => MockClient((request) async {
        if (!online) throw Exception('offline');
        switch (request.url.path) {
          case '/auth/me':
            return _json({'username': 'ada'});
          case '/auth/consents':
            if (request.method == 'GET') {
              return _json({
                'consents': [
                  for (final entry in consents.entries)
                    {
                      'key': entry.key,
                      'granted': entry.value,
                      'version': 'consents_v0.1-draft',
                    },
                ],
              });
            }
            if (request.method == 'PUT') {
              final batch = (jsonDecode(request.body)['consents'] as List)
                  .cast<Map<String, dynamic>>();
              for (final item in batch) {
                consents[item['key'] as String] = item['granted'] == true;
              }
              return _json({'consents': []});
            }
        }
        return http.Response('not found', 404);
      });

  http.Response _json(Map<String, dynamic> body) =>
      http.Response(jsonEncode(body), 200, headers: {
        'content-type': 'application/json',
      });
}

const _token = 'a1b2c3d4e5f60718293a4b5c6d7e8f90'; // 32 hex chars

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'saved samples, offline withdrawal, restart, reconnect: '
      'consent stays off, samples and audio stay gone', (tester) async {
    final store = InMemoryLocalStore(); // the device database
    final training = MemoryTrainingStore(); // same DB across restarts
    final mic = _FakeMic();
    final server = _FakeServer();
    final auth = AuthService(
      baseUrl: 'http://localhost:8000',
      storage: InMemoryKeyValueStore()..data['account_session_token'] = 't',
      httpClient: server.client(),
    );
    addTearDown(mic.stop);
    FlutterSecureStorage.setMockInitialValues({
      'device_token': '$_token$_token',
      'account_session_token': 't',
    });

    Future<void> pumpApp(ConsentController consent) async {
      // Tear the previous app down first: pumping AppScope again would
      // reuse the existing State (no real restart).
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(AppScope(
        store: store,
        consent: consent,
        training: training,
        capture: mic,
        auth: auth,
      ));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpAndSettle();
    }

    Future<void> recordAndConfirm() async {
      final micButton = find.byIcon(Icons.mic);
      final gesture = await tester.startGesture(tester.getCenter(micButton));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sprechen'));
      await tester.pumpAndSettle();
      await mic.stop();
    }

    // Session 1 — online: the account grants everything, a sample is saved.
    var consent = ConsentController(store);
    await pumpApp(consent);
    await consent.setCloudAllowed(true);
    await consent.setStoreAllowed(true);
    await consent.setRecordingsAllowed(true);
    await tester.pumpAndSettle();
    // Cloud is granted, so the gate's CTA reads 'Weiter' (not the offline
    // variant).
    await tester.tap(find.text('Weiter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    await recordAndConfirm();
    expect(await training.sampleCount(), 1);
    expect(training.audioLength, greaterThan(0));

    // The network drops. The user withdraws — the push fails, everything
    // local is purged at once.
    server.online = false;
    await consent.setStoreAllowed(false);
    await consent.setRecordingsAllowed(false);
    await tester.pumpAndSettle();
    expect(await training.sampleCount(), 0);
    expect(training.audioLength, 0);

    // Restart while still offline: a fresh controller over the same stores.
    consent = ConsentController(store);
    await pumpApp(consent);
    expect(consent.storeAllowed, isFalse, reason: 'still withdrawn locally');

    // Reconnect: open the settings while still offline (the account screen
    // offers the login tile), then bring the network back. The sync
    // (account screen → back) must keep the withdrawn consent off.
    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    server.online = true;
    await tester.tap(find.text('Anmelden'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton)); // pop → onAccountChanged → sync
    await tester.pumpAndSettle();

    await tester.tap(find.byType(BackButton)); // settings → home
    await tester.pumpAndSettle();

    expect(consent.storeAllowed, isFalse,
        reason: 'an older server value must not re-enable the withdrawal');
    expect(server.consents['consent_store'], isFalse,
        reason: 'the queued withdrawal reached the account');
    expect(await training.sampleCount(), 0);
    expect(training.audioLength, 0);

    // And recording again saves nothing.
    await tester.tap(find.text('Sprechen'));
    await tester.pumpAndSettle();
    await recordAndConfirm();
    expect(await training.sampleCount(), 0);
    expect(training.audioLength, 0);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
