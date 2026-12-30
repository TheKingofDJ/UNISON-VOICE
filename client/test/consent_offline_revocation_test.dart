/// An offline consent withdrawal must survive a restart and a reconnect:
/// the queued change is sent before the account is read, an older server
/// value never re-enables it, and no new samples are saved (GDPR Art. 7(3),
/// Art. 9: revocation as easy as granting, enforced end to end).
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:unison_voice/controller/consent_controller.dart';
import 'package:unison_voice/services/auth_service.dart';
import 'package:unison_voice/services/consent_sync.dart';
import 'package:unison_voice/services/device_identity.dart';
import 'package:unison_voice/services/local_store.dart'
    show InMemoryLocalStore, lastAccountSettingKey;
import 'package:unison_voice/services/sample_capture.dart';
import 'package:unison_voice/services/training_store.dart';

const _keys = [
  'consent_cloud',
  'consent_store',
  'consent_recordings',
  'consent_shared_model',
];

/// A fake Unison backend: answers /auth/me and /auth/consents, and can go
/// offline (every request throws — like saveConsents returning false).
class _FakeServer {
  bool online = true;
  final Map<String, bool> consents = {};
  int putsStarted = 0;
  Completer<void>? _hold;
  Completer<void>? _meHold;

  /// Holds the next /auth/me in flight until the returned callback runs —
  /// a slow identity check while the queue work piles up behind it.
  void Function() holdNextMe() {
    final hold = Completer<void>();
    _meHold = hold;
    return hold.complete;
  }

  /// Holds the next PUT in flight until the returned callback runs —
  /// a save that "succeeds late".
  void Function() holdNextPut() {
    final hold = Completer<void>();
    _hold = hold;
    return hold.complete;
  }

