import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  group('countWords', () {
    test('counts tokens that hold a letter or a digit', () {
      expect(countWords(''), 0);
      expect(countWords('   '), 0);
      expect(countWords('Phase 3 trial · Nausea prevention'), 5);
      expect(countWords('high-nausea chemotherapy'), 2);
      expect(countWords("It's 74 percent, not 45."), 5);
      expect(countWords('a\nb\tc'), 3);
    });
  });

  group('splitSentences', () {
    void splits(String text, List<String> expected) =>
        expect(splitSentences(text), expected);

    test('splits at periods and question marks', () {
      splits('One idea. Another idea? A third.', [
        'One idea.',
        'Another idea?',
        'A third.',
      ]);
      splits('No final period', ['No final period']);
      splits('', []);
    });

    test('does not split inside numbers', () {
      splits('It lasted 12.4 months. Then it stopped.', [
        'It lasted 12.4 months.',
        'Then it stopped.',
      ]);
      splits('The value was .5 in all.', ['The value was .5 in all.']);
    });

    test('does not split after known abbreviations', () {
      splits('Drug A vs. drug B was tested by Dr. Lee et al. in 2020.', [
        'Drug A vs. drug B was tested by Dr. Lee et al. in 2020.',
      ]);
      splits('Some medicines, e.g. steroids, help.', [
        'Some medicines, e.g. steroids, help.',
      ]);
      splits('See Fig. 2 and No. 4 for details.', [
        'See Fig. 2 and No. 4 for details.',
      ]);
      splits('The U.S. Food and Drug Administration approved it. Good.', [
        'The U.S. Food and Drug Administration approved it.',
        'Good.',
      ]);
    });

    test('splits after an ordinary word that looks like an abbreviation', () {
      splits('The answer was no. More work is needed.', [
        'The answer was no.',
        'More work is needed.',
      ]);
    });

    test('keeps closing quotes and parentheses with their sentence', () {
      splits('She said "yes." He agreed. (It helped.) Done.', [
        'She said "yes."',
        'He agreed.',
        '(It helped.)',
        'Done.',
      ]);
    });
  });

  group('countSyllables', () {
    test('matches the usual count for everyday and clinical words', () {
      const expected = {
        'a': 1,
        'the': 1,
        'care': 1,
        'people': 2,
        'patients': 2,
        'percent': 2,
        'lived': 1,
        'longer': 2,
        'treatment': 2,
        'trial': 2,
        'cancer': 2,
        'nausea': 3,
        'radiation': 4,
        'chemotherapy': 5,
        'immunotherapy': 6,
        'compared': 2,
        'needed': 2,
        'wanted': 2,
        'stopped': 1,
        'causes': 2,
        'makes': 1,
        'little': 2,
        'able': 2,
        'doctor': 2,
        'side': 1,
        'effects': 2,
        'medicine': 3,
        'medicines': 3,
        'study': 2,
        'studied': 2,
        'being': 2,
        'science': 2,
        'diet': 2,
        'area': 3,
        'every': 2,
        'high-dose': 2,
        "didn't": 2,
        '74': 1,
        '12.4': 1,
      };
      expected.forEach((word, count) {
        expect(countSyllables(word), count, reason: word);
      });
    });
  });

  group('fleschKincaidGrade', () {
    test('follows the published formula', () {
      // 6 words, 1 sentence, 6 syllables: 0.39 * 6 + 11.8 * 1 - 15.59.
      expect(
        fleschKincaidGrade(['The cat sat on the mat.']),
        closeTo(-1.45, 0.001),
      );
    });

    test('rises with long sentences and long words', () {
      final plain = fleschKincaidGrade([
        'People slept better. They felt less pain.',
      ]);
      final dense = fleschKincaidGrade([
        'Participants demonstrated statistically significant improvements in '
            'patient-reported physiological outcomes following administration.',
      ]);
      expect(plain, lessThan(4));
      expect(dense, greaterThan(15));
    });

    test('leaves out exempt words entirely', () {
      final withDrug = fleschKincaidGrade([
        'The new drug was olanzapine.',
      ], isExempt: (word) => word == 'olanzapine');
      final withoutDrug = fleschKincaidGrade(['The new drug was.']);
      expect(withDrug, closeTo(withoutDrug, 0.001));
    });

    test('empty text has grade zero', () {
      expect(fleschKincaidGrade([]), 0);
      expect(fleschKincaidGrade(['']), 0);
    });
  });

  group('normalizeClinicalText', () {
    void becomes(String raw, String expected) =>
        expect(normalizeClinicalText(raw), expected, reason: raw);

    test('unifies decimal points, digit groups, and leading zeros', () {
      becomes('HR 0·49', 'HR 0.49');
      becomes('p=.03', 'p=0.03');
      becomes('1,234 adults', '1234 adults');
      becomes('12,345,678', '12345678');
      becomes('1\u2009234 adults', '1234 adults');
      becomes('Drug 1, 200 mg', 'Drug 1, 200 mg');
    });

    test('unifies spaces, dashes, quotes, and percent words', () {
      becomes('0.55\u20130.94', '0.55-0.94');
      becomes('\u22120.4', '-0.4');
      becomes('n\u2009=\u2009119', 'n = 119');
      becomes('74 percent', '74%');
      becomes('74 per cent', '74%');
      becomes('\u201cyes\u201d it\u2019s', '"yes" it\'s');
      becomes('a  b\n c', 'a b c');
    });
  });

  group('visibleText', () {
    test('strips zero-width marks and variation selectors', () {
      const hidden = '\u200b\u202e\ufe00\ufe0f\u{e0100}\u{e010e}';
      expect(
        visibleText('Quenlivatinib$hidden was taken.'),
        'Quenlivatinib was taken.',
      );
      expect(visibleText('a\nb\tc'), 'a\nb\tc');
      expect(visibleText('text${'\u{e0100}' * 15} end'), 'text end');
      expect(
        normalizeClinicalText('Quenlivatinib\u200b was\ufe0f taken.'),
        'Quenlivatinib was taken.',
      );
    });
  });

  group('invisibleFillerMarks', () {
    test('matches filler marks and supplementary variation selectors', () {
      expect(invisibleFillerMarks.isUnicode, isTrue);
      for (final mark in [
        '\u034f',
        '\u115f',
        '\u1160',
        '\u180b',
        '\u180e',
        '\u3164',
        '\ufe00',
        '\ufe0f',
        '\uffa0',
        '\u{e0100}',
        '\u{e01ef}',
      ]) {
        expect(invisibleFillerMarks.hasMatch(mark), isTrue);
      }
      expect(invisibleFillerMarks.hasMatch('plain text\n\t'), isFalse);
    });
  });
}
