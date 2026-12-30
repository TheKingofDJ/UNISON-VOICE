/// Local encrypted persistence for glossary, correction pairs, phrases and
/// settings. Mobile uses SQLCipher (key in the secure storage); web uses an
/// origin-scoped in-memory store (documented gap: no cross-device sync, no
/// hardware-backed keystore on the web platform).
library;

class GlossaryEntry {
  GlossaryEntry({required this.id, required this.term, this.note});
  final int id;
  final String term;
  final String? note;
}

class CorrectionPair {
  CorrectionPair({required this.id, required this.raw, required this.intended, required this.released});
  final int id;
  final String raw;
  final String intended;
  final bool released;
}

class Phrase {
  Phrase({required this.id, required this.text, required this.favourite});
  final int id;
  final String text;
  final bool favourite;
}

/// The last signed-in account: a consent change made while offline is
/// queued under it (see ConsentController.pendingFor).
const lastAccountSettingKey = 'last_account';

/// Prefix of the per-account unsent-consent queues.
const consentQueueSettingPrefix = 'consent_pending:';

/// Settings that survive [LocalStore.deleteAllData]: a withdrawal made
/// offline must still reach the server after a local wipe (Art. 7(3)).
bool survivesDeleteAll(String key) =>
    key == lastAccountSettingKey || key.startsWith(consentQueueSettingPrefix);

abstract interface class LocalStore {
  Future<void> open();

  Future<int> addGlossary(String term, String? note);
  Future<List<GlossaryEntry>> glossary();
  Future<void> updateGlossary(int id, String term, String? note);
  Future<void> deleteGlossary(int id);

  Future<int> addCorrectionPair(String raw, String intended);
  Future<List<CorrectionPair>> correctionPairs();
  Future<void> setCorrectionPairReleased(int id, bool released);
  Future<void> deleteCorrectionPair(int id);

  Future<int> addPhrase(String text, {bool favourite = false});
  Future<List<Phrase>> phrases();
  Future<void> deletePhrase(int id);

  Future<String?> setting(String key);
  Future<void> setSetting(String key, String value);
  Future<void> deleteSetting(String key);

  /// GDPR Art. 17: wipe everything with one command.
  Future<void> deleteAllData();

  Future<void> close();
}

/// In-memory implementation used by tests and the web target.
class InMemoryLocalStore implements LocalStore {
  final List<GlossaryEntry> _glossary = [];
  final List<CorrectionPair> _pairs = [];
  final List<Phrase> _phrases = [];
  final Map<String, String> _settings = {};
  int _nextId = 1;

  int get _id => _nextId++;

  @override
  Future<void> open() async {}

  @override
  Future<int> addGlossary(String term, String? note) async {
    final entry = GlossaryEntry(id: _id, term: term, note: note);
    _glossary.add(entry);
    return entry.id;
  }

  @override
  Future<List<GlossaryEntry>> glossary() async => List.unmodifiable(_glossary);

  @override
  Future<void> updateGlossary(int id, String term, String? note) async {
    final index = _glossary.indexWhere((e) => e.id == id);
    if (index >= 0) _glossary[index] = GlossaryEntry(id: id, term: term, note: note);
  }

  @override
  Future<void> deleteGlossary(int id) async => _glossary.removeWhere((e) => e.id == id);

  @override
  Future<int> addCorrectionPair(String raw, String intended) async {
    final pair = CorrectionPair(id: _id, raw: raw, intended: intended, released: false);
    _pairs.add(pair);
    return pair.id;
  }

  @override
  Future<List<CorrectionPair>> correctionPairs() async => List.unmodifiable(_pairs);

  @override
  Future<void> setCorrectionPairReleased(int id, bool released) async {
    final index = _pairs.indexWhere((p) => p.id == id);
    if (index >= 0) {
      final p = _pairs[index];
      _pairs[index] = CorrectionPair(id: p.id, raw: p.raw, intended: p.intended, released: released);
    }
  }

  @override
  Future<void> deleteCorrectionPair(int id) async => _pairs.removeWhere((p) => p.id == id);

  @override
  Future<int> addPhrase(String text, {bool favourite = false}) async {
    final phrase = Phrase(id: _id, text: text, favourite: favourite);
    _phrases.add(phrase);
    return phrase.id;
  }

  @override
  Future<List<Phrase>> phrases() async => List.unmodifiable(_phrases);

  @override
  Future<void> deletePhrase(int id) async => _phrases.removeWhere((p) => p.id == id);

  @override
  Future<String?> setting(String key) async => _settings[key];

  @override
  Future<void> setSetting(String key, String value) async => _settings[key] = value;

  @override
  Future<void> deleteSetting(String key) async => _settings.remove(key);

  @override
  Future<void> deleteAllData() async {
    _glossary.clear();
    _pairs.clear();
    _phrases.clear();
    final keep = {
      for (final entry in _settings.entries)
        if (survivesDeleteAll(entry.key)) entry.key: entry.value,
    };
    _settings.clear();
    _settings.addAll(keep);
  }

  @override
  Future<void> close() async {}
}
