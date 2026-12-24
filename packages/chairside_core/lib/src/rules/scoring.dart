import 'dart:math' as math;

import 'package:meta/meta.dart';

import '../enums/wire_enums.dart';
import 'endpoints.dart';
import 'findings.dart';
import 'limits.dart';
import 'numbers.dart';
import 'quantities.dart';
import 'quotes.dart';
import 'source_record.dart';
import 'story_draft.dart';
import 'survival.dart';

/// The best score on each axis.
const maxAxisScore = 25;

/// The lowest total that may publish without a person.
const minCompositeScore = 80;

/// The lowest evidence score that may publish without a person.
const minEvidenceScore = 20;

/// The lowest hope score that may publish without a person.
const minHopeScore = 18;

/// The lowest clarity score that may publish without a person.
const minClarityScore = 20;

/// The hope score when a stand-in outcome improved only a little.
const surrogateHopeScore = 14;

/// Four scores from 0 to 25.
@immutable
final class StoryScores {
  /// Creates a set of scores.
  const StoryScores({
    required this.evidenceStage,
    required this.patientRelevance,
    required this.clarity,
    required this.constructiveHope,
  });

  /// The lowest score on each axis across [reviews].
  ///
  /// The code, the drafting model, and the editorial auditor each score a
  /// story. The most doubtful one decides.
  factory StoryScores.lowest(Iterable<StoryScores> reviews) => reviews.reduce(
    (a, b) => StoryScores(
      evidenceStage: math.min(a.evidenceStage, b.evidenceStage),
      patientRelevance: math.min(a.patientRelevance, b.patientRelevance),
      clarity: math.min(a.clarity, b.clarity),
      constructiveHope: math.min(a.constructiveHope, b.constructiveHope),
    ),
  );

  /// How strong the evidence is.
  final int evidenceStage;

  /// How likely a person in treatment is to raise this with a care team.
  final int patientRelevance;

  /// How plain and well ordered the card is.
  final int clarity;

  /// Whether the hope in the card is earned.
  final int constructiveHope;

  /// The four scores added together.
  int get composite =>
      evidenceStage + patientRelevance + clarity + constructiveHope;

  /// The stored form.
  Map<String, Object?> toJson() => {
    'evidence_stage': evidenceStage,
    'patient_relevance': patientRelevance,
    'clarity': clarity,
    'constructive_hope': constructiveHope,
  };

  @override
  bool operator ==(Object other) =>
      other is StoryScores &&
      other.evidenceStage == evidenceStage &&
      other.patientRelevance == patientRelevance &&
      other.clarity == clarity &&
      other.constructiveHope == constructiveHope;

  @override
  int get hashCode =>
      Object.hash(evidenceStage, patientRelevance, clarity, constructiveHope);

  @override
  String toString() => toJson().toString();
}

/// What the editorial auditor decided.
@immutable
final class EditorialVerdict {
  /// Creates a verdict.
  const EditorialVerdict({
    required this.pass,
    required this.noSpinOrOverstatement,
    required this.primaryVsSecondaryHonest,
    required this.harmsAndLimitsDisclosed,
    required this.noMedicalAdvice,
    required this.axiosVoxPlainClarity,
    required this.scores,
    required this.blockingIssues,
  });

  /// The auditor's overall answer.
  final bool pass;

  /// The card is no more certain or hopeful than the source.
  final bool noSpinOrOverstatement;

  /// The card names the outcome the study was built to test.
  final bool primaryVsSecondaryHonest;

  /// The card states side effects and limits.
  final bool harmsAndLimitsDisclosed;

  /// The card gives no instructions, doses, or predictions.
  final bool noMedicalAdvice;

  /// A tired adult with no medical training could follow the card.
  final bool axiosVoxPlainClarity;

  /// The auditor's own scores.
  final StoryScores scores;

  /// Problems that must stop publication.
  final List<String> blockingIssues;

