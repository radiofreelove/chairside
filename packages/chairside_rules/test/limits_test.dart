import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

String _words(int count) => List.filled(count, 'word').join(' ');

String _sentences(int count) =>
    List.generate(count, (i) => 'Sentence number ${i + 1} is here.').join(' ');

List<RuleId> _rules(List<Finding> findings) => [
  for (final f in findings) f.rule,
];

void main() {
  group('word limits', () {
    const limits = {
      DraftField.badge: 12,
      DraftField.headline: 24,
      DraftField.whyItMatters: 100,
      DraftField.layerTwoBody: 160,
      DraftField.studyContext: 140,
      DraftField.correctionNote: 80,
    };
    for (final MapEntry(key: field, value: max) in limits.entries) {
      test('${field.wire} allows $max words and not ${max + 1}', () {
        expect(field.maxWords, max);
        expect(checkFieldLimits(field, '${_words(max)}.'), isEmpty);
        final over = checkFieldLimits(field, '${_words(max + 1)}.');
        expect(_rules(over), [RuleId.wordLimit]);
        expect(over.single.field, field.wire);
      });
    }
  });

  group('sentence limits', () {
    const limits = {
      DraftField.headline: 1,
      DraftField.whyItMatters: 4,
      DraftField.layerTwoBody: 6,
      DraftField.studyContext: 5,
    };
    for (final MapEntry(key: field, value: max) in limits.entries) {
      test('${field.wire} allows $max sentences and not ${max + 1}', () {
        expect(field.maxSentences, max);
        expect(checkFieldLimits(field, _sentences(max)), isEmpty);
        expect(_rules(checkFieldLimits(field, _sentences(max + 1))), [
          RuleId.sentenceLimit,
        ]);
      });
    }

    test('the headline message says exactly one sentence', () {
      final finding = checkFieldLimits(DraftField.headline, _sentences(2));
      expect(finding.single.message, contains('exactly one sentence'));
    });

    test('badge and correction note have no sentence limit', () {
      expect(DraftField.badge.maxSentences, isNull);
      expect(
        checkFieldLimits(DraftField.correctionNote, _sentences(7)),
        isEmpty,
      );
    });
  });

  group('required fields', () {
    for (final field in DraftField.values) {
      test('${field.wire} may not be empty', () {
        expect(_rules(checkFieldLimits(field, ' ')), [RuleId.requiredField]);
        expect(checkFieldLimits(field, 'Text.'), isEmpty);
      });
    }
  });

  group('reader question', () {
    test('allows 280 characters', () {
      expect(checkReaderQuestion('a' * 280), isEmpty);
      expect(checkReaderQuestion(''), isEmpty);
    });

    test('rejects 281 characters', () {
      expect(_rules(checkReaderQuestion('a' * 281)), [RuleId.questionLength]);
    });

    test('counts an emoji as one character', () {
      expect(checkReaderQuestion('${'a' * 279}\u{1F600}'), isEmpty);
    });
  });
}
