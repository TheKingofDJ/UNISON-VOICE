import '../app_settings.dart' show consentVersion;
import '../controller/consent_controller.dart';
import 'auth_service.dart';
import 'local_store.dart';

/// What a consent sync learned from the account.
enum ConsentSyncOutcome {
  /// No session (signed out, or offline with no usable session).
  signedOut,

  /// The account's choices were applied.
  applied,

  /// Signed in, but nothing loadable (offline, empty, error) — cloud
  /// processing stays OFF and the caller shows the review banner; consent
  /// is never assumed.
  unavailable,
}

/// Restores the account's consent choices after login/refresh.
///
/// Unsent local changes are sent BEFORE the account is read, and still-
/// unsent values override the server's answer: an older server value must
/// never re-enable a consent the user withdrew while offline (Art. 7(3)).
Future<ConsentSyncOutcome> syncConsents({
  required AuthService auth,
  required ConsentController consent,
  required LocalStore store,
}) async {
  final username = await auth.me();
  if (username == null) return ConsentSyncOutcome.signedOut;
  // Remember the account on EVERY successful sync (login, refresh): a
  // withdrawal made later while offline must know where it belongs.
  await store.setSetting(lastAccountSettingKey, username);
  final pending = await consent.pendingFor(username);
  if (pending.isNotEmpty) {
    await _pushPending(auth, consent, username, pending);
  }
  final consents = await auth.fetchConsents();
  if (consents != null && consents.isNotEmpty) {
    final grants = {
      for (final c in consents)
        if (c['key'] is String) c['key'] as String: c['granted'] == true,
    };
    // Still-unsent local changes win over the server's answer.
    consent.applyServerState({...grants, ...pending});
    return ConsentSyncOutcome.applied;
  }
  return ConsentSyncOutcome.unavailable;
}

/// Pushes a consent change to the account. The change is queued first, so a
/// failed push (offline) keeps it for the next sync instead of dropping it.
/// Offline, the queue key is the last signed-in account.
Future<void> persistConsents({
  required AuthService auth,
  required ConsentController consent,
  required LocalStore store,
  required Map<String, bool> changes,
}) async {
  final signedIn = await auth.me();
  final account = signedIn ?? await store.setting(lastAccountSettingKey);
  if (account == null) return; // guest: the local settings are the record
  if (signedIn != null) {
    await store.setSetting(lastAccountSettingKey, signedIn);
  }
  await consent.recordPending(account, changes);
  await _pushPending(auth, consent, account, changes);
}

/// One consent save at a time: a slow first save must not race a newer one —
/// the newer queue entry wins, and only the values the server confirmed are
/// cleared.
Future<void> _saveChain = Future.value();
Future<bool> _serializedSave(
    AuthService auth, List<Map<String, dynamic>> consents) {
  final run = _saveChain.then((_) => auth.saveConsents(consents));
  _saveChain = run.then<void>((_) {}, onError: (_) {});
  return run;
}

/// Sends [pending] and, on success, clears exactly the queue entries the
/// server confirmed — a newer local change for the same switch stays queued.
Future<bool> _pushPending(AuthService auth, ConsentController consent,
    String account, Map<String, bool> pending) async {
  final ok = await _serializedSave(auth, [
    for (final entry in pending.entries)
      {'key': entry.key, 'granted': entry.value, 'version': consentVersion},
  ]);
  if (!ok) return false;
  final current = await consent.pendingFor(account);
  final confirmed = {
    for (final entry in pending.entries)
      if (current[entry.key] == entry.value) entry.key,
  };
  if (confirmed.isNotEmpty) {
    await consent.clearPending(account, keys: confirmed);
  }
  return true;
}

/// Logout: guest choices must never be queued for the previous account —
/// the last-account memory goes. Unsent withdrawals for that account stay.
Future<void> onLogout(LocalStore store) =>
    store.deleteSetting(lastAccountSettingKey);

/// Account deletion: the account is gone server-side — its queue and the
/// last-account memory go too.
Future<void> onAccountDeleted(
    LocalStore store, ConsentController consent, String account) async {
  await consent.forgetAccount(account);
  await store.deleteSetting(lastAccountSettingKey);
}
