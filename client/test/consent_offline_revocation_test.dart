/// An offline consent withdrawal must survive a restart and a reconnect:
/// the queued change is sent before the account is read, an older server
/// value never re-enables it, and no new samples are saved (GDPR Art. 7(3),
/// Art. 9: revocation as easy as granting, enforced end to end).
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/services/auth_service.dart';
import 'package:unison_voice/services/consent_sync.dart';
import 'package:unison_voice/services/device_identity.dart';
import 'package:unison_voice/services/local_store.dart' show InMemoryLocalStore;
import 'package:unison_voice/services/sample_capture.dart';
import 'package:unison_voice/services/training_store.dart';

/// A fake Unison backend: answers /auth/me and /auth/consents, and can go
/// offline (every request throws — like saveConsents returning false).
class _FakeServer {
  bool online = true;
  final Map<String, bool> consents = {};
  final List<Map<String, dynamic>> savedBatches = [];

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
              savedBatches.add(Map.of(batch.first));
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an offline withdrawal survives restart and reconnect', () async {
    final store = InMemoryLocalStore(); // the device database
    final training = MemoryTrainingStore();
    final server = _FakeServer();
    final auth = AuthService(
      baseUrl: 'http://localhost:8000',
      storage: InMemoryKeyValueStore()..data['account_session_token'] = 't',
      httpClient: server.client(),
    );

    // The app's wiring: every consent change goes through persistConsents.
    // onPersist is fire-and-forget in the controller, so the test keeps the
    // in-flight futures and awaits them before asserting.
    final persisting = <Future<void>>[];
    void wire(ConsentController controller) {
      controller.onPersist = (grants) => persisting.add(persistConsents(
            auth: auth,
            consent: controller,
            store: store,
            grants: grants,
          ));
    }

    Future<void> settle() => Future.wait(persisting);

    // Session 1 — signed in and online: the account grants storage.
    var consent = ConsentController(store);
    wire(consent);
    await consent.load();
    await consent.setStoreAllowed(true);
    await consent.setRecordingsAllowed(true);
    await settle();
    expect(server.consents['consent_store'], isTrue); // granted online

    // The network drops. The user withdraws — the push fails.
    server.online = false;
    await consent.setStoreAllowed(false);
    await consent.setRecordingsAllowed(false);
    await settle();
    expect(server.consents['consent_store'], isTrue,
        reason: 'the withdrawal could not reach the server');
    expect((await consent.pendingFor('ada'))['consent_store'], isFalse,
        reason: 'the withdrawal is queued for the next sync');

    // Restart while still offline: a fresh controller over the same store.
    consent = ConsentController(store);
    wire(consent);
    await consent.load();
    expect(consent.storeAllowed, isFalse, reason: 'still withdrawn locally');

    // Reconnect: the server still says granted. The sync must send the
    // queued withdrawal BEFORE reading the account, and the older server
    // value must not re-enable the withdrawn consent.
    server.online = true;
    final outcome = await syncConsents(auth: auth, consent: consent);
    expect(outcome, ConsentSyncOutcome.applied);
    expect(consent.storeAllowed, isFalse,
        reason: 'an older server value must not re-enable the withdrawal');
    expect(server.consents['consent_store'], isFalse,
        reason: 'the queued withdrawal reached the account');

    // And no new samples are saved.
    final capture = SampleCaptureService(
      profileStore: training,
      consents: consent,
      pseudonym: 'a1b2c3d4e5f60718',
    );
    final saved = await capture.onConfirmed('raw', 'fixed',
        turnId: 1, utterancePcm: Uint8List.fromList(List.filled(3200, 7)));
    expect(saved, isFalse);
    expect(await training.sampleCount(), 0);
  });
}
