import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

void main() {
  group('countWords', () {
    test('counts runs that hold a letter or digit', () {
      expect(countWords('An added medicine reduced nausea.'), 5);
      expect(countWords('5,100 people in the U.S. had non-small cell'), 8);
      expect(countWords('Breast & lung'), 2);
      expect(countWords('  '), 0);
      expect(countWords(''), 0);
    });
  });

  group('splitSentences', () {
    test('splits at end marks followed by a capital or digit', () {
      expect(splitSentences('One. Two? Three! 4 more.'), [
        'One.',
        'Two?',
        'Three!',
        '4 more.',
      ]);
    });

    test('keeps decimals, abbreviations and initials inside a sentence', () {
      expect(
        splitSentences(
          'Median PFS was 14.2 months vs. 9.8 months in the U.S. trial by '
          'J. Smith et al. in 2026.',
        ),
        hasLength(1),
      );
      expect(splitSentences('Drugs (e.g. Drug A) helped.'), hasLength(1));
    });

    test('does not split before a lowercase word', () {
      expect(splitSentences('It was approx. ten people. more text'), [
        'It was approx. ten people. more text',
      ]);
    });

    test('ends a sentence after a closing quote or bracket', () {
      expect(splitSentences('He said "stop." Then left.'), [
        'He said "stop."',
        'Then left.',
      ]);
      expect(splitSentences('(It helped.) Next.'), ['(It helped.)', 'Next.']);
    });

    test('counts text with no end mark as one sentence', () {
      expect(splitSentences('A headline without a full stop'), hasLength(1));
      expect(splitSentences('  '), isEmpty);
    });

    test('ends a sentence after U.S. only when an abbreviation does not', () {
      expect(
        splitSentences('It applies in the United States. The trial ran.'),
        hasLength(2),
      );
    });
  });

  test('countCharacters counts code points', () {
    expect(countCharacters('caf\u00E9'), 4);
    expect(countCharacters('a\u{1F600}'), 2);
  });

  test('blankOut keeps positions', () {
    expect(blankOut('abc def', RegExp('def')), 'abc    ');
  });
}
