import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  test('cancer tags keep their frozen wire values and display order', () {
    expect(CancerTag.values.map((tag) => tag.wire), [
      'Breast',
      'Lung',
      'Colorectal & GI',
      'Blood & Marrow',
      'Prostate',
      'Gynecologic',
      'Melanoma',
      'Kidney & Bladder',
      'Brain & CNS',
      'Head & Neck',
      'Sarcoma',
      'Other & Multi-Cancer',
      'Supportive Care',
    ]);
  });

  test('the other wire enums keep their frozen values', () {
    expect(EvidenceStage.values.map((v) => v.wire), [
      'regulatory_decision',
      'clinical_guideline',
      'phase3_trial',
      'phase2_trial',
      'systematic_review',
      'safety_notice',
    ]);
    expect(Jurisdiction.values.map((v) => v.wire), [
      'us',
      'eu',
      'uk',
      'canada',
      'international',
    ]);
    expect(ApprovalPathway.values.map((v) => v.wire), [
      'regular',
      'accelerated',
      'none',
    ]);
    expect(RetractionStatus.values.map((v) => v.wire), [
      'clear',
      'flagged',
      'retracted',
      'withdrawn',
    ]);
  });

  test('source authority is listed in precedence order', () {
    expect(SourceAuthority.values.map((v) => v.wire), [
      'us_fda',
      'peer_reviewed_journal',
      'nci_society',
      'secondary',
    ]);
    expect(SourceAuthority.usFda.outranks(SourceAuthority.secondary), isTrue);
    expect(SourceAuthority.secondary.outranks(SourceAuthority.usFda), isFalse);
    expect(SourceAuthority.usFda.outranks(SourceAuthority.usFda), isFalse);
  });

  test('every value parses back from its wire form, and case matters', () {
    for (final tag in CancerTag.values) {
      expect(CancerTag.tryParse(tag.wire), tag);
    }
    for (final stage in EvidenceStage.values) {
      expect(EvidenceStage.tryParse(stage.wire), stage);
    }
    for (final place in Jurisdiction.values) {
      expect(Jurisdiction.tryParse(place.wire), place);
    }
    for (final path in ApprovalPathway.values) {
      expect(ApprovalPathway.tryParse(path.wire), path);
    }
    for (final status in RetractionStatus.values) {
      expect(RetractionStatus.tryParse(status.wire), status);
    }
    for (final authority in SourceAuthority.values) {
      expect(SourceAuthority.tryParse(authority.wire), authority);
    }
    expect(CancerTag.tryParse('breast'), isNull);
    expect(EvidenceStage.tryParse('phase1_trial'), isNull);
    expect(Jurisdiction.tryParse('US'), isNull);
    expect(ApprovalPathway.tryParse(''), isNull);
  });

  group('badges', () {
    String label(
      EvidenceStage stage, {
      Jurisdiction place = Jurisdiction.international,
      ApprovalPathway pathway = ApprovalPathway.none,
    }) => evidenceStageLabel(stage, jurisdiction: place, pathway: pathway);

    test('name the regulator and the pathway for approvals', () {
      expect(
        label(
          EvidenceStage.regulatoryDecision,
          place: Jurisdiction.us,
          pathway: ApprovalPathway.regular,
        ),
        'FDA approval',
      );
      expect(
        label(
          EvidenceStage.regulatoryDecision,
          place: Jurisdiction.us,
          pathway: ApprovalPathway.accelerated,
        ),
        'FDA accelerated approval',
      );
      expect(
        label(EvidenceStage.regulatoryDecision, place: Jurisdiction.us),
        'FDA decision',
      );
      expect(
        label(EvidenceStage.regulatoryDecision, place: Jurisdiction.eu),
        'EMA decision',
      );
      expect(
        label(EvidenceStage.regulatoryDecision, place: Jurisdiction.uk),
        'MHRA decision',
      );
      expect(
        label(EvidenceStage.regulatoryDecision, place: Jurisdiction.canada),
        'Health Canada decision',
      );
      expect(label(EvidenceStage.regulatoryDecision), 'Regulator decision');
      expect(
        label(
          EvidenceStage.regulatoryDecision,
          place: Jurisdiction.eu,
          pathway: ApprovalPathway.accelerated,
        ),
        'EMA conditional approval',
      );
      expect(
        label(
          EvidenceStage.regulatoryDecision,
          place: Jurisdiction.uk,
          pathway: ApprovalPathway.accelerated,
        ),
        'MHRA conditional approval',
      );
      expect(
        label(
          EvidenceStage.regulatoryDecision,
          place: Jurisdiction.canada,
          pathway: ApprovalPathway.accelerated,
        ),
        'Health Canada conditional approval',
      );
      expect(
        label(
          EvidenceStage.regulatoryDecision,
          pathway: ApprovalPathway.accelerated,
        ),
        'Conditional approval',
      );
      expect(
        label(
          EvidenceStage.regulatoryDecision,
          place: Jurisdiction.eu,
          pathway: ApprovalPathway.regular,
        ),
        'EMA approval',
      );
      expect(
        label(
          EvidenceStage.regulatoryDecision,
          place: Jurisdiction.uk,
          pathway: ApprovalPathway.regular,
        ),
        'MHRA approval',
      );
      expect(
        label(
          EvidenceStage.regulatoryDecision,
          place: Jurisdiction.canada,
          pathway: ApprovalPathway.regular,
        ),
        'Health Canada approval',
      );
      expect(
        label(
          EvidenceStage.regulatoryDecision,
          pathway: ApprovalPathway.regular,
        ),
        'Regulator approval',
      );
    });

    test('name the study type for research', () {
      expect(label(EvidenceStage.phase3Trial), 'Phase 3 trial');
      expect(label(EvidenceStage.phase2Trial), 'Phase 2 trial');
      expect(label(EvidenceStage.systematicReview), 'Systematic review');
      expect(label(EvidenceStage.clinicalGuideline), 'Clinical guideline');
      expect(
        label(EvidenceStage.safetyNotice, place: Jurisdiction.us),
        'FDA safety notice',
      );
      expect(label(EvidenceStage.safetyNotice), 'Safety notice');
    });

    test('join the label and the topic with a middle dot', () {
      expect(
        composeBadge('Phase 3 trial', 'Nausea prevention'),
        'Phase 3 trial · Nausea prevention',
      );
    });
  });

  test('evidence certainty steps rise with the strength of the evidence', () {
    EvidenceCertainty of(EvidenceStage stage, ApprovalPathway pathway) =>
        evidenceCertainty(stage, pathway: pathway);
    final early = of(EvidenceStage.phase2Trial, ApprovalPathway.none);
    final accelerated = of(
      EvidenceStage.regulatoryDecision,
      ApprovalPathway.accelerated,
    );
    final large = of(EvidenceStage.phase3Trial, ApprovalPathway.none);
    final regular = of(
      EvidenceStage.regulatoryDecision,
      ApprovalPathway.regular,
    );
    expect(early.steps, 1);
    expect(accelerated.steps, 2);
    expect(large.steps, 3);
    expect(regular.steps, 4);
    for (final stage in EvidenceStage.values) {
      for (final pathway in ApprovalPathway.values) {
        final certainty = of(stage, pathway);
        expect(
          certainty.steps,
          inInclusiveRange(1, EvidenceCertainty.maxSteps),
        );
        expect(certainty.label, isNotEmpty);
      }
    }
  });
}
