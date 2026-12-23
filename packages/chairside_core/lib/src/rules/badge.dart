import '../enums/evidence_labels.dart';
import '../enums/wire_enums.dart';
import 'source_record.dart';
import 'text.dart';

final _combinedPhase = RegExp(
  r'\bphase\s*(?:2|II)\s*[/-]\s*(?:3|III)\b',
  caseSensitive: false,
);
final _phase3 = RegExp(r'\bphase\s*(?:3|III)[ab]?\b', caseSensitive: false);
final _phase2 = RegExp(r'\bphase\s*(?:2|II)[ab]?\b', caseSensitive: false);
final _randomized = RegExp(
  r'(?<!non-?)(?<!not )\brandomi[sz](?:ed|ation)\b|\brandomly\b|\bat random\b',
  caseSensitive: false,
);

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

/// Whether people were assigned at random, going by the source's own words, its
/// index labels, or the trial registry.
bool isRandomizedStudy(SourceRecord source) =>
    _randomized.hasMatch(normalizeClinicalText(source.groundingText)) ||
    source.publicationTypes.any(_randomized.hasMatch) ||
    (source.registry?.isRandomized ?? false);

String _laterTrial(SourceRecord source) {
  final text = normalizeClinicalText(source.groundingText);
  if (_combinedPhase.hasMatch(text)) return 'Phase 2/3 trial';
  if (_phase3.hasMatch(text)) return 'Phase 3 trial';
  return isRandomizedStudy(source) ? 'Randomized trial' : 'Clinical trial';
}

String _earlierTrial(SourceRecord source) =>
    _phase2.hasMatch(normalizeClinicalText(source.groundingText))
    ? 'Phase 2 trial'
    : 'Early trial';
