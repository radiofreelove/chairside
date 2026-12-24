import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/records.dart';
import '../support/rule_sources.dart';
import 'quotes_test.dart' show claim;

const passingVerdict = EditorialVerdict(
  pass: true,
  noSpinOrOverstatement: true,
  primaryVsSecondaryHonest: true,
  harmsAndLimitsDisclosed: true,
  noMedicalAdvice: true,
  axiosVoxPlainClarity: true,
  scores: StoryScores(
    evidenceStage: 24,
    patientRelevance: 23,
    clarity: 24,
    constructiveHope: 22,
  ),
  blockingIssues: [],
);

StoryScores scores(int evidence, int relevance, int clarity, int hope) =>
    StoryScores(
      evidenceStage: evidence,
      patientRelevance: relevance,
      clarity: clarity,
      constructiveHope: hope,
    );

void main() {
  group('auditor consensus', () {
    List<Finding> consensus({
      List<AuditedClaim>? claims,
      EditorialVerdict verdict = passingVerdict,
    }) => checkAuditorConsensus(
      claims: claims ?? [claim('604 adults received zelvorafine')],
      verdict: verdict,
    );

    test('two clean audits pass', () => expect(consensus(), isEmpty));

    test('one unsupported claim blocks the story', () {
      final findings = consensus(
        claims: [
          claim('604 adults received zelvorafine'),
          claim('hazard ratio for death, 0.78', supported: false),
        ],
      );
      expect(findings.single.rule, RuleId.auditorConsensusFailed);
    });

    test('a false "not reported" blocks the story', () {
      final fact = claim('604 adults received zelvorafine');
      for (final category in [
        ClaimCategory.caveatOrAbsence,
        ClaimCategory.plainDefinition,
      ]) {
        final findings = consensus(
          claims: [
            fact,
            claim('', category: category, supported: false),
          ],
        );
        expect(findings.single.rule, RuleId.auditorConsensusFailed);
        expect(
          consensus(
            claims: [
              fact,
              claim('', category: category),
            ],
          ),
          isEmpty,
        );
      }
    });

    test('an audit that checked nothing blocks the story', () {
      expect(consensus(claims: const []), isNotEmpty);
      expect(
        consensus(claims: [claim('', category: ClaimCategory.plainDefinition)]),
        isNotEmpty,
      );
    });

    test('any editorial doubt blocks the story', () {
      final doubts = [
        passingVerdict.copyWith(pass: false),
        passingVerdict.copyWith(noSpinOrOverstatement: false),
        passingVerdict.copyWith(primaryVsSecondaryHonest: false),
        passingVerdict.copyWith(harmsAndLimitsDisclosed: false),
        passingVerdict.copyWith(noMedicalAdvice: false),
        passingVerdict.copyWith(axiosVoxPlainClarity: false),
        passingVerdict.copyWith(blockingIssues: ['Overstates the result.']),
      ];
      for (final verdict in doubts) {
        expect(
          consensus(verdict: verdict).map((finding) => finding.rule),
          contains(RuleId.auditorConsensusFailed),
        );
      }
    });
  });

  group('evidence points', () {
    test('follow the published table', () {
      int points(
        EvidenceStage stage, {
        ApprovalPathway pathway = ApprovalPathway.none,
        bool randomized = true,
      }) => evidencePoints(stage, pathway: pathway, randomized: randomized);

      expect(
        points(
          EvidenceStage.regulatoryDecision,
          pathway: ApprovalPathway.regular,
        ),
        25,
      );
      expect(
        points(
          EvidenceStage.regulatoryDecision,
          pathway: ApprovalPathway.accelerated,
        ),
        21,
      );
      expect(points(EvidenceStage.regulatoryDecision), 22);
      expect(points(EvidenceStage.clinicalGuideline), 24);
      expect(points(EvidenceStage.safetyNotice), 23);
      expect(points(EvidenceStage.phase3Trial), 22);
      expect(points(EvidenceStage.systematicReview), 20);
      expect(points(EvidenceStage.phase2Trial), 16);
      expect(points(EvidenceStage.phase2Trial, randomized: false), 12);
    });
  });

  group('surrogate results', () {
    SourceRecord pfsTrial(String result) => record(text: result);
    final pfsHeadline = quietStory(
      headline: 'A new pill kept kidney cancer in check longer.',
    );
    const smallGain =
        'Median progression-free survival was 7.0 months with drug A and 5.5 '
        'months with drug B (hazard ratio, 0.82; P=0.03).';

    bool capped(
      StoryDraft draft,
      SourceRecord source, {
      EvidenceStage stage = EvidenceStage.phase3Trial,
      bool isSupportiveCare = false,
    }) => checkSurrogateHope(
      draft,
      source,
      stage: stage,
      isSupportiveCare: isSupportiveCare,
    ).any((finding) => finding.rule == RuleId.surrogateHopeCap);

    test('a small gain on a stand-in outcome is capped', () {
      expect(capped(pfsHeadline, pfsTrial(smallGain)), isTrue);
    });

    test('a large gain or a strong ratio is not capped', () {
      expect(
        capped(
          pfsHeadline,
          pfsTrial(
            'Median progression-free survival was 9.6 months and 5.4 months '
            '(hazard ratio, 0.82).',
          ),
        ),
        isFalse,
      );
      expect(
        capped(
          pfsHeadline,
          pfsTrial(
            'Median progression-free survival was 7.0 months and 5.5 months '
            '(hazard ratio, 0.60).',
          ),
        ),
        isFalse,
      );
    });

    test('missing numbers count as a small gain', () {
      expect(
        capped(
          pfsHeadline,
          pfsTrial('Progression-free survival was longer with drug A.'),
        ),
        isTrue,
      );
      expect(
        capped(
          quietStory(headline: 'Tumors shrank in more people on a new pill.'),
          pfsTrial('An objective response was seen in 48% and 29%.'),
        ),
        isTrue,
      );
    });

    test('exemptions follow the evidence', () {
      final source = pfsTrial(smallGain);
      for (final stage in [
        EvidenceStage.regulatoryDecision,
        EvidenceStage.clinicalGuideline,
        EvidenceStage.safetyNotice,
      ]) {
        expect(capped(pfsHeadline, source, stage: stage), isFalse);
      }
      expect(capped(pfsHeadline, source, isSupportiveCare: true), isFalse);
      expect(
        capped(
          pfsHeadline,
          pfsTrial('$smallGain Overall survival improved (P=0.01).'),
        ),
        isFalse,
      );
    });

    test('a headline about something else is not capped', () {
      expect(
        capped(
          quietStory(headline: 'A new pill eased nausea.'),
          pfsTrial(smallGain),
        ),
        isFalse,
      );
      expect(capped(lungStory(), lungTrial), isFalse);
    });

    test('earlier trial ratios, delayed growth, and multiline registry ratios', () {
      final earlierOpening = pfsTrial(
        'In an earlier trial, median progression-free survival was 11.9 months '
        'with quenlivatinib and 5.8 months with placebo (hazard ratio, 0.52). '
        'In this trial, median progression-free survival was 7.1 months versus '
        '6.0 months (hazard ratio, 0.87).',
      );
      expect(capped(pfsHeadline, earlierOpening), isTrue);
      expect(
        capped(
          quietStory(
            headline:
                'Quenlivatinib delayed the growth of advanced liver cancer in '
                'a large trial.',
          ),
          pfsTrial(
            'Median progression-free survival was 7.1 months versus 6.0 months '
            '(hazard ratio, 0.87).',
          ),
        ),
        isTrue,
      );
      expect(
        capped(
          pfsHeadline,
          pfsTrial(
            'Primary outcome, Progression-free Survival (PFS): Drug A, 8.3 '
            'months; Placebo, 5.9 months.\n'
            'Hazard Ratio for Progression-free Survival (PFS): 0.64 (95% CI, '
            '0.50 to 0.82).',
          ),
        ),
        isFalse,
      );
    });
  });

  group('the score gate', () {
    test('takes the lowest score on every axis', () {
      final combined = StoryScores.lowest([
        scores(25, 20, 22, 25),
        scores(22, 25, 24, 19),
        scores(24, 21, 21, 23),
      ]);
      expect(combined, scores(22, 20, 21, 19));
      expect(combined.composite, 82);
    });

    test('passes only when every bar is met', () {
      expect(checkScoreGate(scores(22, 20, 20, 18)), isEmpty);
      for (final low in [
        scores(19, 25, 25, 25),
        scores(25, 25, 19, 25),
        scores(25, 25, 25, 17),
        scores(20, 21, 20, 18),
      ]) {
        expect(
          checkScoreGate(low).single.rule,
          RuleId.autonomousScoreGate,
          reason: '$low',
        );
      }
    });

    test('an impossible score never passes', () {
      expect(checkScoreGate(scores(26, 25, 25, 25)), isNotEmpty);
      expect(checkScoreGate(scores(25, -1, 25, 25)), isNotEmpty);
    });

    test('phase 2 results can never publish on their own', () {
      for (final randomized in [true, false]) {
        final points = evidencePoints(
          EvidenceStage.phase2Trial,
          pathway: ApprovalPathway.none,
          randomized: randomized,
        );
        expect(checkScoreGate(scores(points, 25, 25, 25)), isNotEmpty);
      }
    });

    test('code scores come from the card itself', () {
      final code = codeScores(
        lungStory(),
        lungTrial,
        stage: EvidenceStage.phase3Trial,
        pathway: ApprovalPathway.none,
        randomized: true,
        isSupportiveCare: false,
      );
      expect(code.evidenceStage, 22);
      expect(code.patientRelevance, 25);
      expect(code.constructiveHope, 25);
      expect(code.clarity, greaterThanOrEqualTo(20));
      expect(
        codeScores(
          quietStory(headline: 'A new pill kept cancer in check longer.'),
          record(text: 'Progression-free survival was longer.'),
          stage: EvidenceStage.phase3Trial,
          pathway: ApprovalPathway.none,
          randomized: true,
          isSupportiveCare: false,
        ).constructiveHope,
        14,
      );
    });
  });
}
