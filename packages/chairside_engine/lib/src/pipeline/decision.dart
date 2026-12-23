import 'package:chairside_core/chairside_core.dart';
import 'package:meta/meta.dart';

import '../ai/answers.dart';
import '../storage/study.dart';

/// A gate turned a study down.
final class TurnedDown implements Exception {
  /// Creates an exception. The [reason] is a short code without any text from
  /// the source.
  const TurnedDown(this.status, this.reason, {this.rules = const {}});

  /// Turns a study down because of [findings].
  factory TurnedDown.by(List<Finding> findings, StudyStatus status) {
    final rules = {for (final finding in findings) finding.rule};
    return TurnedDown(status, namesOf(rules), rules: rules);
  }

  /// Where the study ends up.
  final StudyStatus status;

  /// Why.
  final String reason;

  /// The rules that it broke.
  final Set<RuleId> rules;

  @override
  String toString() => '${status.wire}: $reason';
}

/// The names of [rules], for the private record.
String namesOf(Iterable<RuleId> rules) =>
    [for (final rule in rules) rule.name].join(', ');

/// What kind of news a study is.
///
/// The triage model makes the proposal. Code confirms each part of it.
@immutable
final class EditorialDecision {
  /// Creates a decision.
  const EditorialDecision({
    required this.stage,
    required this.pathway,
    required this.jurisdiction,
    required this.tag,
    required this.isSupportiveCare,
    required this.randomized,
  });

  /// The kind of evidence.
  final EvidenceStage stage;

  /// The approval route.
  final ApprovalPathway pathway;

  /// Where it applies.
  final Jurisdiction jurisdiction;

  /// The topic.
  final CancerTag tag;

  /// Whether it is about comfort or daily life.
  final bool isSupportiveCare;

  /// Whether chance decided who got which treatment.
  final bool randomized;

  /// The evidence score that code gives.
  int get points =>
      evidencePoints(stage, pathway: pathway, randomized: randomized);
}

/// Confirms the [answer] of the triage model about [source].
///
/// Throws a [TurnedDown] when the study is not news for patients, when the
/// record does not show the claimed kind of evidence, or when that kind can
/// never reach the bar for publication.
EditorialDecision settleDecision(TriageAnswer answer, SourceRecord source) {
  if (!answer.isPatientNews) {
    throw const TurnedDown(StudyStatus.notNews, 'triage');
  }
  final stage = answer.evidenceStage;
  final isConfirmed = switch (stage) {
    EvidenceStage.regulatoryDecision ||
    EvidenceStage.safetyNotice => source.isRegulator,
    _ when source.isRegulator => false,
    EvidenceStage.phase3Trial =>
      isRandomizedStudy(source) &&
          isLaterTrial(source) &&
          !isSystematicReview(source),
    EvidenceStage.clinicalGuideline => isGuideline(source),
    EvidenceStage.systematicReview => isSystematicReview(source),
    EvidenceStage.phase2Trial => true,
  };
  if (!isConfirmed) {
    throw const TurnedDown(StudyStatus.rejected, 'stage_not_confirmed');
  }
  final decision = EditorialDecision(
    stage: stage,
    pathway: stage == EvidenceStage.regulatoryDecision
        ? _pathwayIn(source, answer.approvalPathway)
        : ApprovalPathway.none,
    jurisdiction:
        source.regulator ??
        (stage == EvidenceStage.clinicalGuideline
            ? answer.jurisdiction
            : Jurisdiction.international),
    tag: answer.cancerTag,
    isSupportiveCare:
        answer.isSupportiveCare || answer.cancerTag == CancerTag.supportiveCare,
    randomized: isRandomizedStudy(source),
  );
  if (decision.points < minEvidenceScore) {
    throw const TurnedDown(
      StudyStatus.rejected,
      'evidence_below_$minEvidenceScore',
    );
  }
  return decision;
}

/// The approval route in the regulator's own words.
///
/// A route that rests on early results must never look like a full approval, so
/// those words count even when the model missed them.
ApprovalPathway _pathwayIn(SourceRecord source, ApprovalPathway claimed) {
  final text = source.groundingText;
  final isEarly = _earlyApproval.hasMatch(text);
  final isFull = _fullApproval.hasMatch(text);
  if (isEarly && isFull) return claimed;
  if (isEarly) return ApprovalPathway.accelerated;
  return isFull ? ApprovalPathway.regular : ApprovalPathway.none;
}

final _earlyApproval = RegExp(
  r'\baccelerated approval\b'
  r'|\bconditional (?:marketing )?(?:authori[sz]ation|approval)\b'
  r'|\bnotice of compliance with conditions\b',
  caseSensitive: false,
);
final _fullApproval = RegExp(
  r'\b(?:regular|traditional|full) approval\b'
  r'|\bstandard marketing authori[sz]ation\b',
  caseSensitive: false,
);
