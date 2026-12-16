/// Step 4: triage.
library;

import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:chairside_model/chairside_model.dart';

import '../desk_enums.dart';
import 'candidate_record.dart';
import 'envelope.dart';
import 'json_reading.dart';
import 'prompts.dart';

/// The schema the triage answer must follow.
Map<String, Object?> triageSchema() => {
  'type': 'object',
  'properties': {
    'is_patient_news': {'type': 'boolean'},
    'reason': {'type': 'string'},
    'evidence_stage': {
      'type': 'string',
      'enum': [for (final v in EvidenceStage.values) v.wire],
    },
    'approval_pathway': {
      'type': 'string',
      'enum': [for (final v in ApprovalPathway.values) v.wire],
    },
    'jurisdiction': {
      'type': 'string',
      'enum': [for (final v in Jurisdiction.values) v.wire],
    },
    'cancer_tag': {
      'type': 'string',
      'enum': [for (final v in CancerTag.values) v.wire],
    },
    'is_supportive_care': {'type': 'boolean'},
  },
  'required': [
    'is_patient_news',
    'reason',
    'evidence_stage',
    'approval_pathway',
    'jurisdiction',
    'cancer_tag',
    'is_supportive_care',
  ],
  'additionalProperties': false,
};

/// Triage requests: the cheapest model, near-off thinking.
const triageMaxOutputTokens = 512;

/// The model's triage answer, after code checks.
final class TriageDecision {
  const TriageDecision({
    required this.isPatientNews,
    required this.reason,
    required this.evidenceStage,
    required this.approvalPathway,
    required this.jurisdiction,
    required this.cancerTag,
    required this.isSupportiveCare,
  });

  /// Reads the model's JSON. Throws [FormatException] on anything off.
  factory TriageDecision.parse(String text) {
    final json = decodeObject(text);
    final reason = readText(json, 'reason');
    return TriageDecision(
      isPatientNews: readBool(json, 'is_patient_news'),
      reason: reason.length > 400 ? '${reason.substring(0, 397)}...' : reason,
      evidenceStage: readEnum(json, 'evidence_stage', EvidenceStage.fromWire),
      approvalPathway: readEnum(
        json,
        'approval_pathway',
        ApprovalPathway.fromWire,
      ),
      jurisdiction: readEnum(json, 'jurisdiction', Jurisdiction.fromWire),
      cancerTag: readEnum(json, 'cancer_tag', CancerTag.fromWire),
      isSupportiveCare: readBool(json, 'is_supportive_care'),
    );
  }

  final bool isPatientNews;
  final String reason;
  final EvidenceStage evidenceStage;
  final ApprovalPathway approvalPathway;
  final Jurisdiction jurisdiction;
  final CancerTag cancerTag;
  final bool isSupportiveCare;

  TriageDecision withJurisdiction(Jurisdiction value) => TriageDecision(
    isPatientNews: isPatientNews,
    reason: reason,
    evidenceStage: evidenceStage,
    approvalPathway: approvalPathway,
    jurisdiction: value,
    cancerTag: cancerTag,
    isSupportiveCare: isSupportiveCare,
  );

  Map<String, Object?> toJson() => {
    'is_patient_news': isPatientNews,
    'reason': reason,
    'evidence_stage': evidenceStage.wire,
    'approval_pathway': approvalPathway.wire,
    'jurisdiction': jurisdiction.wire,
    'cancer_tag': cancerTag.wire,
    'is_supportive_care': isSupportiveCare,
  };
}

final _phase3 = RegExp(
  r'\bphase[\s-]*(?:3|iii)[abc]?\b|\bphase[\s-]*(?:2|ii)[abc]?\s*/\s*(?:3|iii)\b',
  caseSensitive: false,
);
final _phase2 = RegExp(
  r'\bphase[\s-]*(?:2|ii)[abc]?\b|\bphase[\s-]*(?:1|i)[abc]?\s*/\s*(?:2|ii)\b',
  caseSensitive: false,
);
final _review = RegExp(
  r'\bsystematic(?:ally)? review|\bmeta-?analys[ie]s\b|\bcochrane\b|'
  r'\bpooled analys[ie]s\b|\bumbrella review\b',
  caseSensitive: false,
);

