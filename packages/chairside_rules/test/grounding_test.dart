import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

List<RuleId> _rules(DraftText draft, [String source = lungSource]) => [
  for (final f in checkGrounding(draft, source)) f.rule,
];

void main() {
  test('the reference lung draft is fully grounded', () {
    expect(checkGrounding(lungDraft, lungSource), isEmpty);
  });

  group('numbers', () {
    test('a number missing from the source fails', () {
      final draft = lungWith(
        DraftField.studyContext,
        'This was a randomized phase 3 trial at 61 hospitals.',
      );
      expect(_rules(draft), [RuleId.numberNotInSource]);
    });

    test('a number with a different unit fails', () {
      final draft = lungWith(
        DraftField.studyContext,
        'This trial ran for 60 months at 9 sites in each country.',
      );
      expect(_rules(draft), [RuleId.numberNotInSource]);
    });

    test('a phase written differently still matches', () {
      final draft = lungWith(DraftField.badge, 'Phase III trial, lung cancer');
      expect(_rules(draft), isEmpty);
      final wrong = lungWith(DraftField.badge, 'Phase 2 trial, lung cancer');
      expect(_rules(wrong), [RuleId.numberNotInSource]);
    });

    test('number words match digits, and digits match number words', () {
      final draft = lungWith(
        DraftField.studyContext,
        'The trial ran at sixty hospitals in nine countries.',
      );
      expect(_rules(draft), isEmpty);
    });

    test('half matches half, 50 percent or 0.5, but not half-life', () {
      expect(
        _rules({
          DraftField.layerTwoBody: 'Half of the people took the drug.',
        }, 'Of 200 patients, 50% took the drug.'),
        isEmpty,
      );
      expect(
        _rules({
          DraftField.layerTwoBody: 'Half of the people took the drug.',
        }, 'Of 200 patients, 40% took the drug.'),
        [RuleId.numberNotInSource],
      );
      expect(
        _rules({
          DraftField.layerTwoBody: 'The drug has a short half-life.',
        }, 'The drug was given daily.'),
        isEmpty,
      );
    });

    test('confidence intervals are not mistaken for results', () {
      expect(
        _rules({
          DraftField.layerTwoBody: 'Progression was delayed (0.48 to 0.80).',
        }),
        [RuleId.numberNotInSource, RuleId.numberNotInSource],
      );
      expect(
        _rules({
          DraftField.layerTwoBody: '95 percent of people finished treatment.',
        }, 'Treatment effect was 0.7 (95% CI, 0.6 to 0.8).'),
        [RuleId.numberNotInSource],
      );
    });

    test('thousands separators, leading dots and trailing zeros normalize', () {
      expect(
        _rules({
          DraftField.layerTwoBody: 'It enrolled 5100 people; 0.5 percent left.',
        }, 'The trial enrolled 5,100 patients and .50% withdrew.'),
        isEmpty,
      );
      expect(
        _rules({
          DraftField.layerTwoBody: 'The median was 12 months.',
        }, 'The median was 12.0 months.'),
        isEmpty,
      );
    });

    test('gene, drug and registry names are not numbers', () {
      expect(
        _rules({
          DraftField.layerTwoBody:
              'It targets HER2 and CDK4/6, unlike 5-FU, in NCT09999901.',
        }, 'A study of a new drug.'),
        isEmpty,
      );
    });
  });

  group('hazard ratio complements', () {
    test('are allowed with relative framing', () {
      final draft = lungWith(
        DraftField.layerTwoBody,
        'Radiation lowered the risk of the cancer growing by 38 percent.',
      );
      expect(_rules(draft), isEmpty);
    });

    test('are rejected without it', () {
      final draft = lungWith(
        DraftField.layerTwoBody,
        'Radiation helped 38 percent more people.',
      );
      expect(_rules(draft), [RuleId.hrComplementFraming]);
    });

    test('a percent that is not the complement is not grounded', () {
      final draft = lungWith(
        DraftField.layerTwoBody,
        'Radiation lowered the risk of the cancer growing by 40 percent.',
      );
      expect(_rules(draft), [RuleId.numberNotInSource]);
    });
  });

  group('absolute measures', () {
    test('relative framing needs an absolute measure somewhere', () {
      final draft = {
        DraftField.headline: 'Radiation slowed lung cancer growth.',
        DraftField.whyItMatters:
            'Adding radiation lowered the risk of the cancer growing by 38 '
            'percent (hazard ratio 0.62).',
      };
      expect(
        _rules(draft),
        unorderedEquals([
          RuleId.absoluteMeasureMissing,
          RuleId.layerOneSelfContained,
        ]),
      );
    });

    test('Layer 1 must hold its own absolute measure', () {
      final draft = {
        DraftField.whyItMatters:
            'Adding radiation lowered the risk of the cancer growing by 38 '
            'percent.',
        DraftField.layerTwoBody:
            'The median was 14.2 months with radiation and 9.8 months without '
            'it.',
      };
      expect(_rules(draft), [RuleId.layerOneSelfContained]);
    });

    test('a relative reduction with both medians in Layer 1 passes', () {
      final draft = {
        DraftField.whyItMatters:
            'Adding radiation lowered the risk of the cancer growing by 38 '
            'percent. The cancer was held back for a median of 14.2 months '
            'with radiation and 9.8 months without it.',
      };
      expect(_rules(draft), isEmpty);
    });

    test('event rates in each group count as absolute', () {
      expect(
        hasAbsoluteMeasure('It happened in 68 percent and 52 percent.'),
        isTrue,
      );
      expect(hasAbsoluteMeasure('It helped 68 percent of people.'), isTrue);
      expect(hasAbsoluteMeasure('The risk was 30 percent lower.'), isFalse);
    });
  });

  group('endpoints', () {
    test('a PFS figure presented as overall survival fails', () {
      final draft = lungWith(
        DraftField.whyItMatters,
        'People lived a median of 14.2 months overall when radiation was '
        'added, and overall survival was 14.2 months.',
      );
      expect(_rules(draft), contains(RuleId.endpointMismatch));
    });

    test('the same figure under the right endpoint passes', () {
      final draft = lungWith(
        DraftField.whyItMatters,
        'Progression-free survival was a median of 14.2 months with '
        'radiation and 9.8 months without it.',
      );
      expect(_rules(draft), isEmpty);
    });

    test('plain words map to endpoint families', () {
      List<EndpointFamily> families(String s) => [
        for (final m in endpointMentions(s)) m.family,
      ];
      expect(families('alive without the cancer returning'), [
        EndpointFamily.efs,
      ]);
      expect(families('disease-free survival'), [EndpointFamily.efs]);
      expect(families('without their cancer growing'), [EndpointFamily.pfs]);
      expect(families('hazard ratio for progression or death'), [
        EndpointFamily.pfs,
      ]);
      expect(families('people lived longer'), [EndpointFamily.os]);
      expect(families('tumors shrank'), [EndpointFamily.response]);
      expect(families('serious side effects'), [EndpointFamily.safetyAe]);
      expect(families('OS and PFS'), [EndpointFamily.os, EndpointFamily.pfs]);
    });

    test('a number takes the nearest endpoint before it', () {
      final numbers = findNumbers(
        'PFS was 14.2 months and overall survival was 30.1 months.',
      );
      expect(
        [for (final n in numbers) n.family],
        [EndpointFamily.pfs, EndpointFamily.os],
      );
    });

    test('a PFS hazard ratio complement reported as death fails', () {
      final draft = lungWith(
        DraftField.whyItMatters,
        'Adding radiation lowered the relative risk of death by 38 percent. '
        'The cancer stayed controlled for 14.2 months vs 9.8 months.',
      );
      expect(_rules(draft), contains(RuleId.endpointMismatch));
    });
  });

  group('comparators', () {
    test('a pair the source compares passes, in either order', () {
      for (final text in [
        'Radiation versus systemic therapy alone was tested.',
        'Systemic therapy vs. radiation was tested.',
      ]) {
        expect(_rules({DraftField.layerTwoBody: text}), isEmpty, reason: text);
      }
    });

    test('a pair the source does not compare fails', () {
      expect(
        _rules({
          DraftField.layerTwoBody: 'The trial tested radiation versus surgery.',
        }),
        [RuleId.comparatorNotInSource],
      );
    });

    test('superiority in the source direction passes', () {
      expect(
        _rules({
          DraftField.layerTwoBody:
              'Radiation plus drug treatment was better than systemic therapy '
              'alone.',
        }),
        isEmpty,
      );
    });

    test('superiority in the opposite direction fails', () {
      final findings = checkGrounding({
        DraftField.layerTwoBody:
            'Systemic therapy alone was better than radiation plus systemic '
            'therapy.',
      }, lungSource);
      expect([for (final f in findings) f.rule], [RuleId.superiorityDirection]);
      expect(findings.single.message, contains('opposite'));
    });

    test('superiority the source never claims fails', () {
      expect(
        _rules({
          DraftField.layerTwoBody:
              'The added drug was better than placebo for nausea.',
        }, 'Nausea was reported less often with the added drug.'),
        [RuleId.superiorityDirection],
      );
    });

    test('non-inferior and negated comparisons are not superiority claims', () {
      for (final text in [
        'Drug A was non-inferior to drug B.',
        'Drug A was not superior to drug B.',
        'Drug A was no better than drug B.',
        'Drug A did not outperform drug B.',
        'Drug A was not inferior to drug B.',
      ]) {
        expect(superiorityClaims(text), isEmpty, reason: text);
      }
    });

    test(
      'negated source comparison does not ground a draft superiority claim',
      () {
        expect(
          _rules({
            DraftField.layerTwoBody: 'Drug A was superior to drug B.',
          }, 'Drug A was not superior to drug B.'),
          [RuleId.superiorityDirection],
        );
      },
    );
  });

  group('survival claims', () {
    final claim = {
      DraftField.whyItMatters:
          'People who took the added drug lived longer: a median of 30.1 '
          'months compared with 25.4 months with placebo.',
    };

    test('pass with a significant, mature, primary result', () {
      expect(_rules(claim, survivalSource), isEmpty);
      expect(
        hasSupportedSurvivalBenefit(
          'The key secondary end point, overall survival, was significantly '
          'improved.',
        ),
        isTrue,
      );
    });

    final unsupported = {
      'immature':
          'Overall survival was longer with the added drug (median, 30.1 vs. '
          '25.4 months), but the data are immature.',
      'not significant':
          'Overall survival was numerically longer with the added drug '
          '(median, 30.1 vs. 25.4 months; P=0.21), not statistically '
          'significant.',
      'a p-value of 0.05 or more':
          'Overall survival was longer with the added drug (median, 30.1 vs. '
          '25.4 months; P=0.08).',
      'exploratory':
          'In an exploratory analysis, overall survival was significantly '
          'longer (median, 30.1 vs. 25.4 months).',
      'secondary':
          'In a secondary analysis, overall survival was significantly longer '
          '(median, 30.1 vs. 25.4 months).',
      'negated':
          'The added drug did not improve overall survival (median, 30.1 vs. '
          '25.4 months).',
      'absent': 'Progression-free survival was 30.1 vs. 25.4 months.',
    };
    for (final MapEntry(key: name, value: source) in unsupported.entries) {
      test('fail when the source result is $name', () {
        expect(
          _rules(claim, source),
          contains(RuleId.survivalClaimUnsupported),
        );
      });
    }

    test('hedged or negated draft sentences are not claims', () {
      for (final text in [
        'The trial has not yet shown whether people live longer.',
        'Whether the pill helps people live longer is not yet known.',
        'The drug did not improve overall survival.',
        'There was no survival benefit.',
      ]) {
        expect(survivalClaims(text), isEmpty, reason: text);
      }
      expect(
        survivalClaims('People lived longer with the drug.'),
        hasLength(1),
      );
      expect(
        survivalClaims('The drug lowered the risk of death.'),
        hasLength(1),
      );
    });
  });
}
