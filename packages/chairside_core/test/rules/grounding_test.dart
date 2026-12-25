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

  group('adversarial grounding cases', () {
    test('ratio complement framed as a resulting level is refused', () {
      final progressionSource = record(
        text:
            'The hazard ratio for progression was 0.64 with zorvatinib versus '
            'placebo. Progression occurred in 90 of 200 patients on zorvatinib '
            'and 110 of 200 patients on placebo.',
      );
      final cases = [
        (
          'The risk of the cancer growing fell to 36 percent of what it was '
              'with placebo.',
          progressionSource,
        ),
        ('The risk dropped to 38 percent.', lungTrial),
        ('The risk was 38 percent of the placebo rate.', lungTrial),
      ];
      for (final (why, source) in cases) {
        final rules = rulesOf([
          ...checkNumbers(quietStory(whyItMatters: why), source),
          ...checkGrounding(quietStory(whyItMatters: why), source),
        ]);
        expect(rules, contains(RuleId.hrComplementFraming), reason: why);
        expect(rules, contains(RuleId.absoluteMeasureMissing), reason: why);
      }
    });

    test('plain numbers for another endpoint do not satisfy layer one', () {
      final source = record(
        text:
            'The hazard ratio for progression was 0.58 with zorvatinib versus '
            'placebo. Progression occurred in 45 percent of patients on '
            'zorvatinib and 68 percent on placebo. Nausea was reported by 30 '
            'percent of patients on zorvatinib and 28 percent of patients on '
            'placebo.',
      );
      Set<RuleId> inWhy(String text) =>
          rulesOf(checkGrounding(quietStory(whyItMatters: text), source));

      expect(
        inWhy(
          'The risk of the cancer growing fell by 42 percent. Nausea was '
          'reported by 30 percent of patients on zorvatinib and 28 percent on '
          'placebo.',
        ),
        contains(RuleId.absoluteMeasureMissing),
      );
      expect(
        inWhy(
          'The risk of the cancer growing fell by 42 percent. Progression '
          'occurred in 45 percent of patients on zorvatinib and 68 percent on '
          'placebo.',
        ),
        isNot(contains(RuleId.absoluteMeasureMissing)),
      );
      expect(
        inWhy(
          'The risk of the cancer growing fell by 42 percent. That happened in '
          '45 percent versus 68 percent of patients.',
        ),
        isNot(contains(RuleId.absoluteMeasureMissing)),
      );
    });

    test('ahead of and against check comparators without false alarms', () {
      Set<RuleId> compare(String text) =>
          rulesOf(checkGrounding(quietStory(howItWorks: text), lungTrial));
      for (final sentence in [
        'Zorvatinib came out ahead of radiation.',
        'Zorvatinib was tested against surgery.',
      ]) {
        expect(
          compare(sentence),
          contains(RuleId.comparatorNotInSource),
          reason: sentence,
        );
      }
      for (final sentence in [
        'Zelvorafine works against lung tumors.',
        'Given two weeks ahead of surgery.',
        'It worked better than usual.',
      ]) {
        expect(
          compare(sentence),
          isNot(contains(RuleId.comparatorNotInSource)),
          reason: sentence,
        );
      }
    });

    test('single-arm sources refuse invented randomization or placebo', () {
      final singleArm = record(
        text:
            'In this single-arm study, all 84 patients received zorvatinib. '
            'There was no control group and no randomization. The objective '
            'response rate was 29 percent.',
      );
      Set<RuleId> check(String text) =>
          rulesOf(checkGrounding(quietStory(howItWorks: text), singleArm));

      for (final sentence in [
        'Patients were assigned by chance to zorvatinib or placebo, so the '
            'two groups started out alike.',
        'This randomized trial compared two groups.',
        'Some patients took a placebo.',
      ]) {
        expect(
          check(sentence),
          contains(RuleId.comparatorNotInSource),
          reason: sentence,
        );
      }
      expect(
        check(
          'There was no placebo or control group, and patients were not '
          'assigned by chance.',
        ),
        isNot(contains(RuleId.comparatorNotInSource)),
      );
    });

    test('ahead of and winner wording must match source direction', () {
      final nonInferior = record(
        text:
            'Zorvatinib was non-inferior to the standard pill for '
            'progression-free survival (hazard ratio 1.02). Zorvatinib was not '
            'superior to the standard pill.',
      );
      final nullTrial = record(
        text:
            'Objective response rates did not differ between zorvatinib and '
            'placebo, at 25 percent and 24 percent. No outcome favored either '
            'group.',
      );
      expect(
        rulesOf(
          checkGrounding(
            quietStory(
              howItWorks:
                  'In the trial, zorvatinib came out ahead of the usual pill.',
            ),
            nonInferior,
          ),
        ),
        contains(RuleId.superiorityDirection),
      );
      for (final sentence in [
        'Zorvatinib was the clear winner against placebo in this trial.',
        'Zorvatinib won out over placebo.',
        'Zorvatinib edged out placebo.',
      ]) {
        expect(
          rulesOf(checkGrounding(quietStory(headline: sentence), nullTrial)),
          contains(RuleId.superiorityDirection),
          reason: sentence,
        );
      }
      expect(
        rulesOf(
          checkGrounding(
            quietStory(
              howItWorks: 'Both treatments were given ahead of surgery.',
            ),
            nullTrial,
          ),
        ),
        isNot(contains(RuleId.superiorityDirection)),
      );
    });

    test('a takeaway label alone does not satisfy harms and limits', () {
      final source = record(
        text:
            'In this randomized trial of 214 adults, grade 3 liver injury '
            'occurred in 18 percent of patients on zorvatinib and 2 percent on '
            'placebo, and 11 patients stopped treatment because of it. The '
            'trial ran at 14 centers in 3 countries.',
      );
      expect(
        rulesOf(
          checkBalance(
            quietStory(
              keyTakeaways: const [
                Takeaway(
                  label: 'The catch',
                  text: 'The trial ran at 14 centers in 3 countries.',
                ),
                Takeaway(label: 'Who it fits', text: 'Adults in treatment.'),
              ],
            ),
            source,
          ),
        ),
        contains(RuleId.missingHarmsOrLimits),
      );
      expect(
        rulesOf(
          checkBalance(
            quietStory(
              keyTakeaways: const [
                Takeaway(
                  label: 'The catch',
                  text:
                      'Grade 3 liver injury occurred in 18 percent of patients '
                      'on zorvatinib, versus 2 percent on placebo.',
                ),
                Takeaway(label: 'Who it fits', text: 'Adults in treatment.'),
              ],
            ),
            source,
          ),
        ),
        isEmpty,
      );
    });

    test('round-2 relative risk, safety, comparator, and harm cases', () {
      // A-07
      final pfs = record(
        text:
            'The hazard ratio for progression or death was 0.58 with '
            'zanquorimab versus placebo.',
      );
      expect(
        rulesOf(
          checkGrounding(
            quietStory(
              whyItMatters:
                  'The risk of the cancer growing was lower for 42 percent of '
                  'melanoma patients on zanquorimab.',
            ),
            pfs,
          ),
        ),
        contains(RuleId.hrComplementFraming),
      );
      expect(
        rulesOf(
          checkGrounding(
            quietStory(
              whyItMatters:
                  'With zanquorimab, the risk of the cancer growing dropped 42 '
                  'percent.',
            ),
            pfs,
          ),
        ),
        contains(RuleId.absoluteMeasureMissing),
      );

      // A-08
      final safetySource = record(
        text:
            'Serious side effects occurred in 18 percent with the shorter '
            'course and 31 percent with the standard course (relative risk, '
            '0.58).',
      );
      expect(
        rulesOf(
          checkGrounding(
            quietStory(
              whyItMatters:
                  'The risk of serious side effects was 42 percent lower with '
                  'the shorter course, at 18 percent versus 31 percent with '
                  'the standard course.',
            ),
            safetySource,
          ),
        ),
        isNot(contains(RuleId.absoluteMeasureMissing)),
      );

      // A-09
      final singleArm = fdaRecord(
        title: 'FDA grants accelerated approval to quenlivatinib',
        text:
            'Approval was based on a single-arm trial of 84 patients. '
            'Objective response rate was 48% and the disease control rate was '
            '71%.',
      );
      final a09Findings = rulesOf(
        checkGrounding(
          quietStory(
            headline:
                'Tumors shrank in 48 percent of people who took quenlivatinib, '
                'more than with standard treatment.',
            howItWorks:
                'The trial had 84 adults, and chance decided who took '
                'quenlivatinib.',
          ),
          singleArm,
        ),
      );
      expect(
        a09Findings,
        containsAll([
          RuleId.comparatorNotInSource,
          RuleId.superiorityDirection,
        ]),
      );

      // A-12
      final fatal = record(
        text:
            'Fatal liver failure occurred in 4 patients on brindoparib and in '
            'none on placebo.',
      );
      expect(
        rulesOf(
          checkBalance(
            quietStory(
              keyTakeaways: const [
                Takeaway(
                  label: 'Result',
                  text:
                      'After 4 years, 88 percent were alive and free of '
                      'cancer, compared with 81 percent on placebo.',
                ),
                Takeaway(
                  label: 'Who it fits',
                  text:
                      'The trial enrolled adults who had surgery for early '
                      'breast cancer.',
                ),
              ],
            ),
            fatal,
          ),
        ),
        contains(RuleId.missingHarmsOrLimits),
      );

      // A-13 follow-ups
      final diarrheaWithStop = record(
        text:
            'Diarrhea occurred in 41% and 12% of patients. Side effects led 8% '
            'to stop treatment.',
      );
      expect(
        rulesOf(
          checkBalance(
            quietStory(
              keyTakeaways: const [
                Takeaway(
                  label: 'Side effects',
                  text:
                      'Diarrhea affected 41 percent of people on quenlivatinib '
                      'and 12 percent on placebo.',
                ),
                Takeaway(label: 'Who it fits', text: 'Adults in treatment.'),
              ],
            ),
            diarrheaWithStop,
          ),
        ),
        isEmpty,
      );
      final diarrheaOnly = record(
        text: 'Diarrhea occurred in 41% and 12% of patients.',
      );
      expect(
        rulesOf(
          checkBalance(
            quietStory(
              keyTakeaways: const [
                Takeaway(label: 'Result', text: 'Tumors shrank in adults.'),
                Takeaway(label: 'Who it fits', text: 'Adults in treatment.'),
              ],
            ),
            diarrheaOnly,
          ),
        ),
        contains(RuleId.missingHarmsOrLimits),
      );
    });

    test('direction checks ignore registry metadata in both direct and context paths', () {
      final source =
          record(
            title: 'Zelvorafine in colon cancer',
            text: 'In this randomized trial, 400 adults took zelvorafine or placebo.',
          ).withRegistry(
            const TrialRegistryRecord(
              nct: 'NCT01234567',
              status: 'COMPLETED',
              phases: ['PHASE3'],
              allocation: 'RANDOMIZED',
              enrollment: 400,
              title: 'Zelvorafine was superior to placebo',
            ),
          );
      final draft = quietStory(
        headline: 'Zelvorafine worked better than placebo for colon cancer',
      );
      expect(
        rulesOf(checkGrounding(draft, source)),
        contains(RuleId.superiorityDirection),
      );
      expect(
        rulesOf(checkDraft(draft, source)),
        contains(RuleId.superiorityDirection),
      );
    });
  });
}
