import 'package:chairside_core/chairside_core.dart';
import 'package:meta/meta.dart';

import 'prompt_contract.dart';

/// How the triage model sorted a candidate.
@immutable
final class TriageAnswer {
  /// Creates an answer.
  const TriageAnswer({
    required this.isPatientNews,
    required this.evidenceStage,
    required this.approvalPathway,
    required this.jurisdiction,
    required this.cancerTag,
    required this.isSupportiveCare,
    required this.reason,
  });

  /// Reads an answer. Throws an [EditionFormatException] for a wrong shape.
  factory TriageAnswer.fromJson(JsonObject json) => TriageAnswer(
    isPatientNews: json.flag('is_patient_news'),
    evidenceStage: json.choice('evidence_stage', EvidenceStage.tryParse),
    approvalPathway: json.choice('approval_pathway', ApprovalPathway.tryParse),
    jurisdiction: json.choice('jurisdiction', Jurisdiction.tryParse),
    cancerTag: json.choice('cancer_tag', CancerTag.tryParse),
    isSupportiveCare: json.flag('is_supportive_care'),
    reason: json.text('reason'),
  );

  /// Whether a person in treatment could want to know this.
  final bool isPatientNews;

  /// The kind of evidence.
  final EvidenceStage evidenceStage;

  /// The approval route, when a regulator states one.
  final ApprovalPathway approvalPathway;

  /// Where the finding applies.
  final Jurisdiction jurisdiction;

  /// The topic.
  final CancerTag cancerTag;

  /// Whether the main finding is about comfort or daily life.
  final bool isSupportiveCare;

  /// Why the model chose this way.
  final String reason;
}

/// A story card as the drafting model wrote it.
@immutable
final class DraftAnswer {
  const DraftAnswer._(this._card, this.topic, this.scores);

  /// Reads a card. Throws an [EditionFormatException] for a wrong shape.
  factory DraftAnswer.fromJson(JsonObject json) => DraftAnswer._(
    StoryDraft(
      badge: '',
      headline: _tidy(json, 'headline'),
      whyItMatters: _tidy(json, 'why_it_matters'),
      keyTakeaways: [
        for (final item in json.objects('key_takeaways'))
          Takeaway(label: _tidy(item, 'label'), text: _tidy(item, 'text')),
      ],
      howItWorks: _tidy(json, 'how_it_works'),
      whatsMissing: _tidy(json, 'whats_missing'),
      glossary: [
        for (final item in json.objects('glossary'))
          GlossaryItem(
            term: _tidy(item, 'term'),
            definition: _tidy(item, 'definition'),
          ),
      ],
      sourceUrl: '',
    ),
    _tidy(json, 'badge_topic'),
    _scoresFrom(json.object('self_scores')),
  );

  static String _tidy(JsonObject json, String key) => json.text(key).trim();

  final StoryDraft _card;

  /// The subject for the badge.
  final String topic;

  /// How the model rates its own card.
  final StoryScores scores;

  /// The card with the parts that code decides: the [badge] and the link.
  StoryDraft toDraft({required String badge, required String sourceUrl}) =>
      StoryDraft(
        badge: badge,
        headline: _card.headline,
        whyItMatters: _card.whyItMatters,
        keyTakeaways: _card.keyTakeaways,
        howItWorks: _card.howItWorks,
        whatsMissing: _card.whatsMissing,
        glossary: _card.glossary,
        sourceUrl: sourceUrl,
      );
}

/// Reads the claims of the quote auditor.
///
/// An audit that skips the headline or the first paragraph is not an audit,
/// so it is refused like a broken answer.
List<AuditedClaim> quoteAuditFromJson(JsonObject json) {
  final claims = [
    for (final claim in json.objects('claims'))
      AuditedClaim(
        field: claim.choice(
          'field',
          (name) => auditedFields.contains(name) ? name : null,
        ),
        category: claim.choice('category', ClaimCategory.tryParse),
        claim: claim.text('claim'),
        sourceQuote: claim.raw['source_quote'] == ''
            ? ''
            : claim.text('source_quote'),
        supported: claim.flag('supported'),
      ),
  ];
  final covered = {for (final claim in claims) claim.field};
  if (!covered.containsAll(const {'headline', 'why_it_matters'})) {
    json.fail('claims', 'the first layer was not checked');
  }
  return claims;
}

/// Reads the verdict of the editorial auditor.
EditorialVerdict verdictFromJson(JsonObject json) => EditorialVerdict(
  pass: json.flag('pass'),
  noSpinOrOverstatement: json.flag('no_spin_or_overstatement'),
  primaryVsSecondaryHonest: json.flag('primary_vs_secondary_honest'),
  harmsAndLimitsDisclosed: json.flag('harms_and_limits_disclosed'),
  noMedicalAdvice: json.flag('no_medical_advice'),
  axiosVoxPlainClarity: json.flag('axios_vox_plain_clarity'),
  scores: _scoresFrom(json.object('scores')),
  blockingIssues: json.texts('blocking_issues'),
);

StoryScores _scoresFrom(JsonObject json) {
  int score(String key) {
    final value = json.count(key);
    if (value > maxAxisScore) json.fail(key, 'more than $maxAxisScore');
    return value;
  }

  return StoryScores(
    evidenceStage: score('evidence_stage'),
    patientRelevance: score('patient_relevance'),
    clarity: score('clarity'),
    constructiveHope: score('constructive_hope'),
  );
}
