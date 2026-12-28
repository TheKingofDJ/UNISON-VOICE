/// Offline normalizer: matches a transcript against the personal phrasebook
/// and vocabulary and returns the top three candidates (Architecture v2.1 §3,
/// offline path). Pure Dart, no language model on the device in the MVP.
library;

class PhraseMatcher {
  PhraseMatcher({required List<String> phrases, required List<String> vocabulary})
      : _phrases = List.of(phrases),
        _vocabulary = List.of(vocabulary);

  final List<String> _phrases;
  final List<String> _vocabulary;

  Future<List<String>> match(String transcript) async {
    final query = _normalize(transcript);
    if (query.isEmpty) return const [];

    final scored = <_Candidate>[];
    for (final phrase in _phrases) {
      final target = _normalize(phrase);
      final score = _similarity(query, target);
      if (score > 0) scored.add(_Candidate(phrase, score));
    }
    // Vocabulary hits can rescue single words that match no full phrase.
    final words = query.split(' ');
    final vocabHit = words.any((w) => _vocabulary.any((v) => _normalize(v) == w || _normalize(v).startsWith(w)));
    for (final phrase in _phrases) {
      if (vocabHit && _normalize(phrase).split(' ').any((w) => words.contains(w))) {
        if (!scored.any((c) => c.text == phrase)) {
          scored.add(_Candidate(phrase, 0.1));
        }
      }
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(3).map((c) => c.text).toList();
  }

  String _normalize(String s) => s.toLowerCase().replaceAll(RegExp(r'[.,!?;:]+'), '').trim();

  /// 1 - normalized Levenshtein distance, computed on word level for speed.
  double _similarity(String a, String b) {
    if (a == b) return 1.0;
    final wa = a.split(' ');
    final wb = b.split(' ');
    final distance = _levenshtein(wa, wb);
    final longest = wa.length > wb.length ? wa.length : wb.length;
    final score = 1.0 - distance / longest;
    return score > 0.3 ? score : 0.0;
  }

  int _levenshtein(List<String> a, List<String> b) {
    final prev = List<int>.generate(b.length + 1, (i) => i);
    final curr = List<int>.filled(b.length + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      curr[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        curr[j] = [curr[j - 1] + 1, prev[j] + 1, prev[j - 1] + cost]
            .reduce((x, y) => x < y ? x : y);
      }
      for (var j = 0; j <= b.length; j++) {
        prev[j] = curr[j];
      }
    }
    return prev[b.length];
  }
}

class _Candidate {
  const _Candidate(this.text, this.score);
  final String text;
  final double score;
}
