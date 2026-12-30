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

/// The setting that remembers the last signed-in account, so a consent
/// change made while offline is still queued for that account.
const lastAccountSettingKey = 'last_account';

/// Restores the account's consent choices after login/refresh.
///
/// Unsent local changes are sent BEFORE the account is read, and still-
/// unsent values override the server's answer: an older server value must
/// never re-enable a consent the user withdrew while offline (Art. 7(3)).
Future<ConsentSyncOutcome> syncConsents({
  required AuthService auth,
  required ConsentController consent,
}) async {
  final username = await auth.me();
  if (username == null) return ConsentSyncOutcome.signedOut;
  final pending = await consent.pendingFor(username);
  if (pending.isNotEmpty) {
    final ok = await auth.saveConsents([
      for (final entry in pending.entries)
        {'key': entry.key, 'granted': entry.value, 'version': consentVersion},
    ]);
    if (ok) await consent.clearPending(username);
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
  required Map<String, bool> grants,
}) async {
  final signedIn = await auth.me();
  final account = signedIn ?? await store.setting(lastAccountSettingKey);
  if (account == null) return; // guest: the local settings are the record
  if (signedIn != null) {
    await store.setSetting(lastAccountSettingKey, signedIn);
  }
  await consent.recordPending(account, grants);
  final ok = await auth.saveConsents([
    for (final entry in grants.entries)
      {'key': entry.key, 'granted': entry.value, 'version': consentVersion},
  ]);
  if (ok) await consent.clearPending(account); // the server knows the state
}
