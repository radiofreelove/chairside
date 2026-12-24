import 'package:meta/meta.dart';

/// Every deterministic rule, in the order of the published catalog.
///
/// A story is signed only when all of them pass. The count is stamped into
/// each story as `audit.rules_passed`.
enum RuleId {
  // Before drafting.

  /// The record is an erratum, correction, or retraction notice.
  prefilterErratumOrCorrection,

  /// The record is an editorial, a letter, or another opinion piece.
  prefilterCommentaryOrOpinion,

  /// The record is commercial press-wire copy.
  prefilterPressRelease,

  /// The record is an index page or covers several findings.
  prefilterHubOrRoundup,

  /// The record is about staffing, meetings, money, or process.
  prefilterAdministrative,

  /// The record promotes a hospital or clinic.
  prefilterHospitalPromotion,

  /// The record is about what might cause cancer.
  prefilterEpidemiologyScare,

  /// The record describes a study that has no results.
  prefilterProtocolWithoutResults,

  /// The study was done only in animals or in a laboratory.
  prefilterAnimalOrCellLineOnly,

  /// The public text is too short or asks for a subscription.
  prefilterPaywallTeaser,

  /// The record is too old to be news.
  freshnessStale,

  /// The record is dated in the future.
  freshnessFutureDate,

  /// The page was read in an earlier run.
  dedupeUrlSeen,

  /// The study was covered in an earlier run.
  dedupeStudySeen,

  /// The paper or trial has a warning attached, or could not be checked.
  integrityRetractedOrTerminated,

  // Structure, link, and length.

  /// A required field is blank.
  requiredField,

  /// The source link is not https.
  sourceUrlHttps,

  /// The source link differs from the source record.
  sourceUrlMatches,

  /// A field has too many words.
  wordLimit,

  /// A field has too many sentences.
  sentenceLimit,

  /// A story has fewer than two or more than three takeaways.
  takeawayCount,

  /// The first layer reads above grade 9.
  readabilityCeiling,

  /// The first layer uses an abbreviation that nobody explained.
  unexplainedJargonInLayerOne,

  /// A private reader question is longer than 280 characters.
  questionLength,

  // Language and house style.

  /// An instruction to start, stop, skip, or change a treatment or dose.
  directMedicalAdvice,

  /// The word cure in any form.
  hypeCure,

  /// The word miracle in any form.
  hypeMiracle,

  /// The word breakthrough outside its clinical and FDA meanings.
  hypeBreakthrough,

  /// The phrase game changer.
  hypeGameChanger,

  /// The phrase magic bullet.
  hypeMagicBullet,

  /// The phrase silver bullet.
  hypeSilverBullet,

  /// The phrase war on cancer.
  hypeWarOnCancer,

  /// Fighting language about people with cancer.
  hypeFighting,

  /// Battle language about people with cancer.
  hypeBattling,

  /// The word warrior.
  hypeWarrior,

  /// Any version of losing the battle.
  hypeLoseTheBattle,

  /// The word revolutionary and its relatives.
  hypeRevolutionary,

  /// An exclamation mark.
  formExclamationMark,

  /// A dash longer than a hyphen.
  formLongDash,

  /// A curly quotation mark or a prime mark.
  formCurlyQuote,

  /// Leftover template text.
  formPlaceholder,

  /// A headline that covers more than one finding.
  formOmnibusHeadline,

  // Grounding in the source.

  /// A number that the source does not contain.
  numberNotInSource,

  /// Hazard ratio arithmetic that reads like a share of people.
  hrComplementFraming,

  /// A relative number with no plain group number beside it.
  absoluteMeasureMissing,

  /// A number attached to the wrong outcome.
  endpointMismatch,

  /// A comparison that the source did not make.
  comparatorNotInSource,

  /// A claim of better, worse, or equal that the source does not support.
  superiorityDirection,

  /// A claim that people lived longer without mature, significant proof.
  survivalClaimUnsupported,

  /// An audit quote that is not in the source word for word.
  verbatimQuoteUnmatched,

  /// A model request that breaks the privacy or spending contract.
  spendOrPrivacyContractViolated,

  // Balance, scoring, and assembly.

  /// No side effect, limit, or open question.
  missingHarmsOrLimits,

  /// An independent auditor found a problem.
  auditorConsensusFailed,

  /// A small gain on a stand-in outcome, which caps the hope score.
  surrogateHopeCap,

  /// The scores are too low for automatic publication.
  autonomousScoreGate,

  /// An edition with more than six stories.
  editionStoryCap,

  /// A repeated story id, or one that was retracted.
  editionDuplicateOrRetraction,

  /// An edition that left out waiting supportive care stories.
  editionSupportiveReserve,
}

/// One rule that a record, draft, request, or edition broke.
///
/// Findings go back to the drafting model on a repair pass and into private
/// logs, so the message says how to fix the problem in plain words.
@immutable
final class Finding {
  /// Creates a finding.
  const Finding(this.rule, this.message, {this.field, this.excerpt});

  /// The rule that was broken.
  final RuleId rule;

  /// What is wrong and how to fix it.
  final String message;

  /// The story field, such as `key_takeaways[1].text`.
  final String? field;

  /// The words that broke the rule.
  final String? excerpt;

  @override
  String toString() {
    final where = [
      if (field case final field?) ' in $field',
      if (excerpt case final excerpt?) ' at "$excerpt"',
    ].join();
    return '${rule.name}$where: $message';
  }
}
