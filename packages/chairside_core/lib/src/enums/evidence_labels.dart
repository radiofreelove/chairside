import 'package:meta/meta.dart';

import 'wire_enums.dart';

/// The plain words for an evidence stage, naming the regulator when there is
/// one.
///
/// Code writes this label, never the drafting model, so the strength of the
/// evidence on a card cannot be talked up.
String evidenceStageLabel(
  EvidenceStage stage, {
  required Jurisdiction jurisdiction,
  required ApprovalPathway pathway,
}) => switch (stage) {
  EvidenceStage.regulatoryDecision => switch (jurisdiction) {
    Jurisdiction.us => switch (pathway) {
      ApprovalPathway.regular => 'FDA approval',
      ApprovalPathway.accelerated => 'FDA accelerated approval',
      ApprovalPathway.none => 'FDA decision',
    },
    Jurisdiction.eu => switch (pathway) {
      ApprovalPathway.regular => 'EMA approval',
      ApprovalPathway.accelerated => 'EMA conditional approval',
      ApprovalPathway.none => 'EMA decision',
    },
    Jurisdiction.uk => switch (pathway) {
      ApprovalPathway.regular => 'MHRA approval',
      ApprovalPathway.accelerated => 'MHRA conditional approval',
      ApprovalPathway.none => 'MHRA decision',
    },
    Jurisdiction.canada => switch (pathway) {
      ApprovalPathway.regular => 'Health Canada approval',
      ApprovalPathway.accelerated => 'Health Canada conditional approval',
      ApprovalPathway.none => 'Health Canada decision',
    },
    Jurisdiction.international => switch (pathway) {
      ApprovalPathway.regular => 'Regulator approval',
      ApprovalPathway.accelerated => 'Conditional approval',
      ApprovalPathway.none => 'Regulator decision',
    },
  },
  EvidenceStage.clinicalGuideline => 'Clinical guideline',
  EvidenceStage.phase3Trial => 'Phase 3 trial',
  EvidenceStage.phase2Trial => 'Phase 2 trial',
  EvidenceStage.systematicReview => 'Systematic review',
  EvidenceStage.safetyNotice => switch (jurisdiction) {
    Jurisdiction.us => 'FDA safety notice',
    Jurisdiction.eu => 'EMA safety notice',
    Jurisdiction.uk => 'MHRA safety notice',
    Jurisdiction.canada => 'Health Canada safety notice',
    Jurisdiction.international => 'Safety notice',
  },
};

/// Joins an evidence label and a topic into the badge at the top of a card.
String composeBadge(String stageLabel, String topic) => '$stageLabel · $topic';

/// How settled a finding is, as a short label and a number of steps.
///
/// Readers see the steps as a plain shape and hear the label, so the meaning
/// never depends on color.
@immutable
final class EvidenceCertainty {
  const EvidenceCertainty._(this.steps, this.label);

  /// The number of steps in the full scale.
  static const maxSteps = 4;

  /// How many steps are filled, from 1 to [maxSteps].
  final int steps;

  /// The meaning of the step in plain words.
  final String label;
}

/// How settled the evidence is for [stage] and [pathway].
EvidenceCertainty evidenceCertainty(
  EvidenceStage stage, {
  required ApprovalPathway pathway,
}) => switch (stage) {
  EvidenceStage.regulatoryDecision => switch (pathway) {
    ApprovalPathway.regular => _settled,
    ApprovalPathway.accelerated => _promising,
    ApprovalPathway.none => _strong,
  },
  EvidenceStage.clinicalGuideline => _settled,
  EvidenceStage.phase3Trial ||
  EvidenceStage.systematicReview ||
  EvidenceStage.safetyNotice => _strong,
  EvidenceStage.phase2Trial => _early,
};

const _early = EvidenceCertainty._(1, 'Early evidence');
const _promising = EvidenceCertainty._(2, 'Promising, more proof needed');
const _strong = EvidenceCertainty._(3, 'Strong evidence');
const _settled = EvidenceCertainty._(4, 'Well-established evidence');
