import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/rule_sources.dart';

String words(int count) => List.filled(count, 'word').join(' ');

Set<RuleId> rulesFor(StoryDraft draft) => {
  for (final finding in checkLimits(draft, lungTrial)) finding.rule,
};

void main() {
  test('the reference story passes every limit', () {
    expect(checkLimits(lungStory(), lungTrial), isEmpty);
  });

  test('required fields may not be blank', () {
    expect(rulesFor(lungStory(headline: '')), contains(RuleId.requiredField));
    expect(
      rulesFor(lungStory(whyItMatters: '  \n')),
      contains(RuleId.requiredField),
    );
    expect(
      rulesFor(
        lungStory(
          keyTakeaways: const [
            Takeaway(label: '', text: 'A.'),
            Takeaway(label: 'The catch', text: 'B.'),
          ],
        ),
      ),
      contains(RuleId.requiredField),
    );
    expect(
      rulesFor(
        lungStory(
          glossary: const [GlossaryItem(term: 'x', definition: ' ')],
        ),
      ),
      contains(RuleId.requiredField),
    );
  });

  group('source link', () {
    test('must be https', () {
      final rules = rulesFor(
        lungStory(sourceUrl: 'http://doi.org/10.5555/example.lung.604'),
      );
      expect(rules, contains(RuleId.sourceUrlHttps));
    });

    test('must match the source record character for character', () {
      for (final url in [
        'https://doi.org/10.5555/example.lung.604/',
        'https://doi.org/10.5555/EXAMPLE.lung.604',
        'https://doi.org/10.5555/example.lung.604?x=1',
      ]) {
        expect(
          rulesFor(lungStory(sourceUrl: url)),
          contains(RuleId.sourceUrlMatches),
          reason: url,
        );
      }
    });
  });

  test('word limits allow the limit and refuse one more', () {
    StoryDraft withTakeaway(String label, String text) => lungStory(
      keyTakeaways: [
        Takeaway(label: label, text: text),
        const Takeaway(label: 'The catch', text: 'It may not last.'),
      ],
    );
    final cases = <int, StoryDraft Function(int)>{
      12: (n) => lungStory(badge: words(n)),
      20: (n) => lungStory(headline: '${words(n)}.'),
      65: (n) => lungStory(whyItMatters: '${words(n)}.'),
      140: (n) => lungStory(howItWorks: '${words(n)}.'),
      120: (n) => lungStory(whatsMissing: '${words(n)}.'),
      80: (n) => lungStory(correctionNote: '${words(n)}.'),
      4: (n) => withTakeaway(words(n), 'Fine.'),
      22: (n) => withTakeaway('The catch', '${words(n)}.'),
    };
    cases.forEach((limit, build) {
      expect(
        rulesFor(build(limit)),
        isNot(contains(RuleId.wordLimit)),
        reason: 'at $limit',
      );
      expect(
        rulesFor(build(limit + 1)),
        contains(RuleId.wordLimit),
        reason: 'at ${limit + 1}',
      );
    });
  });

  test('sentence limits allow the limit and refuse one more', () {
    String sentences(int n) => List.filled(n, 'It works.').join(' ');
    final cases = <int, StoryDraft Function(int)>{
      1: (n) => lungStory(headline: sentences(n)),
      3: (n) => lungStory(whyItMatters: sentences(n)),
      5: (n) => lungStory(howItWorks: sentences(n)),
      4: (n) => lungStory(whatsMissing: sentences(n)),
    };
    cases.forEach((limit, build) {
      expect(
        rulesFor(build(limit)),
        isNot(contains(RuleId.sentenceLimit)),
        reason: 'at $limit',
      );
      expect(
        rulesFor(build(limit + 1)),
        contains(RuleId.sentenceLimit),
        reason: 'at ${limit + 1}',
      );
    });
    expect(
      rulesFor(
        lungStory(
          keyTakeaways: const [
            Takeaway(label: 'The catch', text: 'One. Two.'),
            Takeaway(label: 'Who it fits', text: 'Adults.'),
          ],
        ),
      ),
      contains(RuleId.sentenceLimit),
    );
  });

  test('a story has two or three takeaways', () {
    List<Takeaway> bullets(int n) =>
        List.filled(n, const Takeaway(label: 'The catch', text: 'Unknown.'));
    for (final count in [0, 1, 4]) {
      expect(
        rulesFor(lungStory(keyTakeaways: bullets(count))),
        contains(RuleId.takeawayCount),
        reason: '$count',
      );
    }
    for (final count in [2, 3]) {
      expect(
        rulesFor(lungStory(keyTakeaways: bullets(count))),
        isNot(contains(RuleId.takeawayCount)),
        reason: '$count',
      );
    }
  });

  group('readability', () {
    test('dense prose is refused', () {
      expect(
        rulesFor(
          lungStory(
            whyItMatters:
                'Investigators demonstrated statistically significant '
                'amelioration of physiological deterioration following '
                'sequential administration of combination pharmacotherapy.',
          ),
        ),
        contains(RuleId.readabilityCeiling),
      );
    });

    test('long medicine names from the source do not count against it', () {
      final draft = lungStory(
        whyItMatters:
            'People took zelvorafine and docetaxel. Zelvorafine is a pill. '
            'Zelvorafine was the new part.',
      );
      expect(rulesFor(draft), isNot(contains(RuleId.readabilityCeiling)));
      expect(
        layerOneReadingGrade(draft, lungTrial),
        lessThan(
          layerOneReadingGrade(
            draft,
            SourceRecord(
              sourceId: lungTrial.sourceId,
              authority: lungTrial.authority,
              title: 'Unrelated',
              text: 'Nothing in common.',
              url: lungTrial.url,
              publishedOn: lungTrial.publishedOn,
              identifiers: lungTrial.identifiers,
            ),
          ),
        ),
      );
    });

    test('an ordinary long word is not exempt just because it is there', () {
      expect(isExemptClinicalTerm('immediately', 'immediately after'), isFalse);
      expect(
        isExemptClinicalTerm('statistically', 'statistically significant'),
        isFalse,
      );
      expect(
        isExemptClinicalTerm('administration', 'oral administration'),
        isFalse,
      );
      expect(isExemptClinicalTerm('zelvorafine', 'took zelvorafine'), isTrue);
      expect(isExemptClinicalTerm('chemotherapy', 'chemotherapy'), isTrue);
      expect(isExemptClinicalTerm('chemotherapy', 'no mention'), isFalse);
      expect(isExemptClinicalTerm('cancer', 'cancer'), isFalse);
    });

    test(
      'matches clinical terms case-insensitively on ASCII-letter boundaries',
      () {
        expect(
          isExemptClinicalTerm('Carcinoma', 'CARCINOMA was diagnosed.'),
          isTrue,
        );
        expect(
          isExemptClinicalTerm('carcinoma', 'The diagnosis was CARCINOMA'),
          isTrue,
        );
        expect(
          isExemptClinicalTerm('CARCINOMA', 'Stage III (carcinoma), treated.'),
          isTrue,
        );
        expect(
          isExemptClinicalTerm('carcinoma', 'Patients had adenocarcinoma.'),
          isFalse,
        );
        expect(
          isExemptClinicalTerm('carcinoma', 'Adenocarcinoma and carcinoma.'),
          isTrue,
        );
        expect(
          isExemptClinicalTerm('chemotherapy', 'chemotherapy-related fatigue'),
          isTrue,
        );
        expect(
          isExemptClinicalTerm('chemotherapy', 'chemotherapylike regimen'),
          isFalse,
        );
      },
    );

    test(
      'biologic four-letter suffixes and enzyme medicines from the source are '
      'exempt',
      () {
        const terms = [
          'zanquorimab-tgvs',
          'hyaluronidase-fihj',
          'zelvorafusp-tebn',
          'zelvorercept-abcd',
          'zelvoragrastim-sndz',
          'hyaluronidase',
          'asparaginase',
          'pegaspargase',
          'rasburicase',
          'glucarpidase',
        ];
        final sourceText = 'Adults received ${terms.join(' and ')}.';
        for (final term in terms) {
          expect(isExemptClinicalTerm(term, sourceText), isTrue, reason: term);
        }
        for (final nonMedicine in [
          'transaminases',
          'phosphatase',
          'polymerase',
          'intercept',
          'misconception',
          'zanquorimab-free',
          'open-label',
        ]) {
          expect(isMedicineName(nonMedicine), isFalse, reason: nonMedicine);
          expect(
            isExemptClinicalTerm(nonMedicine, nonMedicine),
            isFalse,
            reason: nonMedicine,
          );
        }
        expect(isExemptClinicalTerm('zanquorimab-tgvs', 'no mention'), isFalse);

        final biologicSource = SourceRecord(
          sourceId: lungTrial.sourceId,
          authority: lungTrial.authority,
          title: 'Zanquorimab-tgvs with hyaluronidase-fihj',
          text:
              'Adults received zanquorimab-tgvs with hyaluronidase-fihj after '
              'prior care.',
          url: lungTrial.url,
          publishedOn: lungTrial.publishedOn,
          identifiers: lungTrial.identifiers,
        );
        final draft = lungStory(
          whyItMatters:
              'Adults took zanquorimab-tgvs with hyaluronidase-fihj after '
              'prior care. Zanquorimab-tgvs and hyaluronidase-fihj were '
              'compared with standard care. Zanquorimab-tgvs with '
              'hyaluronidase-fihj slowed growth.',
        );
        expect(
          checkLimits(draft, biologicSource).map((f) => f.rule),
          isNot(contains(RuleId.readabilityCeiling)),
        );
        expect(
          checkLimits(draft, lungTrial).map((f) => f.rule),
          contains(RuleId.readabilityCeiling),
        );
      },
    );
  });

  group('jargon in the first layer', () {
    test('an unexplained abbreviation is refused', () {
      expect(
        rulesFor(lungStory(headline: 'New drug improved PFS in lung cancer.')),
        contains(RuleId.unexplainedJargonInLayerOne),
      );
      expect(
        rulesFor(
          lungStory(headline: 'New drug helps people with HER2 tumors.'),
        ),
        contains(RuleId.unexplainedJargonInLayerOne),
      );
    });

    test('familiar abbreviations are fine', () {
      for (final headline in [
        'The FDA approved a new lung cancer drug.',
        'The US approved a new lung cancer drug.',
        'The UK and EU approved a lung cancer drug for the NHS.',
        'A U.S. trial tested a lung cancer drug.',
      ]) {
        expect(
          rulesFor(lungStory(headline: headline)),
          isNot(contains(RuleId.unexplainedJargonInLayerOne)),
          reason: headline,
        );
      }
    });

    test('an abbreviation explained at first use is fine', () {
      for (final why in [
        'The test looks for a protein called epidermal growth factor '
            'receptor (EGFR). People with EGFR changes were included.',
        'The test looks for EGFR (a growth protein). It is common.',
      ]) {
        expect(
          rulesFor(lungStory(whyItMatters: why)),
          isNot(contains(RuleId.unexplainedJargonInLayerOne)),
          reason: why,
        );
      }
    });

    test('an abbreviation in the glossary is fine', () {
      expect(
        rulesFor(
          lungStory(
            headline: 'A new pill helps people with HER2 lung cancer.',
            glossary: const [
              GlossaryItem(term: 'HER2', definition: 'A growth protein.'),
            ],
          ),
        ),
        isNot(contains(RuleId.unexplainedJargonInLayerOne)),
      );
    });
  });

  test('a private question holds at most 280 characters', () {
    expect(checkQuestionLength('a' * 280), isEmpty);
    expect(checkQuestionLength('a' * 281).single.rule, RuleId.questionLength);
    // Each of these is one Unicode scalar value but two UTF-16 units.
    expect(checkQuestionLength('\u{1F33F}' * 280), isEmpty);
    expect(checkQuestionLength('\u{1F33F}' * 281), hasLength(1));
  });
}