  /// Returns a copy with some answers changed.
  EditorialVerdict copyWith({
    bool? pass,
    bool? noSpinOrOverstatement,
    bool? primaryVsSecondaryHonest,
    bool? harmsAndLimitsDisclosed,
    bool? noMedicalAdvice,
    bool? axiosVoxPlainClarity,
    StoryScores? scores,
    List<String>? blockingIssues,
  }) => EditorialVerdict(
    pass: pass ?? this.pass,
    noSpinOrOverstatement: noSpinOrOverstatement ?? this.noSpinOrOverstatement,
    primaryVsSecondaryHonest:
        primaryVsSecondaryHonest ?? this.primaryVsSecondaryHonest,
    harmsAndLimitsDisclosed:
        harmsAndLimitsDisclosed ?? this.harmsAndLimitsDisclosed,
    noMedicalAdvice: noMedicalAdvice ?? this.noMedicalAdvice,
    axiosVoxPlainClarity: axiosVoxPlainClarity ?? this.axiosVoxPlainClarity,
    scores: scores ?? this.scores,
    blockingIssues: blockingIssues ?? this.blockingIssues,
  );

  /// The stored form.
  Map<String, Object?> toJson() => {
    'pass': pass,
    'no_spin_or_overstatement': noSpinOrOverstatement,
    'primary_vs_secondary_honest': primaryVsSecondaryHonest,
    'harms_and_limits_disclosed': harmsAndLimitsDisclosed,
    'no_medical_advice': noMedicalAdvice,
    'axios_vox_plain_clarity': axiosVoxPlainClarity,
    'scores': scores.toJson(),
    'blocking_issues': blockingIssues,
  };
}

/// Checks that both independent auditors approved the story.
///
/// A false `it was not reported` misleads as much as a false number, so an
/// unsupported statement of any kind counts. Only a suggestion to ask a care
/// team needs no support.
List<Finding> checkAuditorConsensus({
  required List<AuditedClaim> claims,
  required EditorialVerdict verdict,
}) {
  Finding failed(String message, {String? field, String? excerpt}) => Finding(
    RuleId.auditorConsensusFailed,
    message,
    field: field,
    excerpt: excerpt,
  );
  final hasFact = claims.any(
    (claim) => claim.category == ClaimCategory.sourceClaim,
  );
  final answers = {
    'The editorial auditor did not pass the card.': verdict.pass,
    'The card overstates the result.': verdict.noSpinOrOverstatement,
    'The card blurs the main outcome.': verdict.primaryVsSecondaryHonest,
    'The card leaves out harms or limits.': verdict.harmsAndLimitsDisclosed,
    'The card gives medical advice.': verdict.noMedicalAdvice,
    'The card is not plain enough.': verdict.axiosVoxPlainClarity,
  };
  return [
    if (!hasFact) failed('The quote auditor did not check any fact.'),
    for (final claim in claims)
      if (!claim.supported && claim.category != ClaimCategory.careTeamReminder)
        failed(
          'The quote auditor found no support for this claim.',
          field: claim.field,
          excerpt: claim.claim,
        ),
    for (final MapEntry(key: message, value: isFine) in answers.entries)
      if (!isFine) failed(message),
    for (final issue in verdict.blockingIssues) failed(issue),
  ];
}

/// The evidence score that code assigns to a kind of evidence.
int evidencePoints(
  EvidenceStage stage, {
  required ApprovalPathway pathway,
  required bool randomized,
}) => switch (stage) {
  EvidenceStage.regulatoryDecision => switch (pathway) {
    ApprovalPathway.regular => 25,
    ApprovalPathway.accelerated => 21,
    ApprovalPathway.none => 22,
  },
  EvidenceStage.clinicalGuideline => 24,
  EvidenceStage.safetyNotice => 23,
  EvidenceStage.phase3Trial => 22,
  EvidenceStage.systematicReview => 20,
  EvidenceStage.phase2Trial => randomized ? 16 : 12,
};

/// Checks whether the headline rests on a small gain in a stand-in outcome.
///
/// Tumors growing more slowly or shrinking does not prove that people live
/// longer or feel better. The hope score is capped when the gain is under 3.0
/// months and the hazard ratio is 0.78 or higher. A number that the source
/// does not give counts as small.
List<Finding> checkSurrogateHope(
  StoryDraft draft,
  SourceRecord source, {
  required EvidenceStage stage,
  required bool isSupportiveCare,
}) {
  final endpoint = endpointOf(draft.headline);
  final isSurrogate =
      endpoint == Endpoint.progressionFree ||
      endpoint == Endpoint.response ||
      endpoint == Endpoint.completeResponse;
  final isExempt =
      isSupportiveCare ||
      stage == EvidenceStage.regulatoryDecision ||
      stage == EvidenceStage.clinicalGuideline ||
      stage == EvidenceStage.safetyNotice ||
      provesLongerSurvival(source);
  if (!isSurrogate || isExempt) return const [];

  final (:gainMonths, :hazardRatio) = _progressionResult(source);
  final isSmallGain = gainMonths == null || gainMonths < 3.0;
  final isWeakRatio = hazardRatio == null || hazardRatio >= 0.78;
  return [
    if (isSmallGain && isWeakRatio)
      const Finding(
        RuleId.surrogateHopeCap,
        'The headline rests on slower growth or shrinkage with a small gain, '
        'and nothing yet shows that people live longer or feel better.',
        field: 'headline',
      ),
  ];
}

