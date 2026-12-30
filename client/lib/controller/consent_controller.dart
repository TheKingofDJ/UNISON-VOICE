import 'dart:convert';

import '../services/local_store.dart';

/// Consent state for the two separate, unbundled opt-ins (Z-09, GDPR
/// Art. 9(2)(a)): (1) cloud processing, (2) storing recordings/corrections.
/// Revocation is as easy as granting (Art. 7(3)).
class ConsentController {
  ConsentController(this._store);

  final LocalStore _store;
  bool? _cloud;
  bool? _storeAllowed;
  bool? _recordings;
  bool? _shared;
  final List<void Function()> _listeners = [];

  /// Set by the app shell when a signed-in user changes a switch: pushes the
  /// change to the account (server-side consent persistence). The map holds
  /// ONLY the switches the user changed — except for [forcePersist], which
  /// reports the full initial decision.
  void Function(Map<String, bool> changes)? onPersist;

  bool get cloudAllowed => _cloud ?? false;
  bool get storeAllowed => _storeAllowed ?? false;
  bool get recordingsAllowed => _recordings ?? false;

  /// Shared-model improvement: the switch stays disabled until the team
  /// separately approves it (Phase 4 design §2) — always false for now.
  bool get sharedAllowed => _shared ?? false;

  /// False until the user actively decided both base boxes.
  bool get decided => _cloud != null && _storeAllowed != null;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  Future<void> load() async {
    final cloud = await _store.setting('consent_cloud');
    final store = await _store.setting('consent_store');
    final recordings = await _store.setting('consent_recordings');
    final shared = await _store.setting('consent_shared_model');
    _cloud = cloud == null ? null : cloud == 'true';
    _storeAllowed = store == null ? null : store == 'true';
    _recordings = recordings == null ? null : recordings == 'true';
    _shared = shared == null ? null : shared == 'true';
    _notify();
  }

  /// Restores the grants loaded from the account (no local writes — the
  /// server is the source of truth for signed-in users).
  void applyServerState(Map<String, bool> grants) {
    _cloud = grants['consent_cloud'];
    _storeAllowed = grants['consent_store'];
    _recordings = grants['consent_recordings'];
    _shared = grants['consent_shared_model'];
    _notify();
  }

  /// Current grants (public for the flow-completion server push — an
  /// all-off decision must persist too, or every refresh re-gates).
  Map<String, bool> get grants => _grants();

  /// Pushes the current grants even without a toggle change (gate
  /// completion) — an all-off decision must persist too.
  void forcePersist() => onPersist?.call(_grants());

  Map<String, bool> _grants() => {
        'consent_cloud': cloudAllowed,
        'consent_store': storeAllowed,
        'consent_recordings': recordingsAllowed,
        'consent_shared_model': sharedAllowed,
      };

  Future<void> setCloudAllowed(bool allowed) async {
    _cloud = allowed;
    await _store.setSetting('consent_cloud', allowed ? 'true' : 'false');
    _notify();
    onPersist?.call({'consent_cloud': allowed});
  }

  Future<void> setStoreAllowed(bool allowed) async {
    _storeAllowed = allowed;
    await _store.setSetting('consent_store', allowed ? 'true' : 'false');
    _notify();
    onPersist?.call({'consent_store': allowed});
  }

  Future<void> setRecordingsAllowed(bool allowed) async {
    _recordings = allowed;
    await _store.setSetting('consent_recordings', allowed ? 'true' : 'false');
    _notify();
    onPersist?.call({'consent_recordings': allowed});
  }

  Future<void> setSharedAllowed(bool allowed) async {
    _shared = allowed;
    await _store.setSetting('consent_shared_model', allowed ? 'true' : 'false');
    _notify();
    onPersist?.call({'consent_shared_model': allowed});
  }

  /// Withdraw all opt-ins (settings screen). Stays a decided state.
  Future<void> withdrawAll() async {
    await setCloudAllowed(false);
    await setStoreAllowed(false);
    await setRecordingsAllowed(false);
    await setSharedAllowed(false);
  }

  /// Unsent WITHDRAWALS per account (JSON in the profile store): a consent
  /// the user withdrew while offline is queued and sent before any server
  /// state is applied — never lost, never undone by an older server value.
  /// A grant is never queued: the server staying off is the safe direction;
  /// a re-grant removes the queued withdrawal instead.
  static const _pendingPrefix = consentQueueSettingPrefix;

  /// Queue reads and writes are atomic: concurrent saves (e.g. "withdraw
  /// all" while me() is slow) must not lose an update between read and write.
  Future<void> _queueLock = Future.value();

  Future<T> _locked<T>(Future<T> Function() action) {
    final run = _queueLock.then((_) => action());
    _queueLock = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  Future<Map<String, bool>> _readPending(String account) async {
    final raw = await _store.setting('$_pendingPrefix$account');
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((key, value) => MapEntry(key, value == true));
    } on FormatException {
      return {}; // unreadable queue: local settings still hold the state
    }
  }

  Future<Map<String, bool>> pendingFor(String account) =>
      _locked(() => _readPending(account));

  Future<void> recordPending(String account, Map<String, bool> changes) =>
      _locked(() async {
        final pending = await _readPending(account);
        for (final entry in changes.entries) {
          if (entry.value) {
            pending.remove(entry.key); // a re-grant cancels the withdrawal
          } else {
            pending[entry.key] = false; // only withdrawals are queued
          }
        }
        await _store.setSetting('$_pendingPrefix$account', jsonEncode(pending));
      });

  /// Clears the queue — [keys] limits it to the entries the server
  /// confirmed; a newer local change for the same switch stays queued.
  Future<void> clearPending(String account, {Set<String>? keys}) =>
      _locked(() async {
        if (keys == null) {
          await _store.setSetting('$_pendingPrefix$account', '{}');
          return;
        }
        final pending = await _readPending(account);
        for (final key in keys) {
          pending.remove(key);
        }
        await _store.setSetting('$_pendingPrefix$account', jsonEncode(pending));
      });

  /// Account deletion: the account is gone server-side — its queue goes too.
  Future<void> forgetAccount(String account) => _locked(() =>
      _store.deleteSetting('$_pendingPrefix$account'));

  void _notify() {
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }
}