  http.Client client() => MockClient((request) async {
        if (request.url.path == '/auth/me') {
          final hold = _meHold;
          _meHold = null;
          if (hold != null) await hold.future;
        }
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
              putsStarted++;
              final hold = _hold;
              _hold = null;
              if (hold != null) await hold.future;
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

class _Harness {
  final store = InMemoryLocalStore(); // the device database
  final training = MemoryTrainingStore();
  final server = _FakeServer();
  final persisting = <Future<void>>[];

  late final AuthService auth = AuthService(
    baseUrl: 'http://localhost:8000',
    storage: InMemoryKeyValueStore()..data['account_session_token'] = 't',
    httpClient: server.client(),
  );

  /// The app's wiring: every consent change goes through persistConsents.
  /// onPersist is fire-and-forget in the controller, so the harness keeps
  /// the in-flight futures and awaits them before asserting.
  ConsentController newController() {
    final controller = ConsentController(store);
    controller.onPersist = (changes) => persisting.add(persistConsents(
          auth: auth,
          consent: controller,
          store: store,
          changes: changes,
        ));
    return controller;
  }

  Future<void> settle() => Future.wait(List.of(persisting));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an offline withdrawal survives restart and reconnect', () async {
    final h = _Harness();
    var consent = h.newController();
    await consent.load();
    await consent.setStoreAllowed(true);
    await consent.setRecordingsAllowed(true);
    await h.settle();
    expect(h.server.consents['consent_store'], isTrue); // granted online

    // The network drops. The user withdraws — the push fails.
    h.server.online = false;
    await consent.setStoreAllowed(false);
    await consent.setRecordingsAllowed(false);
    await h.settle();
    expect(h.server.consents['consent_store'], isTrue,
        reason: 'the withdrawal could not reach the server');
    expect((await consent.pendingFor('ada'))['consent_store'], isFalse,
        reason: 'the withdrawal is queued for the next sync');

    // Restart while still offline: a fresh controller over the same store.
    consent = h.newController();
    await consent.load();
    expect(consent.storeAllowed, isFalse, reason: 'still withdrawn locally');

    // Reconnect: the server still says granted. The sync must send the
    // queued withdrawal BEFORE reading the account, and the older server
    // value must not re-enable the withdrawn consent.
    h.server.online = true;
    final outcome = await syncConsents(
        auth: h.auth, consent: consent, store: h.store);
    expect(outcome, ConsentSyncOutcome.applied);
    expect(consent.storeAllowed, isFalse,
        reason: 'an older server value must not re-enable the withdrawal');
    expect(h.server.consents['consent_store'], isFalse,
        reason: 'the queued withdrawal reached the account');

    // And no new samples are saved.
    final capture = SampleCaptureService(
      profileStore: h.training,
      consents: consent,
      pseudonym: 'a1b2c3d4e5f60718',
    );
    final saved = await capture.onConfirmed('raw', 'fixed',
        turnId: 1, utterancePcm: Uint8List.fromList(List.filled(3200, 7)));
    expect(saved, isFalse);
    expect(await h.training.sampleCount(), 0);
  });

  test('the account is remembered at sync, so an offline withdrawal queues',
      () async {
    final h = _Harness();
    var consent = h.newController();
    await consent.load();
    // The account grants everything; a sync restores it. No toggle happens.
    for (final key in _keys) {
      h.server.consents[key] = true;
    }
    final outcome = await syncConsents(
        auth: h.auth, consent: consent, store: h.store);
    expect(outcome, ConsentSyncOutcome.applied);
    expect(consent.storeAllowed, isTrue);

    // Offline withdrawal — this session never saved a consent.
    h.server.online = false;
    await consent.setStoreAllowed(false);
    await h.settle();
    expect((await consent.pendingFor('ada'))['consent_store'], isFalse,
        reason: 'the withdrawal queues under the account the sync remembered');

    // Restart offline, then reconnect.
    consent = h.newController();
    await consent.load();
    h.server.online = true;
    await syncConsents(auth: h.auth, consent: consent, store: h.store);
    expect(consent.storeAllowed, isFalse);
    expect(h.server.consents['consent_store'], isFalse);
  });

  test('Delete all while offline queues the withdrawals', () async {
    final h = _Harness();
    final consent = h.newController();
    await consent.load();
    for (final key in _keys) {
      h.server.consents[key] = true;
    }
    await syncConsents(auth: h.auth, consent: consent, store: h.store);
    expect(consent.storeAllowed, isTrue);

    // The Delete-all card: local wipe first, then the withdrawals — offline.
    h.server.online = false;
    await h.training.deleteAll();
    await h.store.deleteAllData();
    await consent.withdrawAll();
    await h.settle();
    var pending = await consent.pendingFor('ada');
    expect(pending['consent_store'], isFalse,
        reason: 'the queue survives the local wipe');
    expect(pending['consent_recordings'], isFalse);

    h.server.online = true;
    await syncConsents(auth: h.auth, consent: consent, store: h.store);
    expect(h.server.consents['consent_store'], isFalse);
    expect(h.server.consents['consent_recordings'], isFalse);
    expect(consent.storeAllowed, isFalse);
    pending = await consent.pendingFor('ada');
    expect(pending, isEmpty, reason: 'everything confirmed was cleared');
  });

  test('a late first save does not drop a newer failed one', () async {
    final h = _Harness();
    final consent = h.newController();
    await consent.load();
    // The first save (store on) is held in flight by the server.
    final release = h.server.holdNextPut();
    await consent.setStoreAllowed(true);
    while (h.server.putsStarted < 1) {
      await Future<void>.delayed(Duration.zero); // the PUT is now in flight
    }
    // While it is in flight, the network drops and the user withdraws.
    h.server.online = false;
    await consent.setRecordingsAllowed(false);
    await consent.setStoreAllowed(false);
    release(); // the first save now succeeds
    await h.settle();

    expect(h.server.consents['consent_store'], isTrue,
        reason: 'the first save did land');
    expect((await consent.pendingFor('ada'))['consent_store'], isFalse,
        reason: 'the confirmed grant must not clear the newer withdrawal');

    // Reconnect: the withdrawal is sent and stays off.
    h.server.online = true;
    await syncConsents(auth: h.auth, consent: consent, store: h.store);
    expect(consent.storeAllowed, isFalse);
    expect(h.server.consents['consent_store'], isFalse);
  });

  test('only the changed switch is queued', () async {
    final h = _Harness();
    final consent = h.newController();
    await consent.load();
    for (final key in _keys) {
      h.server.consents[key] = true;
    }
    await syncConsents(auth: h.auth, consent: consent, store: h.store);

    h.server.online = false;
    await consent.setRecordingsAllowed(false);
    await h.settle();
    final pending = await consent.pendingFor('ada');
    expect(pending.keys, unorderedEquals(['consent_recordings']),
        reason: 'unchanged switches are not queued');
  });

  test('account deletion removes last_account and that account\'s queue',
      () async {
    final h = _Harness();
    final consent = h.newController();
    await consent.load();
    for (final key in _keys) {
      h.server.consents[key] = true;
    }
    await syncConsents(auth: h.auth, consent: consent, store: h.store);
    h.server.online = false;
    await consent.setStoreAllowed(false);
    await h.settle();
    expect((await consent.pendingFor('ada'))['consent_store'], isFalse);

    // What the shell runs after the server confirmed the deletion.
    await onAccountDeleted(h.store, consent, 'ada');
    expect(await consent.pendingFor('ada'), isEmpty,
        reason: 'the deleted account\'s queue is gone');
    expect(await h.store.setting(lastAccountSettingKey), isNull);

    // Choices made afterwards are never queued for the deleted account.
    await consent.setRecordingsAllowed(false);
    await h.settle();
    expect(await consent.pendingFor('ada'), isEmpty);
  });

  test('logout clears last_account; that account\'s withdrawals stay',
      () async {
    final h = _Harness();
    final consent = h.newController();
    await consent.load();
    for (final key in _keys) {
      h.server.consents[key] = true;
    }
    await syncConsents(auth: h.auth, consent: consent, store: h.store);
    h.server.online = false;
    await consent.setStoreAllowed(false);
    await h.settle();
    expect((await consent.pendingFor('ada'))['consent_store'], isFalse);

    // What the shell runs when the user logs out.
    await h.auth.logout();
    await onLogout(h.store);

    // A guest choice afterwards is never queued for the previous account.
    await consent.setCloudAllowed(true);
    await h.settle();
    final pending = await consent.pendingFor('ada');
    expect(pending['consent_store'], isFalse,
        reason: 'the unsent withdrawal for that account stays');
    expect(pending['consent_cloud'], isNull,
        reason: 'guest choices are not queued for the previous account');
  });

  test('withdraw all offline with a slow me() queues every withdrawal',
      () async {
    final h = _Harness();
    final consent = h.newController();
    await consent.load();
    for (final key in _keys) {
      h.server.consents[key] = true;
    }
    await syncConsents(auth: h.auth, consent: consent, store: h.store);

    h.server.online = false;
    final releaseMe = h.server.holdNextMe(); // me() hangs, like a timeout
    final withdrawals = consent.withdrawAll();
    await Future<void>.delayed(Duration.zero); // all four persists park in me()
    releaseMe();
    await withdrawals;
    await h.settle();
    expect(await consent.pendingFor('ada'),
        equals({for (final key in _keys) key: false}),
        reason: 'every withdrawal survives the concurrent saves');
  });

  test('only withdrawals are queued; a re-grant removes the queued withdrawal',
      () async {
    final h = _Harness();
    final consent = h.newController();
    await consent.load();
    for (final key in _keys) {
      h.server.consents[key] = true;
    }
    await syncConsents(auth: h.auth, consent: consent, store: h.store);

    h.server.online = false;
    await consent.setStoreAllowed(false);
    await h.settle();
    expect((await consent.pendingFor('ada'))['consent_store'], isFalse);

    // Re-grant while still offline: the queued withdrawal goes, the grant
    // itself is never queued.
    await consent.setStoreAllowed(true);
    await h.settle();
    expect(await consent.pendingFor('ada'), isEmpty,
        reason: 'a re-grant cancels the withdrawal and is not queued');

    // Reconnect: the server value stands, the consent stays on.
    h.server.online = true;
    await syncConsents(auth: h.auth, consent: consent, store: h.store);
    expect(consent.storeAllowed, isTrue);
    expect(h.server.consents['consent_store'], isTrue);
  });
}