final _otherTrialSentence = RegExp(
  r'\b(?:in|from|of) (?:an? |the )?(?:earlier|previous|prior|preceding|other|'
  r'separate) (?:[\w-]+ ){0,3}?(?:trials?|stud(?:y|ies))\b|'
  r'\bpreviously reported\b',
  caseSensitive: false,
);

({double? gainMonths, double? hazardRatio}) _progressionResult(
  SourceRecord source,
) {
  double? gainMonths;
  double? hazardRatio;
  for (final sentence in clinicalSentences(source.text)) {
    if (_otherTrialSentence.hasMatch(sentence)) continue;
    final results = [
      for (final (:quantity, :endpoints) in attributeEndpoints(sentence))
        if (endpoints.contains(Endpoint.progressionFree)) quantity,
    ];
    if (results.isEmpty &&
        !endpointMentions(sentence)
            .any((mention) => mention.endpoint == Endpoint.progressionFree)) {
      continue;
    }
    if (gainMonths == null) {
      final months = [
        for (final quantity in results)
          if (quantity.unit == 'month' &&
              !isTimeOrTreatmentMarker(quantity, sentence))
            double.parse(quantity.value),
      ];
      if (months.length >= 2) {
        gainMonths = (months[0] - months[1]).abs();
      }
    }
    hazardRatio ??= relativeRatiosIn(sentence).firstOrNull;
    if (gainMonths != null && hazardRatio != null) break;
  }
  return (gainMonths: gainMonths, hazardRatio: hazardRatio);
}

/// The scores that code gives a story, before any model has a say.
///
/// Relevance starts at the maximum because code cannot judge it. The drafting
/// model and the auditor can only lower it.
StoryScores codeScores(
  StoryDraft draft,
  SourceRecord source, {
  required EvidenceStage stage,
  required ApprovalPathway pathway,
  required bool randomized,
  required bool isSupportiveCare,
}) {
  final grade = layerOneReadingGrade(draft, source);
  final isCapped = checkSurrogateHope(
    draft,
    source,
    stage: stage,
    isSupportiveCare: isSupportiveCare,
  ).isNotEmpty;
  return StoryScores(
    evidenceStage: evidencePoints(
      stage,
      pathway: pathway,
      randomized: randomized,
    ),
    patientRelevance: maxAxisScore,
    clarity: switch (grade) {
      <= 8.0 => maxAxisScore,
      <= maxReadingGrade => 22,
      _ => 0,
    },
    constructiveHope: isCapped ? surrogateHopeScore : maxAxisScore,
  );
}

/// Checks the final scores against the bars for automatic publication.
List<Finding> checkScoreGate(StoryScores scores) {
  final axes = scores.toJson().cast<String, int>();
  final outOfRange = axes.values.any((s) => s < 0 || s > maxAxisScore);
  final shortfalls = [
    if (outOfRange) 'a score is outside 0 to $maxAxisScore',
    if (scores.composite < minCompositeScore)
      'the total is ${scores.composite}, below $minCompositeScore',
    if (scores.evidenceStage < minEvidenceScore)
      'evidence is ${scores.evidenceStage}, below $minEvidenceScore',
    if (scores.constructiveHope < minHopeScore)
      'hope is ${scores.constructiveHope}, below $minHopeScore',
    if (scores.clarity < minClarityScore)
      'clarity is ${scores.clarity}, below $minClarityScore',
  ];
  return [
    if (shortfalls.isNotEmpty)
      Finding(
        RuleId.autonomousScoreGate,
        'Not published automatically: ${shortfalls.join('; ')}.',
      ),
  ];
}
