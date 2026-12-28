/// Severity classification for deterministic rule findings.
enum RuleSeverity {
  /// Hard blocking failure that quarantines or rejects the item.
  error,

  /// Non-blocking editorial warning surfaced in reports.
  warning,
}

/// Complete 82-variant catalog of deterministic Chairside editorial, clinical,
/// privacy, audio, haptic, and assembly rules.
enum RuleId {
  // Group 1: Prefilter and Live Integrity (16)
  /// Drops published errata and journal correction notices from story intake.
  prefilterErratumOrCorrection,

  /// Drops opinion, editorial, and commentary pieces.
  prefilterCommentaryOrOpinion,

  /// Drops commercial wire press releases.
  prefilterPressRelease,

  /// Drops unproven supplements and alternative-cure claims.
  prefilterSupplementOrAlternativeCure,

  /// Drops commercial lead-gen and affiliate pages.
  prefilterCommercialLeadGenOrAffiliate,

  /// Drops hub, roundup, and link-digest pages.
  prefilterHubOrRoundup,

  /// Drops administrative and meeting notices.
  prefilterAdministrative,

  /// Drops hospital marketing and ribbon-cutting promotions.
  prefilterHospitalPromotion,

  /// Drops single-cohort epidemiology scare pieces.
  prefilterEpidemiologyScare,

  /// Drops trial protocols without reported outcomes.
  prefilterProtocolWithoutResults,

  /// Drops animal-only or cell-line preclinical papers.
  prefilterAnimalOrCellLineOnly,

  /// Drops truncated paywall teasers.
  prefilterPaywallTeaser,

  /// Drops items older than the source freshness window.
  freshnessStale,

  /// Rejects items dated in the future.
  freshnessFutureDate,

  /// Rejects duplicate canonical URLs or already-covered studies.
  dedupeUrlOrStudySeen,

  /// Blocks retracted papers or terminated/withdrawn/suspended trials.
  integrityRetractedTerminatedOrClosed,

  // Group 2: Structure, A2UI Schema, and Smart Brevity Limits (13)
  /// Rejects unknown A2UI components or unallowlisted URL schemes.
  a2uiCatalogSchemaViolation,

  /// Rejects missing mandatory fields.
  requiredField,

  /// Requires HTTPS scheme on all external source and lifeline URLs.
  sourceUrlHttps,

  /// Requires candidate source URL to match fetched record URL.
  sourceUrlMatches,

  /// Enforces research story word limits across Layer 1 and Layer 2.
  storyWordLimit,

  /// Enforces research story sentence limits.
  storySentenceLimit,

  /// Enforces practical drop word limits.
  dropWordLimit,

  /// Enforces lifeline program word limits.
  lifelineWordLimit,

  /// Enforces reset spoken transcript bounds (`120..450` words).
  resetScriptWordLimit,

  /// Enforces `2..3` takeaways per story.
  takeawayCount,

  /// Enforces Flesch-Kincaid grade `<= 9.0` on Layer 1 / body cards.
  readabilityCeiling,

  /// Flags unexplained oncology jargon in Layer 1 summaries.
  unexplainedJargonInLayerOne,

  /// Requires a non-empty `the_catch` on every lifeline program.
  mandatoryCatchPresent,

  // Group 3: Clinical Hype, Anti-Woo, Anti-Toxic-Positivity, and House Style (26)
  /// Blocks direct medical advice or dosing instructions.
  directMedicalAdvice,

  /// Blocks claims to treat, cure, or diagnose mental health conditions.
  therapyOrDiagnosisClaim,

  /// Blocks copy advising users to skip crisis helplines.
  crisisBypassUnsafe,

  /// Blocks hype usage of "cure".
  hypeCure,

  /// Blocks hype usage of "miracle".
  hypeMiracle,

  /// Blocks hype usage of "breakthrough" outside allowed clinical senses.
  hypeBreakthrough,

  /// Blocks hype phrase "game changer".
  hypeGameChanger,

  /// Blocks hype phrase "magic bullet".
  hypeMagicBullet,

  /// Blocks hype phrase "silver bullet".
  hypeSilverBullet,

  /// Blocks phrase "war on cancer".
  hypeWarOnCancer,

  /// Blocks hype usage of "fighting" outside "infection-fighting".
  hypeFighting,

  /// Blocks hype usage of "battling".
  hypeBattling,

  /// Blocks hype usage of "warrior".
  hypeWarrior,

  /// Blocks phrase "lose the battle".
  hypeLoseTheBattle,

  /// Blocks hype usage of "revolutionary".
  hypeRevolutionary,

  /// Blocks woo terms (manifest, vibrations, chakra, toxins, alkaline).
  wooManifestOrEnergy,

