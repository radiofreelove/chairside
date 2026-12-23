import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/records.dart';
import '../support/rule_sources.dart';

Set<RuleId> rulesOf(List<Finding> findings) => {
  for (final finding in findings) finding.rule,
};

void main() {
  test('the reference story passes', () {
    expect(checkGrounding(lungStory(), lungTrial), isEmpty);
  });

  group('hazard ratio arithmetic', () {
    Set<RuleId> inBody(String sentence) => rulesOf([
      ...checkNumbers(quietStory(howItWorks: sentence), lungTrial),
      ...checkGrounding(quietStory(howItWorks: sentence), lungTrial),
    ]);

    test('is allowed in a sentence about risk', () {
      for (final sentence in [
        'Both drugs lowered the risk of the cancer growing by 38 percent, '
            'with a median of 9.6 months versus 5.4 months.',
        'The hazard ratio works out to a 38 percent lower risk, or 9.6 months '
            'versus 5.4 months.',
      ]) {
        final rules = inBody(sentence);
        expect(rules, isNot(contains(RuleId.hrComplementFraming)));
        expect(rules, isNot(contains(RuleId.numberNotInSource)));
      }
    });

    test('is refused when it sounds like a share of people', () {
      for (final sentence in [
        'The drugs helped 38 percent of people.',
        'The cancer stayed in check 38 percent longer.',
        'It worked 38 percent better.',
        'The risk was lower for 38 percent of people.',
      ]) {
        final rules = inBody(sentence);
        expect(rules, contains(RuleId.hrComplementFraming), reason: sentence);
        expect(rules, isNot(contains(RuleId.numberNotInSource)));
      }
    });

    test('works for ratios above one', () {
      final source = record(text: 'hazard ratio, 1.25 for stopping early');
      expect(
        rulesOf(
          checkNumbers(
            quietStory(howItWorks: 'It raised the risk by 25 percent.'),
            source,
          ),
        ),
        isEmpty,
      );
    });

    test('a percentage that the source prints needs no ratio', () {
      final source = record(
        text: 'The hazard ratio was 0.62. In all, 38% responded.',
      );
      expect(
        rulesOf(
          checkGrounding(
            quietStory(howItWorks: 'Tumors shrank in 38 percent of people.'),
            source,
          ),
        ),
        isNot(contains(RuleId.hrComplementFraming)),
      );
    });
  });

  group('absolute numbers', () {
    const relative =
        'Both drugs lowered the risk of the cancer growing by 38 percent.';
    const absolute =
        'The cancer stayed in check for 9.6 months, versus 5.4 months.';

    Set<RuleId> inWhy(String text, {String? body}) => rulesOf(
      checkGrounding(
        quietStory(whyItMatters: text, howItWorks: body ?? 'It is a pill.'),
        lungTrial,
      ),
    );

    test('must sit beside a relative number in the same field', () {
      expect(inWhy(relative), contains(RuleId.absoluteMeasureMissing));
      expect(
        inWhy(relative, body: absolute),
        contains(RuleId.absoluteMeasureMissing),
      );
      expect(
        inWhy('$relative $absolute'),
        isNot(contains(RuleId.absoluteMeasureMissing)),
      );
    });

    test('a relative takeaway needs plain numbers in the first layer', () {
      StoryDraft withBullet(String why) => quietStory(
        whyItMatters: why,
        keyTakeaways: const [
          Takeaway(label: 'By the numbers', text: relative),
          Takeaway(label: 'The catch', text: 'It is not yet known.'),
        ],
      );
      expect(
        rulesOf(checkGrounding(withBullet('Symptoms are hard.'), lungTrial)),
        contains(RuleId.absoluteMeasureMissing),
      );
      expect(
        rulesOf(checkGrounding(withBullet(absolute), lungTrial)),
        isNot(contains(RuleId.absoluteMeasureMissing)),
      );
    });

    test('a relative number in the second layer needs one somewhere', () {
      expect(
        rulesOf(checkGrounding(quietStory(howItWorks: relative), lungTrial)),
        contains(RuleId.absoluteMeasureMissing),
      );
      expect(
        rulesOf(
          checkGrounding(
            quietStory(howItWorks: relative, whyItMatters: absolute),
            lungTrial,
          ),
        ),
        isNot(contains(RuleId.absoluteMeasureMissing)),
      );
    });

    test('every relative phrase counts', () {
      for (final text in [
        'The hazard ratio was 0.62.',
        'People were twice as likely to respond.',
        'There were 38 percent fewer relapses.',
        'It cut the risk in half.',
        'The relative risk was lower.',
        'They were 1.5 times as likely to respond.',
      ]) {
        expect(
          inWhy(text),
          contains(RuleId.absoluteMeasureMissing),
          reason: text,
        );
      }
    });

    test('follow-up time and group size are not absolute results', () {
      expect(
        inWhy('$relative Doctors followed 604 people for 21.4 months.'),
        contains(RuleId.absoluteMeasureMissing),
      );
    });

    test('plain results need nothing more', () {
      for (final text in [
        absolute,
        'Tumors shrank in 48 percent of people.',
        'People felt better.',
      ]) {
        expect(
          inWhy(text),
          isNot(contains(RuleId.absoluteMeasureMissing)),
          reason: text,
        );
      }
    });
  });

  group('comparators', () {
    Set<RuleId> compare(String sentence, SourceRecord source) =>
        rulesOf(checkGrounding(quietStory(howItWorks: sentence), source));

    test('must be the ones the source used', () {
      for (final sentence in [
        'It was compared with docetaxel alone.',
        'Zelvorafine plus docetaxel versus docetaxel was the question.',
        'More people responded than with docetaxel.',
        'It reached 48 percent versus 29 percent.',
        'It reached 48 percent, compared with 29 percent for those who took '
            'docetaxel alone.',
      ]) {
        expect(
          compare(sentence, lungTrial),
          isNot(contains(RuleId.comparatorNotInSource)),
          reason: sentence,
        );
      }
      for (final sentence in [
        'It was compared with a placebo.',
        'It was compared with surgery.',
        'It worked better than radiation.',
        'Olanzapine versus docetaxel was the question.',
      ]) {
        expect(
          compare(sentence, lungTrial),
          contains(RuleId.comparatorNotInSource),
          reason: sentence,
        );
      }
    });

    test('plain words for the same comparator are fine', () {
      final cases = {
        'It was compared with a dummy pill.': 'or placebo',
        'It was compared with usual care.': 'or standard of care',
        'It was compared with standard care alone.': 'or usual care',
        'It was compared with standard treatment.': 'or standard therapy',
        'It beat the control group, versus controls.': 'the control arm',
      };
      cases.forEach((sentence, source) {
        expect(
          compare(sentence, record(text: 'Adults took a drug $source.')),
          isNot(contains(RuleId.comparatorNotInSource)),
          reason: sentence,
        );
      });
    });

    test('a comparison of numbers or time is not a comparator', () {
      for (final sentence in [
        'It lasted longer than 6 months.',
        'More than 600 people took part.',
        'Fewer than half of them stopped.',
        'It was better than expected.',
        'People felt worse than before.',
      ]) {
        expect(
          compare(sentence, lungTrial),
          isNot(contains(RuleId.comparatorNotInSource)),
          reason: sentence,
        );
      }
    });
  });

  group('direction', () {
    Set<RuleId> direction(String sentence, String source) => rulesOf(
      checkGrounding(
        quietStory(howItWorks: sentence),
        record(text: 'Adults took drug A or drug B. $source'),
      ),
    );

    void agrees(String sentence, String source) => expect(
      direction(sentence, source),
      isNot(contains(RuleId.superiorityDirection)),
      reason: '$sentence / $source',
    );

    void conflicts(String sentence, String source) => expect(
      direction(sentence, source),
      contains(RuleId.superiorityDirection),
      reason: '$sentence / $source',
    );

    test('better needs a source that says better', () {
      const claims = [
        'Drug A worked better than drug B.',
        'Drug A was superior to drug B.',
        'Drug A outperformed drug B.',
      ];
      for (final claim in claims) {
        agrees(claim, 'Drug A was superior to drug B.');
        agrees(claim, 'Drug A significantly improved sleep versus drug B.');
        conflicts(claim, 'Drug A was noninferior to drug B.');
        conflicts(claim, 'Drug A was non-inferior to drug B.');
        conflicts(claim, 'There was no significant difference.');
        conflicts(claim, 'Drug A was not superior to drug B.');
      }
    });

    test('better needs a comparison, not only a change', () {
      const claim = 'Drug A worked better than drug B.';
      agrees(claim, 'Sleep lasted longer with drug A than with drug B.');
      agrees(claim, 'Pain was lower compared with placebo.');
      conflicts(claim, 'Drug A caused prolonged low blood counts.');
      conflicts(claim, 'Sleep improved over 6 months.');
      conflicts(
        claim,
        'In this single-arm trial, sleep was better than before.',
      );
    });

    test('worse needs a source that says worse, not noninferior', () {
      const claim = 'Drug A was worse than drug B.';
      agrees(claim, 'Drug A was inferior to drug B.');
      agrees(claim, 'Sleep was worse with drug A.');
      conflicts(claim, 'Drug A was non-inferior to drug B.');
      conflicts(claim, 'Drug A was not inferior to drug B.');
    });

    test('as good as needs a source that says similar', () {
      const claims = [
        'Drug A worked as well as drug B.',
        'Drug A was not worse than drug B.',
        'Drug A was noninferior to drug B.',
      ];
      for (final claim in claims) {
        agrees(claim, 'Drug A was noninferior to drug B.');
        agrees(claim, 'Results were similar in the two groups.');
        agrees(claim, 'There was no significant difference.');
        conflicts(claim, 'Drug A was superior to drug B.');
      }
    });

    test('a story that claims no direction is fine', () {
      agrees('It is not known which drug is better.', 'Both were tested.');
      agrees('People felt better.', 'Both were tested.');
    });
  });

  group('survival claims', () {
    Set<RuleId> claim(String sentence, String source) => rulesOf(
      checkGrounding(
        quietStory(headline: sentence),
        record(text: 'Adults took drug A or drug B. $source'),
      ),
    );

    const lived = 'People with lung cancer lived longer with drug A.';

    test('are allowed for a mature, significant result', () {
      for (final source in [
        'Drug A significantly improved overall survival.',
        'Overall survival was significantly longer with drug A.',
        'Overall survival was longer with drug A (hazard ratio for death, '
            '0.78; 95% CI, 0.64 to 0.95; P=0.01).',
        'Median OS was 19.2 months versus 14.8 months (HR 0.78 [95% CI: 0.64, '
            '0.95]; p-value 0.0140).',
        'Overall survival, a key secondary end point tested in a prespecified '
            'hierarchy, was prolonged (hazard ratio, 0.70; P<0.001).',
        'At the final analysis, overall survival improved with drug A '
            '(HR 0\u00b771, 95% CI 0\u00b758\u20130\u00b787; p=0\u00b70009).',
        'The risk of death was 22% lower with drug A (P=0.003).',
      ]) {
        expect(
          claim(lived, source),
          isNot(contains(RuleId.survivalClaimUnsupported)),
          reason: source,
        );
      }
    });

    test('are refused for anything weaker', () {
      for (final source in [
        'Progression-free survival was significantly longer (P<0.001).',
        'Overall survival data were immature (hazard ratio, 0.78; P=0.01).',
        'A preliminary look showed improved overall survival (P=0.01).',
        'There was a trend toward longer overall survival (P=0.04).',
        'In an exploratory analysis, overall survival was longer (P=0.01).',
        'In the subgroup with high PD-L1, overall survival was longer '
            '(P=0.01).',
        'In a post hoc analysis, overall survival was longer (P=0.01).',
        'Overall survival was not significantly longer (P=0.21).',
        'Overall survival did not differ significantly between groups.',
        'Drug A did not improve overall survival (P=0.04).',
        'Overall survival was longer with drug A (hazard ratio, 0.90; '
            'P=0.21).',
        'The 8-year overall survival was 90.3% versus 83.2%.',
        'Results were consistent with longer overall survival (P=0.04).',
        'Overall survival was significantly shorter with drug A.',
        'No survival results were reported.',
        'Drug A was significantly better (hazard ratio for recurrence, new '
            'primary cancer, or death, 0.72; P=0.02).',
        'Metastasis, a second cancer, or death from any cause was '
            'significantly less common, a longer time free of all three '
            '(P=0.01).',
        'Drug A lowered the risk of progression, relapse, or death (P=0.01).',
      ]) {
        expect(
          claim(lived, source),
          contains(RuleId.survivalClaimUnsupported),
          reason: source,
        );
      }
    });

    test('every way of saying it counts', () {
      const weak = 'Progression-free survival was significantly longer.';
      for (final sentence in [
        'Drug A helped people live longer.',
        'People are living longer with drug A.',
        'Drug A improved overall survival.',
        'Drug A extended lives.',
        'Drug A extended survival.',
        'Drug A had a survival benefit.',
        'Fewer people died with drug A.',
        'Drug A lowered the risk of death.',
        'Drug A saved lives.',
        'People survived longer with drug A.',
        'Drug A could mean a longer life.',
        'Drug A added months to their lives.',
        'More people were alive with drug A.',
        'People were more likely to be alive with drug A.',
        'Drug A was better than no treatment, and people lived longer.',
        'Drug A did not cause hair loss, and it helped people live longer.',
        'People lived longer than those who did not take drug A.',
        'Compared with people who did not take it, they lived longer.',
      ]) {
        expect(
          claim(sentence, weak),
          contains(RuleId.survivalClaimUnsupported),
          reason: sentence,
        );
      }
    });

    test('saying it is unknown is not a claim', () {
      const weak = 'Overall survival data were immature.';
      for (final sentence in [
        'It is not yet known whether people live longer.',
        'It is too early to know if people lived longer.',
        'Drug A did not help people live longer.',
        'Researchers do not know if it extends survival.',
        'People lived longer without their cancer growing.',
        'There is no proof that people live longer.',
        'There was no clear survival benefit.',
        'Drug A did not, on average, help people live longer.',
        'It is too early to say that drug A helps people live longer.',
        'It is not clear whether drug A slows the cancer, eases pain, and '
            'helps people live longer.',
      ]) {
        expect(
          claim(sentence, weak),
          isNot(contains(RuleId.survivalClaimUnsupported)),
          reason: sentence,
        );
      }
    });

    test('a significant result elsewhere does not spill over', () {
      expect(
        claim(
          lived,
          'Sleep improved significantly (P=0.01). Overall survival was 19.2 '
          'months with drug A and 18.8 months with drug B.',
        ),
        contains(RuleId.survivalClaimUnsupported),
      );
    });
  });

  group('harms and limits', () {
    Set<RuleId> balance(StoryDraft draft, [SourceRecord? source]) =>
        rulesOf(checkBalance(draft, source ?? lungTrial));

    test('at least one takeaway must carry a harm, limit, or unknown', () {
      expect(balance(lungStory()), isEmpty);
      expect(
        balance(
          lungStory(
            keyTakeaways: const [
              Takeaway(label: 'By the numbers', text: 'It lasted 9.6 months.'),
              Takeaway(label: 'Who it fits', text: 'Adults with lung cancer.'),
            ],
          ),
        ),
        contains(RuleId.missingHarmsOrLimits),
      );
    });

    test('when the source names none, the second layer may carry it', () {
      final silent = record(text: 'Drug A improved sleep in adults.');
      const bullets = [
        Takeaway(label: 'By the numbers', text: 'Sleep improved.'),
        Takeaway(label: 'Who it fits', text: 'Adults in treatment.'),
      ];
      expect(
        balance(
          quietStory(
            keyTakeaways: bullets,
            whatsMissing: 'The report does not list side effects.',
          ),
          silent,
        ),
        isEmpty,
      );
      expect(
        balance(
          quietStory(
            keyTakeaways: bullets,
            whatsMissing: 'This was a randomized trial of adults.',
          ),
          silent,
        ),
        contains(RuleId.missingHarmsOrLimits),
      );
    });

    test('the label can carry the signal', () {
      for (final label in ['The catch', 'Side effects', 'Still unknown']) {
        expect(
          balance(
            quietStory(
              keyTakeaways: [
                Takeaway(
                  label: label,
                  text: 'Daytime sleepiness was more common at first.',
                ),
                const Takeaway(label: 'By the numbers', text: 'Sleep eased.'),
              ],
            ),
          ),
          isEmpty,
          reason: label,
        );
      }
    });
  });
}
