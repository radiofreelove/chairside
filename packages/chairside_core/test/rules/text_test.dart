import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  group('anyCase', () {
    test('creates a case-insensitive regular expression', () {
      final pattern = anyCase(r'\bphase 3\b');
      expect(pattern.isCaseSensitive, isFalse);
      expect(pattern.hasMatch('A Phase 3 trial'), isTrue);
      expect(pattern.hasMatch('PHASE 3 results'), isTrue);
      expect(pattern.hasMatch('phase 2 trial'), isFalse);
    });
  });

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

    test('handles boundary cases around periods, initials, and whitespace', () {
      splits('See Fig. (2) and No. #4 in the report. Next.', [
        'See Fig. (2) and No. #4 in the report.',
        'Next.',
      ]);
      splits('See Fig. shows the curve. Next.', [
        'See Fig.',
        'shows the curve.',
        'Next.',
      ]);
      splits('The U.S. The study was large.', [
        'The U.S.',
        'The study was large.',
      ]);
      splits('Dr. J. Smith led the trial. I. The first arm grew.', [
        'Dr. J. Smith led the trial.',
        'I.',
        'The first arm grew.',
      ]);
      splits('Option a. Another option.', ['Option a.', 'Another option.']);
      splits('The dose was 42. Next came follow-up.', [
        'The dose was 42.',
        'Next came follow-up.',
      ]);
      splits('Visit Dr.   ', ['Visit Dr.']);
      splits('Wait... Next sentence.', ['Wait...', 'Next sentence.']);
      splits('. First sentence.', ['First sentence.']);
    });

    test('scales linearly on long single-line clinical text', () {
      const sentence =
          'In a phase 3 trial, Dr. Lee et al. compared 12.4 mg vs. placebo in '
          'the U.S. cohort (see Fig. 2 and No. 4).';
      final small = List.filled(50, sentence).join(' ');
      final large = List.filled(400, sentence).join(' ');

      // Warm up the JIT before timing.
      for (var i = 0; i < 3; i++) {
        expect(splitSentences(small), hasLength(50));
      }
      expect(splitSentences(large), hasLength(400));

      // Process the same total character count as 8 small inputs vs 1 large
      // input. Linear scaling keeps their ratio near 1x; quadratic slicing
      // makes the 8x-longer single line roughly 7x-8x slower.
      const rounds = 3;
      final smallBatchWatch = Stopwatch()..start();
      for (var r = 0; r < rounds; r++) {
        for (var i = 0; i < 8; i++) {
          splitSentences(small);
        }
      }
      smallBatchWatch.stop();

      final largeWatch = Stopwatch()..start();
      for (var r = 0; r < rounds; r++) {
        splitSentences(large);
      }
      largeWatch.stop();

      expect(
        largeWatch.elapsedMicroseconds,
        lessThan(smallBatchWatch.elapsedMicroseconds * 3),
        reason:
            'Expected linear scaling for splitSentences, got '
            '${largeWatch.elapsedMicroseconds}us for 8x line vs '
            '${smallBatchWatch.elapsedMicroseconds}us for 8x1x lines.',
      );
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

    test('counts words with one or more split-vowel patterns accurately', () {
      const expected = {
        'create': 2,
        'reaction': 3,
        'radiotherapy': 6,
        'leukemia': 4,
        'diarrhea': 4,
        'peritoneal': 4,
        'radioing': 4,
        'radiobiological': 8,
        'scientific': 4,
        'sodium': 3,
        'unusual': 4,
        'client': 2,
        'quiet': 2,
        'going': 2,
        'dying': 2,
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

  group('normalizeGlyphs', () {
    void becomes(String raw, String expected) =>
        expect(normalizeGlyphs(raw), expected, reason: raw);

    test('collapses runs of whitespace into a single space', () {
      becomes('a  b\n\tc', 'a b c');
      becomes('n\u2009=\u2009119', 'n = 119');
      becomes('a\u00a0\u202fb', 'a b');
    });

    test('unifies middle-dot decimal points between digits only', () {
      becomes('HR 0\u00b749', 'HR 0.49');
      becomes('1\u20275 mg', '1.5 mg');
      becomes('2\u22198 months', '2.8 months');
      becomes('Phase 3 trial \u00b7 Nausea', 'Phase 3 trial \u00b7 Nausea');
    });

    test('unifies dashes and quotation marks', () {
      becomes(
        'a\u2010b\u2011c\u2012d\u2013e\u2014f\u2015g\u2212h',
        'a-b-c-d-e-f-g-h',
      );
      becomes('\u2018a\u2019 \u201ab\u201b 5\u2032', "'a' 'b' 5'");
      becomes('\u201ca\u201d \u201eb\u201f 5\u2033', '"a" "b" 5"');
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
