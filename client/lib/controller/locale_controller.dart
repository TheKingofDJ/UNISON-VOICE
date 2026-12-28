import '../services/local_store.dart';

/// UI language: 'de', 'en' or 'system'. Default is German regardless of the
/// browser/device locale (German is the app's primary language; the
/// Zweckbestimmung targets German users). Recognition and speech output
/// remain German-only (Zweckbestimmung v1.0.1).
class LocaleController {
  LocaleController(this._store);

  final LocalStore _store;
  String _language = 'de';
  final List<void Function()> _listeners = [];

  String get language => _language;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  Future<void> load() async {
    final stored = await _store.setting('ui_language');
    if (stored == 'de' || stored == 'en' || stored == 'system') {
      _language = stored!;
    }
    _notify();
  }

  Future<void> setLanguage(String language) async {
    assert(['system', 'de', 'en'].contains(language));
    _language = language;
    await _store.setSetting('ui_language', language);
    _notify();
  }

  void _notify() {
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }
}
