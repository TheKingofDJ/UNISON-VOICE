import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/phrase_matcher.dart';

void main() {
  late PhraseMatcher matcher;

  setUp(() {
    matcher = PhraseMatcher(
      phrases: ['Ich brauche Hilfe', 'Zwei Brötchen bitte', 'Ich möchte einen Termin vereinbaren'],
      vocabulary: ['Brötchen', 'Termin', 'Hilfe', 'Arzt'],
    );
  });

  test('exact phrase ranks first with high score', () async {
    final result = await matcher.match('ich brauche hilfe');
    expect(result.first, 'Ich brauche Hilfe');
    expect(result.length, lessThanOrEqualTo(3));
  });

  test('noisy transcript still finds the closest phrase', () async {
    final result = await matcher.match('ich brauche hilfe bitte');
    expect(result.first, 'Ich brauche Hilfe');
  });

  test('returns up to three candidates', () async {
    final result = await matcher.match('termin vereinbaren');
    expect(result.length, lessThanOrEqualTo(3));
    expect(result, contains('Ich möchte einen Termin vereinbaren'));
  });

  test('vocabulary-only match works for single words', () async {
    final result = await matcher.match('brötchen');
    expect(result, contains('Zwei Brötchen bitte'));
  });

  test('empty input yields empty candidates', () async {
    expect(await matcher.match(''), isEmpty);
  });
}
