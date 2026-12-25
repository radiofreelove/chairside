import '../enums/evidence_labels.dart';
import '../enums/wire_enums.dart';
import 'source_record.dart';
import 'trial_design.dart';

/// The badge for a story, using only what its own source states.
///
/// The drafting model supplies the [topic] and nothing else. A trial is called
/// phase 3 only when the source or the registry says so, because many large
/// trials of supportive care have no phase.
String badgeFor(
  SourceRecord source, {
  required EvidenceStage stage,
  required Jurisdiction jurisdiction,
  required ApprovalPathway pathway,
  required String topic,
}) {
  final label = switch (stage) {
    EvidenceStage.phase3Trial => _laterTrial(source),
    EvidenceStage.phase2Trial => _earlierTrial(source),
    _ => evidenceStageLabel(
      stage,
      jurisdiction: jurisdiction,
      pathway: pathway,
    ),
  };
  return composeBadge(label, topic);
}

String _laterTrial(SourceRecord source) {
  final interim = isInterimAnalysis(source);
  if (isCombinedPhase(source)) {
    return interim ? 'Phase 2/3 interim analysis' : 'Phase 2/3 trial';
  }
  if (trialPhases(source).contains(3)) {
    return interim ? 'Phase 3 interim analysis' : 'Phase 3 trial';
  }
  return isRandomizedStudy(source) ? 'Randomized trial' : 'Clinical trial';
}

String _earlierTrial(SourceRecord source) {
  final phases = trialPhases(source);
  return phases.contains(2) && !phases.contains(1)
      ? 'Phase 2 trial'
      : 'Early trial';
}