final _anyPhase = RegExp(
  r'\bphase[\s-]*(?:0|1|2|3|4|iv|iii|ii|i)[abc]?\b',
  caseSensitive: false,
);
final _randomizedTrial = RegExp(
  r'\brandom(?:ized|ised|ly|ization|isation)\b',
  caseSensitive: false,
);
final _negatedRandomization = RegExp(
  r'\b(?:(?:non|pseudo|quasi)[\s-]*random(?:ized|ised)|'
  r'not\s+(?:a\s+)?random(?:ized|ised|ly)|'
  r'unrandom(?:ized|ised)|single[\s-]*arm)\b',
  caseSensitive: false,
);

bool _isUnphasedRandomizedTrial(String text) =>
    !_anyPhase.hasMatch(text) &&
    _randomizedTrial.hasMatch(text) &&
    !_negatedRandomization.hasMatch(text);

/// Checks a triage answer against facts code can see. Returns the reasons
/// it cannot be accepted; empty when it can.
///
/// When `decision.isPatientNews` is false, the candidate retires as
/// `not_news` and never reaches drafting or publishing, so its stage tags
/// are not checked. A source with a fixed jurisdiction is handled by
/// [settleTriage], not here.
List<String> triageProblems(TriageDecision decision, CandidateRecord record) {
  if (!decision.isPatientNews) return const [];
  final text = [
    record.title,
    record.publicText,
    record.publisher ?? '',
    record.registryMetadata ?? '',
  ].join('\n');
  final unphasedRandomized = _isUnphasedRandomizedTrial(text);
  return [
    if ((decision.evidenceStage == EvidenceStage.regulatoryDecision ||
            decision.evidenceStage == EvidenceStage.safetyNotice) &&
        (record.lane == SourceLane.literature ||
            record.lane == SourceLane.trialRegistry))
      '${decision.evidenceStage.wire} from a ${record.lane.wire} source',
    if (decision.approvalPathway != ApprovalPathway.none &&
        decision.evidenceStage != EvidenceStage.regulatoryDecision)
      'an approval pathway on a ${decision.evidenceStage.wire}',
    if (decision.evidenceStage == EvidenceStage.phase3Trial &&
        !_phase3.hasMatch(text) &&
        !unphasedRandomized)
      'phase3_trial but the source never says phase 3',
    if (decision.evidenceStage == EvidenceStage.phase2Trial &&
        !_phase2.hasMatch(text) &&
        !unphasedRandomized)
      'phase2_trial but the source never says phase 2',
    if (decision.evidenceStage == EvidenceStage.systematicReview &&
        !_review.hasMatch(text))
      'systematic_review but the source never says review or meta-analysis',
    if (decision.cancerTag == CancerTag.supportiveCare &&
        !decision.isSupportiveCare)
      'tagged Supportive Care but is_supportive_care is false',
  ];
}

/// Applies what the source fixes: a regulator's jurisdiction.
TriageDecision settleTriage(TriageDecision decision, CandidateRecord record) {
  final fixed = record.sourceJurisdiction;
  return fixed == null || fixed == decision.jurisdiction
      ? decision
      : decision.withJurisdiction(fixed);
}

/// The batch request for one candidate.
GenerateRequest triageRequest(PromptFile prompt, CandidateRecord record) =>
    GenerateRequest(
      systemInstruction: prompt.text,
      prompt:
          'Sort this item.\n\n${candidateEnvelope(record)}\n\n'
          'Source lane: ${record.lane.wire}. License tier: '
          '${record.licenseTier.wire}.',
      maxOutputTokens: triageMaxOutputTokens,
      responseJsonSchema: prompt.schema,
      thinkingLevel: ThinkingLevel.minimal,
    );

/// Whether a triage outcome means the candidate should be drafted.
bool shouldDraft(TriageDecision decision) => decision.isPatientNews;

/// The candidate status a triage outcome leads to.
CandidateStatus statusAfterTriage(TriageDecision decision) =>
    decision.isPatientNews
    ? CandidateStatus.awaitingDraft
    : CandidateStatus.notNews;