  /// Blocks toxic positivity slogans.
  toxicPositivityReason,

  /// Blocks caregiver-hero / superhero labels.
  toxicCaregiverHero,

  /// Blocks patronizing self-care cliches.
  patronizingSelfCareCliche,

  /// Blocks mismatched geriatric framing for adult working-age care.
  geriatricFramingMismatch,

  /// Blocks exclamation marks in editorial and UI copy.
  formExclamationMark,

  /// Blocks en-dash, em-dash, figure-dash, and horizontal bar.
  formLongDash,

  /// Blocks curly quotes and typographic primes.
  formCurlyQuote,

  /// Blocks stray placeholders, brackets, and unfinished markers.
  formPlaceholder,

  /// Blocks omnibus multi-study headlines.
  formOmnibusHeadline,

  /// Blocks emoji and streak/gamification copy.
  formEmojiAndStreakCopy,

  // Group 4: Statistical, Clinical, Eligibility, and Quote Grounding (14)
  /// Flags numbers absent from source text.
  numberNotInSource,

  /// Flags misleading hazard-ratio complement framing (`1 - HR`).
  hrComplementFraming,

  /// Flags missing absolute risk or median duration when relative gain is cited.
  absoluteMeasureMissing,

  /// Flags endpoint mismatches (such as PFS framed as OS).
  endpointMismatch,

  /// Flags missing or altered control comparator arm.
  comparatorNotInSource,

  /// Flags conflating non-inferiority with inferiority or superiority.
  superiorityDirection,

  /// Blocks unsupported, immature, or exploratory overall survival claims.
  survivalClaimUnsupported,

  /// Requires badge disclosure for subgroup or post-hoc findings.
  subgroupOrPostHocBadgeRequired,

  /// Requires conditional or accelerated approval disclosure.
  conditionalApprovalDisclosureRequired,

  /// Flags eligibility claims broader than source criteria.
  eligibilityOverclaim,

  /// Requires healthy-adult trials to state they did not enroll cancer households.
  studyPopulationHonesty,

  /// Flags grounding quotes absent verbatim from source text.
  verbatimQuoteUnmatched,

  /// Flags contradictions between lifeline status and watchdog text.
  liveStatusContradiction,

  /// Flags privacy or Gemini spend contract violations (stored requests or URL query keys).
  spendOrPrivacyContractViolated,

  // Group 5: Audio, Haptics, Scoring, and Assembly (13)
  /// Flags empty or placeholder harms/limits notes.
  missingHarmsOrLimits,

  /// Requires unanimous pass across Stage 6A and Stage 6B auditors.
  auditorConsensusFailed,

  /// Caps `constructive_hope <= 14` on marginal surrogate gains.
  surrogateHopeCap,

  /// Enforces autonomous score floors (`composite >= 80`, etc.).
  autonomousScoreGate,

  /// Enforces audio clip byte, duration, SHA-256, and transcript limits.
  audioSpecInvalid,

  /// Enforces CoreHaptics cycle, segment, intensity, and duration bounds.
  hapticPatternOutOfBounds,

  /// Caps daily research stories at `<= 6`.
  editionStoryCap,

  /// Caps weekly practical drops at `<= 4`.
  weeklyDropCap,

  /// Tracks supportive-care reserve (`<= 2` slots).
  editionSupportiveReserve,

  /// Rejects duplicate IDs or active/retracted conflicts in an edition.
  duplicateIdOrRetractedConflict,

  /// Blocks single-story and queue audio playback for retracted saved stories.
  retractedAudioBlocked,

  /// Requires `988` and `888-793-9355` crisis helplines.
  crisisHelplinesMissing,

  /// Enforces Amanda dedication parity, allowed script tokens, and triage caps.
  dedicationAndPlaceholderParity;

  /// Blueprint alias mapping URL deduplication to [dedupeUrlOrStudySeen].
  static const RuleId dedupeUrlSeen = dedupeUrlOrStudySeen;

  /// Blueprint alias mapping study deduplication to [dedupeUrlOrStudySeen].
  static const RuleId dedupeStudySeen = dedupeUrlOrStudySeen;
}

/// Structured diagnostic finding emitted by [RuleEngine].
final class RuleFinding {
  /// Creates a rule finding.
  const RuleFinding({
    required this.ruleId,
    required this.message,
    this.severity = RuleSeverity.error,
    this.field,
  });

  /// Rule that fired.
  final RuleId ruleId;

  /// Plain-language diagnostic explanation.
  final String message;

  /// Finding severity.
  final RuleSeverity severity;

  /// Optional JSON field name where the violation occurred.
  final String? field;

  @override
  String toString() =>
      '[${severity.name}] ${ruleId.name}${field != null ? " ($field)" : ""}: $message';
}
