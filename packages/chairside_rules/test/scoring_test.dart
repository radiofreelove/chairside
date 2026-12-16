import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

StoryFacts _facts({
  EvidenceStage stage = EvidenceStage.phase3Trial,
  ApprovalPathway pathway = ApprovalPathway.none,
  Jurisdiction jurisdiction = Jurisdiction.us,
  bool supportive = false,
  bool randomized = true,
  EndpointFamily? endpoint,
  double? gain,
  double? hr,
  bool os = false,
  bool qol = false,
  bool noBenefit = false,
}) => StoryFacts(
  stage: stage,
  pathway: pathway,
  jurisdiction: jurisdiction,
  isSupportiveCare: supportive,
  isRandomized: randomized,
  headlineEndpoint: endpoint,
  gainMonths: gain,
  hazardRatio: hr,
  verifiedOsBenefit: os,
  supportiveQolBenefit: qol,
  headlineReportsNoBenefit: noBenefit,
);

Subscores _scores(int e, int r, int c, int h) => Subscores(
  evidenceStage: e,
  patientRelevance: r,
  clarity: c,
  constructiveHope: h,
);

void main() {
  group('Subscores', () {
    test('each is 0 to 25', () {
      expect(() => _scores(26, 0, 0, 0), throwsArgumentError);
      expect(() => _scores(0, -1, 0, 0), throwsArgumentError);
      expect(_scores(25, 25, 25, 25).composite, 100);
    });

    test('the final score is the lower of code and model', () {
      final code = _scores(22, 19, 25, 18);
      final model = _scores(24, 15, 25, 20);
      expect(code.lowerOf(model), _scores(22, 15, 25, 18));
      expect(model.lowerOf(code), code.lowerOf(model));
    });

    test('write their JSON names', () {
      expect(_scores(1, 2, 3, 4).toJson(), {
        'evidence_stage_score': 1,
        'patient_relevance_score': 2,
        'clarity_score': 3,
        'constructive_hope_score': 4,
      });
    });
  });

  group('evidence stage score', () {
    test('ranks regulatory, guideline and phase 3 high', () {
      expect(
        evidenceStageScore(
          _facts(
            stage: EvidenceStage.regulatoryDecision,
            pathway: ApprovalPathway.regular,
          ),
        ),
        25,
      );
      expect(
        evidenceStageScore(
          _facts(
            stage: EvidenceStage.regulatoryDecision,
            pathway: ApprovalPathway.accelerated,
          ),
        ),
        21,
      );
      expect(
        evidenceStageScore(_facts(stage: EvidenceStage.clinicalGuideline)),
        24,
      );
      expect(evidenceStageScore(_facts(stage: EvidenceStage.safetyNotice)), 23);
      expect(evidenceStageScore(_facts()), 22);
      expect(
        evidenceStageScore(_facts(stage: EvidenceStage.systematicReview)),
        20,
      );
    });

    test('lets a phase 2 trial reach 15 only when randomized', () {
      expect(
        evidenceStageScore(_facts(stage: EvidenceStage.phase2Trial)),
        greaterThanOrEqualTo(Gate.minEvidenceStage),
      );
      expect(
        evidenceStageScore(
          _facts(stage: EvidenceStage.phase2Trial, randomized: false),
        ),
        lessThan(Gate.minEvidenceStage),
      );
    });
  });

  group('patient relevance score', () {
    test('adjusts decisions by where they apply', () {
      final us = _facts(stage: EvidenceStage.regulatoryDecision);
      final eu = _facts(
        stage: EvidenceStage.regulatoryDecision,
        jurisdiction: Jurisdiction.eu,
      );
      expect(patientRelevanceScore(us), 24);
      expect(patientRelevanceScore(eu), 19);
    });

    test('does not adjust trials by jurisdiction', () {
      expect(
        patientRelevanceScore(_facts(jurisdiction: Jurisdiction.uk)),
        patientRelevanceScore(_facts()),
      );
    });

    test('adds 2 for supportive care and stays within 25', () {
      expect(patientRelevanceScore(_facts(supportive: true)), 21);
      expect(
        patientRelevanceScore(
          _facts(stage: EvidenceStage.safetyNotice, supportive: true),
        ),
        25,
      );
    });
  });

  group('clarity score', () {
    test('gives the reference draft full marks', () {
      expect(clarityScore(lungDraft), 25);
    });

    test('loses points for long Layer 1 sentences', () {
      final long = '${List.filled(50, 'word').join(' ')}. Not yet known.';
      expect(clarityScore({DraftField.whyItMatters: long}), 22);
      final longer = '${List.filled(60, 'word').join(' ')}. Not yet known.';
      expect(clarityScore({DraftField.whyItMatters: longer}), 19);
    });

    test('loses points for unexplained abbreviations in Layer 1', () {
      expect(
        clarityScore({
          DraftField.whyItMatters:
              'PFS and ORR improved; OS and DFS are unknown. The FDA agreed.',
        }),
        19,
      );
    });

    test('loses points for many very long words', () {
      expect(
        clarityScore({
          DraftField.whyItMatters:
              'Immunohistochemistry pharmacodynamics, not yet known.',
        }),
        22,
      );
    });

    test('loses points when no limit is stated', () {
      expect(
        clarityScore({DraftField.whyItMatters: 'The drug helped people.'}),
        21,
      );
    });
  });

  group('constructive hope score', () {
    test('starts from the stage and adds verified benefits', () {
      expect(constructiveHopeScore(_facts()), 18);
      expect(constructiveHopeScore(_facts(os: true)), 21);
      expect(constructiveHopeScore(_facts(supportive: true, qol: true)), 20);
      expect(
        constructiveHopeScore(
          _facts(
            stage: EvidenceStage.regulatoryDecision,
            pathway: ApprovalPathway.regular,
          ),
        ),
        20,
      );
    });

    test('drops when the headline reports no benefit', () {
      expect(constructiveHopeScore(_facts(noBenefit: true)), 12);
    });
  });

  group('surrogate cap', () {
    final modest = _facts(endpoint: EndpointFamily.pfs, gain: 1.5, hr: 0.85);

    test('applies to a modest surrogate benefit', () {
      expect(surrogateCapApplies(modest), isTrue);
      expect(codeSubscores(modest, lungDraft).constructiveHope, 14);
      expect(
        surrogateCapApplies(_facts(endpoint: EndpointFamily.response)),
        isTrue,
      );
      expect(
        surrogateCapApplies(
          _facts(endpoint: EndpointFamily.pfs, gain: 2.9, hr: 0.78),
        ),
        isTrue,
      );
    });

    final exemptions = {
      'overall survival is the headline': _facts(
        endpoint: EndpointFamily.os,
        gain: 1.5,
        hr: 0.85,
      ),
      'no endpoint in the headline': _facts(gain: 1.5, hr: 0.85),
      'the gain is 3.0 months': _facts(
        endpoint: EndpointFamily.pfs,
        gain: 3,
        hr: 0.85,
      ),
      'the hazard ratio is below 0.78': _facts(
        endpoint: EndpointFamily.pfs,
        gain: 1.5,
        hr: 0.77,
      ),
      'a verified overall survival benefit': _facts(
        endpoint: EndpointFamily.pfs,
        gain: 1.5,
        hr: 0.85,
        os: true,
      ),
      'an approval': _facts(
        stage: EvidenceStage.regulatoryDecision,
        pathway: ApprovalPathway.accelerated,
        endpoint: EndpointFamily.response,
      ),
      'a guideline change': _facts(
        stage: EvidenceStage.clinicalGuideline,
        endpoint: EndpointFamily.pfs,
      ),
      'a safety or shortage alert': _facts(
        stage: EvidenceStage.safetyNotice,
        endpoint: EndpointFamily.response,
      ),
      'a supportive-care quality-of-life benefit': _facts(
        endpoint: EndpointFamily.response,
        supportive: true,
        qol: true,
      ),
    };
    for (final MapEntry(key: name, value: facts) in exemptions.entries) {
      test('does not apply with $name', () {
        expect(surrogateCapApplies(facts), isFalse);
      });
    }
  });

  group('gate', () {
    test('passes at exactly the thresholds', () {
      final result = checkGate(_scores(15, 18, 25, 18), findingCount: 0);
      expect(result.passes, isTrue);
      expect(_scores(15, 18, 25, 18).composite, 76);
    });

    test('fails below each threshold or with any finding', () {
      expect(
        checkGate(_scores(15, 18, 24, 18), findingCount: 0).passes,
        isFalse,
      );
      expect(
        checkGate(_scores(14, 19, 25, 18), findingCount: 0).passes,
        isFalse,
      );
      expect(
        checkGate(_scores(16, 18, 25, 17), findingCount: 0).passes,
        isFalse,
      );
      final withFinding = checkGate(_scores(25, 25, 25, 25), findingCount: 1);
      expect(withFinding.reasons, ['1 rule finding']);
    });

    test('lists every reason', () {
      expect(checkGate(_scores(0, 0, 0, 0), findingCount: 2).reasons, [
        'composite 0 is below 76',
        'evidence 0 is below 15',
        'hope 0 is below 18',
        '2 rule findings',
      ]);
    });
  });

  group('analyzeStory', () {
    test('reads the lung draft and source', () {
      final facts = analyzeStory(
        draft: lungDraft,
        source: lungSource,
        stage: EvidenceStage.phase3Trial,
        pathway: ApprovalPathway.none,
        jurisdiction: Jurisdiction.international,
        isSupportiveCare: false,
      );
      expect(facts.headlineEndpoint, EndpointFamily.pfs);
      expect(facts.gainMonths, closeTo(4.4, 1e-9));
      expect(facts.hazardRatio, 0.62);
      expect(facts.isRandomized, isTrue);
      expect(facts.verifiedOsBenefit, isFalse);
      expect(surrogateCapApplies(facts), isFalse);
      final scores = codeSubscores(facts, lungDraft);
      expect(scores, _scores(22, 19, 25, 18));
      expect(checkGate(scores, findingCount: 0).passes, isTrue);
    });

    test('caps a lung draft whose gain is under 3 months', () {
      final source = lungSource
          .replaceAll('14.2 months', '11.1 months')
          .replaceAll('0.62', '0.84');
      final draft = {
        ...lungDraft,
        DraftField.whyItMatters: lungDraft[DraftField.whyItMatters]!.replaceAll(
          '14.2 months',
          '11.1 months',
        ),
      };
      final facts = analyzeStory(
        draft: draft,
        source: source,
        stage: EvidenceStage.phase3Trial,
        pathway: ApprovalPathway.none,
        jurisdiction: Jurisdiction.international,
        isSupportiveCare: false,
      );
      expect(facts.gainMonths, closeTo(1.3, 1e-9));
      expect(facts.hazardRatio, 0.84);
      expect(codeSubscores(facts, draft).constructiveHope, 14);
    });

    test('finds a verified survival benefit and no-benefit headlines', () {
      final facts = analyzeStory(
        draft: {DraftField.headline: 'The drug did not slow cancer growth.'},
        source: survivalSource,
        stage: EvidenceStage.phase3Trial,
        pathway: ApprovalPathway.none,
        jurisdiction: Jurisdiction.us,
        isSupportiveCare: true,
      );
      expect(facts.verifiedOsBenefit, isTrue);
      expect(facts.headlineReportsNoBenefit, isTrue);
      expect(facts.supportiveQolBenefit, isFalse);
    });

    test('treats non-randomized and not randomly assigned sources as non-randomized', () {
      for (final source in [
        'In this single-arm, non-randomized phase 2 trial, 80 patients took drug X.',
        'In a phase 2 trial, patients were not randomly assigned to drug X.',
        'An unrandomized phase 2 study evaluated drug X.',
      ]) {
        final facts = analyzeStory(
          draft: lungDraft,
          source: source,
          stage: EvidenceStage.phase2Trial,
          pathway: ApprovalPathway.none,
          jurisdiction: Jurisdiction.international,
          isSupportiveCare: false,
        );
        expect(facts.isRandomized, isFalse, reason: source);
        expect(evidenceStageScore(facts), lessThan(Gate.minEvidenceStage));
      }
      final randomizedFacts = analyzeStory(
        draft: lungDraft,
        source: 'Patients were randomly assigned in a phase 2 trial.',
        stage: EvidenceStage.phase2Trial,
        pathway: ApprovalPathway.none,
        jurisdiction: Jurisdiction.international,
        isSupportiveCare: false,
      );
      expect(randomizedFacts.isRandomized, isTrue);
    });

    test('ignores follow-up duration when computing median endpoint gain', () {
      final facts = analyzeStory(
        draft: {
          DraftField.headline:
              'Added drug slowed progression in advanced kidney cancer.',
          DraftField.whyItMatters:
              'At a median follow-up of 24 months, median progression-free '
              'survival was 11.0 months versus 9.5 months with placebo.',
          DraftField.layerTwoBody: 'Side effects were similar.',
        },
        source:
            'At a median follow-up of 24 months, median progression-free survival '
            'was 11.0 months versus 9.5 months (HR 0.85).',
        stage: EvidenceStage.phase3Trial,
        pathway: ApprovalPathway.none,
        jurisdiction: Jurisdiction.international,
        isSupportiveCare: false,
      );
      expect(facts.headlineEndpoint, EndpointFamily.pfs);
      expect(facts.gainMonths, closeTo(1.5, 1e-9));
      expect(surrogateCapApplies(facts), isTrue);
    });
  });
}
