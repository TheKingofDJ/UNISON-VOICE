import '../services/local_store.dart';

/// Consent state for the two separate, unbundled opt-ins (Z-09, GDPR
/// Art. 9(2)(a)): (1) cloud processing, (2) storing recordings/corrections.
/// Revocation is as easy as granting (Art. 7(3)).
class ConsentController {
  ConsentController(this._store);

  final LocalStore _store;
  bool? _cloud;
  bool? _storeAllowed;
  final List<void Function()> _listeners = [];

  bool get cloudAllowed => _cloud ?? false;
  bool get storeAllowed => _storeAllowed ?? false;

  /// False until the user actively decided both boxes.
  bool get decided => _cloud != null && _storeAllowed != null;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  Future<void> load() async {
    final cloud = await _store.setting('consent_cloud');
    final store = await _store.setting('consent_store');
    _cloud = cloud == null ? null : cloud == 'true';
    _storeAllowed = store == null ? null : store == 'true';
    _notify();
  }

  Future<void> setCloudAllowed(bool allowed) async {
    _cloud = allowed;
    await _store.setSetting('consent_cloud', allowed ? 'true' : 'false');
    _notify();
  }

  Future<void> setStoreAllowed(bool allowed) async {
    _storeAllowed = allowed;
    await _store.setSetting('consent_store', allowed ? 'true' : 'false');
    _notify();
  }

  /// Withdraw both opt-ins (settings screen). Stays a decided state.
  Future<void> withdrawAll() async {
    await setCloudAllowed(false);
    await setStoreAllowed(false);
  }

  void _notify() {
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }
}
