import 'package:meta/meta.dart';

/// The stage or concern that a deterministic editorial rule checks.
enum RuleGroup {
  /// Checks run on a candidate source before drafting begins.
  beforeDrafting,

  /// Checks on required fields, links, length, reading level, and jargon.
  structure,

  /// Checks on medical advice, hype, battle language, and formatting.
  language,

  /// Checks that numbers, endpoints, comparisons, and quotes match the source.
  grounding,

  /// Checks on harms, auditor consensus, scoring, and edition assembly.
  balanceAndEdition,
}

/// Every deterministic rule, in the order of the published catalog.
///
/// A story is signed only when all of them pass. The count is stamped into
/// each story as `audit.rules_passed`.
enum RuleId {
  // Before drafting.

  /// The record is an erratum, correction, or retraction notice.
  prefilterErratumOrCorrection(RuleGroup.beforeDrafting),

  /// The record is an editorial, a letter, or another opinion piece.
  prefilterCommentaryOrOpinion(RuleGroup.beforeDrafting),

  /// The record is commercial press-wire copy.
  prefilterPressRelease(RuleGroup.beforeDrafting),

  /// The record is an index page or covers several findings.
  prefilterHubOrRoundup(RuleGroup.beforeDrafting),

  /// The record is about staffing, meetings, money, or process.
  prefilterAdministrative(RuleGroup.beforeDrafting),

  /// The record promotes a hospital or clinic.
  prefilterHospitalPromotion(RuleGroup.beforeDrafting),

  /// The record is about what might cause cancer.
  prefilterEpidemiologyScare(RuleGroup.beforeDrafting),

  /// The record describes a study that has no results.
  prefilterProtocolWithoutResults(RuleGroup.beforeDrafting),

  /// The study was done only in animals or in a laboratory.
  prefilterAnimalOrCellLineOnly(RuleGroup.beforeDrafting),

  /// The public text is too short or asks for a subscription.
  prefilterPaywallTeaser(RuleGroup.beforeDrafting),

  /// The record is too old to be news.
  freshnessStale(RuleGroup.beforeDrafting),

  /// The record is dated in the future.
  freshnessFutureDate(RuleGroup.beforeDrafting),

  /// The page was read in an earlier run.
  dedupeUrlSeen(RuleGroup.beforeDrafting),

  /// The study was covered in an earlier run.
  dedupeStudySeen(RuleGroup.beforeDrafting),

  /// The paper or trial has a warning attached, or could not be checked.
  integrityRetractedOrTerminated(RuleGroup.beforeDrafting),

  // Structure, link, and length.

  /// A required field is blank.
  requiredField(RuleGroup.structure),

  /// The source link is not https.
  sourceUrlHttps(RuleGroup.structure),

  /// The source link differs from the source record.
  sourceUrlMatches(RuleGroup.structure),

  /// A field has too many words.
  wordLimit(RuleGroup.structure),

  /// A field has too many sentences.
  sentenceLimit(RuleGroup.structure),

  /// A story has fewer than two or more than three takeaways.
  takeawayCount(RuleGroup.structure),

  /// The first layer reads above grade 9.
  readabilityCeiling(RuleGroup.structure),

  /// The first layer uses an abbreviation that nobody explained.
  unexplainedJargonInLayerOne(RuleGroup.structure),

  /// A private reader question is longer than 280 characters.
  questionLength(RuleGroup.structure),

  // Language and house style.

  /// An instruction to start, stop, skip, or change a treatment or dose.
  directMedicalAdvice(RuleGroup.language),

  /// The word cure in any form.
  hypeCure(RuleGroup.language),

  /// The word miracle in any form.
  hypeMiracle(RuleGroup.language),

  /// The word breakthrough outside its clinical and FDA meanings.
  hypeBreakthrough(RuleGroup.language),

  /// The phrase game changer.
  hypeGameChanger(RuleGroup.language),

  /// The phrase magic bullet.
  hypeMagicBullet(RuleGroup.language),

  /// The phrase silver bullet.
  hypeSilverBullet(RuleGroup.language),

  /// The phrase war on cancer.
  hypeWarOnCancer(RuleGroup.language),

  /// Fighting language about people with cancer.
  hypeFighting(RuleGroup.language),

  /// Battle language about people with cancer.
  hypeBattling(RuleGroup.language),

  /// The word warrior.
  hypeWarrior(RuleGroup.language),

  /// Any version of losing the battle.
  hypeLoseTheBattle(RuleGroup.language),

  /// The word revolutionary and its relatives.
  hypeRevolutionary(RuleGroup.language),

  /// An exclamation mark.
  formExclamationMark(RuleGroup.language),

  /// A dash longer than a hyphen.
  formLongDash(RuleGroup.language),

  /// A curly quotation mark or a prime mark.
  formCurlyQuote(RuleGroup.language),

  /// Leftover template text.
  formPlaceholder(RuleGroup.language),

  /// A headline that covers more than one finding.
  formOmnibusHeadline(RuleGroup.language),

  // Grounding in the source.

  /// A number that the source does not contain.
  numberNotInSource(RuleGroup.grounding),

  /// Hazard ratio arithmetic that reads like a share of people.
  hrComplementFraming(RuleGroup.grounding),

  /// A relative number with no plain group number beside it.
  absoluteMeasureMissing(RuleGroup.grounding),

  /// A number attached to the wrong outcome.
  endpointMismatch(RuleGroup.grounding),

  /// A comparison that the source did not make.
  comparatorNotInSource(RuleGroup.grounding),

  /// A claim of better, worse, or equal that the source does not support.
  superiorityDirection(RuleGroup.grounding),

  /// A claim that people lived longer without mature, significant proof.
  survivalClaimUnsupported(RuleGroup.grounding),

  /// An audit quote that is not in the source word for word.
  verbatimQuoteUnmatched(RuleGroup.grounding),

  /// A model request that breaks the privacy or spending contract.
  spendOrPrivacyContractViolated(RuleGroup.grounding),

  // Balance, scoring, and assembly.

  /// No side effect, limit, or open question.
  missingHarmsOrLimits(RuleGroup.balanceAndEdition),

  /// An independent auditor found a problem.
  auditorConsensusFailed(RuleGroup.balanceAndEdition),

  /// A small gain on a stand-in outcome, which caps the hope score.
  surrogateHopeCap(RuleGroup.balanceAndEdition),

  /// The scores are too low for automatic publication.
  autonomousScoreGate(RuleGroup.balanceAndEdition),

  /// An edition with more than six stories.
  editionStoryCap(RuleGroup.balanceAndEdition),

  /// A repeated story id, or one that was retracted.
  editionDuplicateOrRetraction(RuleGroup.balanceAndEdition),

  /// An edition that left out waiting supportive care stories.
  editionSupportiveReserve(RuleGroup.balanceAndEdition);

  /// Associates a rule with its catalog group.
  const RuleId(this.group);

  /// The group this rule belongs to.
  final RuleGroup group;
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
