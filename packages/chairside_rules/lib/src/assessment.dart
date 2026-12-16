/// One assessment of a story's text against its source: every draft rule,
/// the code scores, the model's scores where there are any, and the gate.
///
/// The pipeline stores this with each new draft, the Editor recomputes it
/// as the editor types, and the publish job computes it again before it
/// signs. All three call [assessStory], so they cannot disagree.
library;

import 'package:chairside_model/chairside_model.dart';

import 'draft.dart';
import 'findings.dart';
import 'scoring.dart';
import 'text.dart';

/// The source record for a stored candidate: its URL and title, its public
/// text cut to [maxPublicTextCharacters], and the labeled ClinicalTrials.gov
/// registry metadata when there is any. This is the text a model was given
/// and the text grounding checks against.
SourceRecord sourceRecordFor({
  required String url,
  required String title,
  required String publicText,
  String? registryMetadata,
}) => SourceRecord(
  url: url,
  title: title,
  text: [
    capText(publicText),
    if (registryMetadata case final metadata?)
      'ClinicalTrials.gov registry record:\n$metadata',
  ].join('\n\n'),
);

/// Every check on one story's text.
final class StoryAssessment {
  const StoryAssessment({
    required this.findings,
    required this.codeScores,
    required this.finalScores,
    required this.gate,
    this.modelScores,
  });

  /// Every broken rule. Each one blocks.
  final List<Finding> findings;

  /// The scores code gives the text.
  final Subscores codeScores;

  /// The model's own scores for the text it wrote. Null when the scores
  /// come from code alone.
  final Subscores? modelScores;

  /// The lower of the code and model scores for each subscore: a model can
  /// lower a score but never raise one.
  final Subscores finalScores;

  final GateResult gate;

  bool get passes => gate.passes;

  /// The check results the desk stores beside a draft's text, in the shape
  /// `public.edit_draft` and `public.correct_story` read.
  Map<String, Object?> toCheckJson() => {
    'findings': [for (final finding in findings) findingToJson(finding)],
    'code_scores': codeScores.toJson(),
    'final_scores': finalScores.toJson(),
    'composite': finalScores.composite,
    'gate_passes': gate.passes,
    'gate_reasons': gate.reasons,
  };
}

/// Reads a stored glossary: a list of `{term, definition}` objects.
///
/// Throws [FormatException] when an entry is not that shape.
List<GlossaryEntry> glossaryFromJson(Object? json) {
  if (json is! List) throw const FormatException('The glossary is not a list');
  return [
    for (final entry in json)
      switch (entry) {
        {'term': final String term, 'definition': final String definition} =>
          GlossaryEntry(term: term, definition: definition),
        _ => throw const FormatException(
          'A glossary entry needs a term and a definition',
        ),
      },
  ];
}

/// Reads stored subscores, as [Subscores.toJson] wrote them.
///
/// Throws [FormatException] when a score is missing or out of range.
Subscores subscoresFromJson(Object? json) {
  int score(String key) {
    final value = json is Map ? json[key] : null;
    if (value is int && value >= 0 && value <= maxSubscore) return value;
    throw FormatException('The stored score $key is missing or invalid');
  }

  return Subscores(
    evidenceStage: score('evidence_stage_score'),
    patientRelevance: score('patient_relevance_score'),
    clarity: score('clarity_score'),
    constructiveHope: score('constructive_hope_score'),
  );
}

/// A finding as the desk stores it.
Map<String, Object?> findingToJson(Finding finding) => {
  'rule': finding.rule.id,
  'field': finding.field,
  'message': finding.message,
  'excerpt': ?finding.excerpt,
};

/// Runs every draft rule on [draft] against [source], scores it, takes the
/// lower of the code and [modelScores] where there are model scores, and
/// applies the gate.
StoryAssessment assessStory({
  required Draft draft,
  required SourceRecord source,
  required EvidenceStage stage,
  required ApprovalPathway pathway,
  required Jurisdiction jurisdiction,
  required bool isSupportiveCare,
  Subscores? modelScores,
}) {
  final findings = validateDraft(draft, source);
  final facts = analyzeStory(
    draft: draft.text,
    source: source.groundingText,
    stage: stage,
    pathway: pathway,
    jurisdiction: jurisdiction,
    isSupportiveCare: isSupportiveCare,
  );
  final code = codeSubscores(facts, draft.text);
  final combined = modelScores == null ? code : code.lowerOf(modelScores);
  return StoryAssessment(
    findings: findings,
    codeScores: code,
    modelScores: modelScores,
    finalScores: combined,
    gate: checkGate(combined, findingCount: findings.length),
  );
}
