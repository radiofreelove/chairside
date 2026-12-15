/// Steps 5 and 6: drafting, then every code check and the scores.
library;

import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';

import 'candidate_record.dart';
import 'envelope.dart';
import 'json_reading.dart';
import 'prompts.dart';
import 'triage.dart';

/// The most glossary entries kept from a draft.
const maxGlossaryEntries = 4;

/// Drafting requests: room for thinking plus a draft of about 600 words.
const draftMaxOutputTokens = 4096;

/// The schema the draft answer must follow. Length limits live in the
/// prompt and in code, because the API does not enforce string lengths.
Map<String, Object?> draftSchema() {
  Map<String, Object?> score() => {
    'type': 'integer',
    'minimum': 0,
    'maximum': maxSubscore,
  };
  return {
    'type': 'object',
    'properties': {
      'badge': {'type': 'string'},
      'headline': {'type': 'string'},
      'why_it_matters': {'type': 'string'},
      'layer_two_body': {'type': 'string'},
      'study_context': {'type': 'string'},
      'glossary': {
        'type': 'array',
        'items': {
          'type': 'object',
          'properties': {
            'term': {'type': 'string'},
            'definition': {'type': 'string'},
          },
          'required': ['term', 'definition'],
          'additionalProperties': false,
        },
      },
      'self_scores': {
        'type': 'object',
        'properties': {
          'evidence_stage': score(),
          'patient_relevance': score(),
          'clarity': score(),
          'constructive_hope': score(),
        },
        'required': [
          'evidence_stage',
          'patient_relevance',
          'clarity',
          'constructive_hope',
        ],
        'additionalProperties': false,
      },
    },
    'required': [
      'badge',
      'headline',
      'why_it_matters',
      'layer_two_body',
      'study_context',
      'glossary',
      'self_scores',
    ],
    'additionalProperties': false,
  };
}

/// The model's draft, read strictly.
final class DraftOutput {
  const DraftOutput({
    required this.badge,
    required this.headline,
    required this.whyItMatters,
    required this.layerTwoBody,
    required this.studyContext,
    required this.glossary,
    required this.selfScores,
  });

  factory DraftOutput.parse(String text) {
    final json = decodeObject(text);
    final scores = readObject(json, 'self_scores');
    final glossary = <GlossaryEntry>[];
    for (final entry in readObjects(json, 'glossary')) {
      if (glossary.length == maxGlossaryEntries) break;
      glossary.add(
        GlossaryEntry(
          term: readText(entry, 'term'),
          definition: readText(entry, 'definition'),
        ),
      );
    }
    return DraftOutput(
      badge: readText(json, 'badge'),
      headline: readText(json, 'headline'),
      whyItMatters: readText(json, 'why_it_matters'),
      layerTwoBody: readText(json, 'layer_two_body'),
      studyContext: readText(json, 'study_context'),
      glossary: glossary,
      selfScores: Subscores(
        evidenceStage: readInt(scores, 'evidence_stage', 0, maxSubscore),
        patientRelevance: readInt(scores, 'patient_relevance', 0, maxSubscore),
        clarity: readInt(scores, 'clarity', 0, maxSubscore),
        constructiveHope: readInt(scores, 'constructive_hope', 0, maxSubscore),
      ),
    );
  }

  final String badge;
  final String headline;
  final String whyItMatters;
  final String layerTwoBody;
  final String studyContext;
  final List<GlossaryEntry> glossary;
  final Subscores selfScores;

  /// The draft with its source URL set by code, never by the model.
  Draft toDraft(String sourceUrl) => Draft(
    badge: badge,
    headline: headline,
    whyItMatters: whyItMatters,
    layerTwoBody: layerTwoBody,
    studyContext: studyContext,
    primarySourceUrl: sourceUrl,
    glossary: glossary,
  );
}

/// A draft with every code check and score, ready for the desk.
final class AssessedDraft {
  const AssessedDraft({
    required this.record,
    required this.triage,
    required this.draft,
    required this.findings,
    required this.codeScores,
    required this.modelScores,
    required this.finalScores,
    required this.gate,
  });

  final CandidateRecord record;
  final TriageDecision triage;
  final Draft draft;
  final List<Finding> findings;
  final Subscores codeScores;
  final Subscores modelScores;
  final Subscores finalScores;
  final GateResult gate;
}

/// Runs every rule on a model draft and scores it.
AssessedDraft assessDraft(
  DraftOutput output,
  CandidateRecord record,
  TriageDecision triage,
) {
  final source = record.sourceRecord;
  final draft = output.toDraft(record.url);
  final findings = validateDraft(draft, source);
  final facts = analyzeStory(
    draft: draft.text,
    source: source.groundingText,
    stage: triage.evidenceStage,
    pathway: triage.approvalPathway,
    jurisdiction: triage.jurisdiction,
    isSupportiveCare: triage.isSupportiveCare,
  );
  final code = codeSubscores(facts, draft.text);
  final combined = code.lowerOf(output.selfScores);
  return AssessedDraft(
    record: record,
    triage: triage,
    draft: draft,
    findings: findings,
    codeScores: code,
    modelScores: output.selfScores,
    finalScores: combined,
    gate: checkGate(combined, findingCount: findings.length),
  );
}

/// The editor's request for a new draft, when there is one. It comes from
/// the editor, not the source, but is escaped like everything else, and the
/// draft is checked against the source as always.
String _editorNote(CandidateRecord record) => switch (record.editorNote) {
  final String note when note.trim().isNotEmpty =>
    '\n\nThe editor read an earlier draft of this source and asked for '
        'these changes. Follow them where the source supports them; never '
        'add anything the source does not say.\n'
        '<editor_note>\n${escapeXml(note.trim())}\n</editor_note>',
  _ => '',
};

/// The batch request for one draft.
GenerateRequest draftRequest(
  PromptFile prompt,
  CandidateRecord record,
  TriageDecision triage,
) => GenerateRequest(
  systemInstruction: prompt.text,
  prompt:
      'Write a draft story from this source.\n\n'
      '${candidateEnvelope(record)}\n\n'
      '<triage>\n'
      'evidence_stage: ${triage.evidenceStage.wire}\n'
      'approval_pathway: ${triage.approvalPathway.wire}\n'
      'jurisdiction: ${triage.jurisdiction.wire}\n'
      'cancer_tag: ${triage.cancerTag.wire}\n'
      'is_supportive_care: ${triage.isSupportiveCare}\n'
      '</triage>'
      '${_editorNote(record)}',
  maxOutputTokens: draftMaxOutputTokens,
  responseJsonSchema: prompt.schema,
  thinkingLevel: ThinkingLevel.low,
);
