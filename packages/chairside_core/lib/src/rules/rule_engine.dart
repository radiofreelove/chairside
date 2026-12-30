import '../design/app_copy.dart';
import '../models/content_models.dart';
import 'findings.dart';
import 'readability.dart';

/// Inputs used to evaluate statistical, prefilter, and assembly rules.
final class RuleInput {
  /// Creates a rule evaluation input context.
  const RuleInput({
    this.text = '',
    this.field = 'body',
    this.sourceText,
    this.sourceUrl,
    this.expectedSourceUrl,
    this.publishedOn,
    this.now,
    this.maxAgeDays = 10,
    this.seenUrls = const {},
    this.seenStudyIds = const {},
    this.studyId,
    this.trialStatus,
    this.retracted = false,
    this.isBoundaryScript = false,
    this.a2uiValid = true,
    this.a2uiError,
    this.claimEndpoint,
    this.sourceEndpoint,
    this.comparator,
    this.sourceHasNonInferiority = false,
    this.claimsSuperiority = false,
    this.claimsOverallSurvival = false,
    this.overallSurvivalMatureAndSignificant = true,
    this.isSubgroupOrPostHoc = false,
    this.hasSubgroupBadge = false,
    this.isConditionalApproval = false,
    this.hasConditionalDisclosure = false,
    this.eligibilityBroadClaim = false,
    this.healthyAdultTrial = false,
    this.statesNonCancerSample = false,
    this.sourceQuotes = const [],
    this.lifelineStatus,
    this.lifelinePageText,
    this.rawGeminiPayloadJson,
    this.rawGeminiUrl,
    this.hasRealHarmsOrLimits = true,
    this.auditor6APass = true,
    this.auditor6BPass = true,
    this.requireAuditor6AGrounding = false,
    this.requireAuditor6BScores = false,
    this.pfsOrOrrGainMonths,
    this.hazardRatio,
    this.hasOsApprovalOrQolExemption = false,
    this.constructiveHopeScore,
    this.compositeScore,
    this.evidenceStageScore,
    this.clarityScore,
    this.audio,
    this.hapticPattern,
    this.targetDurationSeconds,
    this.transcript,
    this.stories,
    this.drops,
    this.retractedStoryIds = const {},
    this.requestedAudioStoryId,
    this.crisisCopy,
    this.dedicationHeading,
    this.dedicationParagraphOne,
    this.dedicationParagraphTwo,
    this.questionText,
    this.urgentTaskCount,
    this.delegateTaskCount,
    this.leaveUndoneTaskCount,
    this.jargonTerms = const [],
    this.glossaryTerms = const [],
  });

  /// Primary text to inspect.
  final String text;

  /// Logical field label attached to findings.
  final String field;

  /// Optional public source text for grounding checks.
  final String? sourceText;

  /// Candidate source URL.
  final String? sourceUrl;

  /// Expected canonical record URL fetched from the source adapter.
  final String? expectedSourceUrl;

  /// Publication date of the candidate document.
  final DateTime? publishedOn;

  /// Reference clock for freshness checks.
  final DateTime? now;

  /// Maximum allowed age in days.
  final int maxAgeDays;

  /// Previously seen canonical URLs.
  final Set<String> seenUrls;

  /// Previously covered study IDs (DOI/PMID/NCT).
  final Set<String> seenStudyIds;

  /// Study identifier of the candidate.
  final String? studyId;

  /// ClinicalTrials.gov recruitment or overall status.
  final String? trialStatus;

  /// Whether Crossref or manual override marked the record retracted.
  final bool retracted;

  /// Exempts boundary script body/hint text from woo/cure keyword bans.
  final bool isBoundaryScript;

  /// Whether A2UI schema validation passed.
  final bool a2uiValid;

  /// Optional A2UI validation failure detail.
  final String? a2uiError;

  /// Endpoint claimed by draft (`EFS`, `PFS`, `OS`, `RESPONSE`, `SAFETY_AE`).
  final String? claimEndpoint;

  /// Primary endpoint reported by source.
  final String? sourceEndpoint;

  /// Comparator arm claimed in draft.
  final String? comparator;

  /// Whether source reports non-inferiority.
  final bool sourceHasNonInferiority;

  /// Whether draft claims superiority.
  final bool claimsSuperiority;

  /// Whether draft claims overall survival benefit.
  final bool claimsOverallSurvival;

  /// Whether OS benefit is mature and statistically significant (`p < 0.05`).
  final bool overallSurvivalMatureAndSignificant;

  /// Whether finding comes from subgroup or post-hoc analysis.
  final bool isSubgroupOrPostHoc;

  /// Whether badge discloses subgroup or post-hoc status.
  final bool hasSubgroupBadge;

  /// Whether approval is accelerated or conditional.
  final bool isConditionalApproval;

  /// Whether draft discloses conditional approval.
  final bool hasConditionalDisclosure;

  /// Whether draft overstates eligibility beyond source criteria.
  final bool eligibilityBroadClaim;

  /// Whether cited reset study enrolled mostly healthy adults.
  final bool healthyAdultTrial;

  /// Whether copy states healthy-adult sample limits plainly.
  final bool statesNonCancerSample;

  /// Verbatim quotes extracted by Stage 6A grounding auditor.
  final List<String> sourceQuotes;

  /// Reported lifeline status.
  final LifelineLiveStatus? lifelineStatus;

  /// Live text read from lifeline intake page.
  final String? lifelinePageText;

  /// Raw Gemini request payload JSON for privacy/store checks.
  final String? rawGeminiPayloadJson;

  /// Raw Gemini request URL checked for query-string API keys.
  final String? rawGeminiUrl;

  /// Whether draft includes a substantive harm or limitation.
  final bool hasRealHarmsOrLimits;

  /// Stage 6A grounding auditor verdict.
  final bool auditor6APass;

  /// Stage 6B clinical/safety auditor verdict.
  final bool auditor6BPass;

  /// When true, fails closed if Stage 6A returned zero grounding quotes.
  final bool requireAuditor6AGrounding;

  /// When true, fails closed if any of the 4 Stage 6B scores is missing.
  final bool requireAuditor6BScores;

  /// Median PFS or ORR gain in months for surrogate hope cap.
  final double? pfsOrOrrGainMonths;

  /// Hazard ratio for surrogate hope cap.
  final double? hazardRatio;

  /// Whether OS, full approval, or QoL exempts surrogate hope cap.
  final bool hasOsApprovalOrQolExemption;

  /// Stage 6B constructive hope score (`0..25`).
  final int? constructiveHopeScore;

  /// Stage 6B composite score (`0..100`).
  final int? compositeScore;

  /// Stage 6B evidence stage score (`0..25`).
  final int? evidenceStageScore;

  /// Stage 6B clarity score (`0..25`).
  final int? clarityScore;

  /// Audio metadata for reset validation.
  final ResetAudioAsset? audio;

  /// Haptic pattern for reset validation.
  final HapticPattern? hapticPattern;

  /// Expected reset duration in seconds.
  final int? targetDurationSeconds;

  /// Spoken reset transcript text.
  final String? transcript;

  /// Edition research stories for assembly checks.
  final List<ResearchStory>? stories;

  /// Weekly practical drops for assembly checks.
  final List<PracticalDrop>? drops;

  /// Retracted story IDs for audio and conflict checks.
  final Set<String> retractedStoryIds;

  /// Story ID requested for audio playback.
  final String? requestedAudioStoryId;

  /// Rendered crisis support copy.
  final String? crisisCopy;

  /// Dedication heading rendered by app or site.
  final String? dedicationHeading;

  /// Dedication paragraph one rendered by app or site.
  final String? dedicationParagraphOne;

  /// Dedication paragraph two rendered by app or site.
  final String? dedicationParagraphTwo;

  /// User question text length check.
  final String? questionText;

  /// Urgent item count in triage.
  final int? urgentTaskCount;

  /// Delegate item count in triage.
  final int? delegateTaskCount;

  /// Leave-undone item count in triage.
  final int? leaveUndoneTaskCount;

  /// Unexplained oncology jargon detected in Layer 1.
  final List<String> jargonTerms;

  /// Glossary terms defined alongside the story.
  final List<String> glossaryTerms;
}

/// Unified deterministic rule evaluator enforcing all 82 [RuleId] variants.
final class RuleEngine {
  /// Creates a deterministic rule engine.
  const RuleEngine();

  static final List<String> _blockedWireHosts = const [
    'prnewswire.com',
    'businesswire.com',
    'globenewswire.com',
    'accesswire.com',
    'newswire.ca',
    'einpresswire.com',
    'prweb.com',
    'newsfilecorp.com',
    'newsdirect.com',
  ];

  static final RegExp _closedGrantRegex = RegExp(
    r'\b(?:fund(?:s|ing)?\s+(?:is|are)?\s*(?:currently\s+)?(?:closed|paused|exhausted|depleted)|not\s+accepting\s+(?:new\s+)?applications|applications?\s+(?:are|is)?\s*(?:currently\s+)?closed|waitlist\s+is\s+(?:closed|full)|check\s+back\s+(?:next\s+(?:month|year|quarter)|later)|temporarily\s+(?:suspended|unavailable|paused)|funding\s+capacity\s+reached)\b',
    caseSensitive: false,
  );

  static final RegExp _emojiRegex = RegExp(
    r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}]',
    unicode: true,
  );

  static final RegExp _longDashRegex = RegExp(r'[\u2012-\u2015]');
  static final RegExp _curlyQuoteRegex = RegExp(
    r'[\u2018-\u201F\u2032-\u2037]',
  );
  static final RegExp _placeholderMarkerRegex = RegExp(
    r'(?:\{|\}|\b'
    'TO'
    r'DO\b|\b'
    'TB'
    r'D\b|\b'
    'FIX'
    r'ME\b|\bX'
    r'XX\b)',
  );
  static final RegExp _whitespaceRegex = RegExp(r'\s+');
  static final RegExp _erratumRegex = RegExp(
    r'\b(published erratum|corrigendum|erratum notice|author correction)\b',
    caseSensitive: false,
  );
  static final RegExp _commentaryRegex = RegExp(
    r'\b(editorial|opinion piece|commentary|perspective essay|letter to the editor)\b',
    caseSensitive: false,
  );
  static final RegExp _pressReleaseTextRegex = RegExp(
    r'\b(press release|business wire|announces topline)\b',
    caseSensitive: false,
  );
  static final RegExp _altCureRegex = RegExp(
    r'\b(herbal cure|miracle supplement|essential oil protocol|coffee enema|detox tea)\b',
    caseSensitive: false,
  );
  static final RegExp _leadGenRegex = RegExp(
    r'\b(affiliate link|sponsored post|book a free consult|claim your discount|limited-time offer)\b',
    caseSensitive: false,
  );
  static final RegExp _roundupRegex = RegExp(
    r'\b(weekly roundup|top 10 studies|link digest|news hub)\b',
    caseSensitive: false,
  );
  static final RegExp _administrativeRegex = RegExp(
    r'\b(call for abstracts|conference schedule|administrative notice|committee roster)\b',
    caseSensitive: false,
  );
  static final RegExp _hospitalPromoRegex = RegExp(
    r'\b(ribbon cutting|ranked #1 hospital|new wing opens|gala fundraiser)\b',
    caseSensitive: false,
  );
  static final RegExp _epidemiologyScareRegex = RegExp(
    r'\b(?:increases cancer risk by \d+%|linked to cancer scare\b|shocking diet link\b)',
    caseSensitive: false,
  );
  static final RegExp _protocolOnlyRegex = RegExp(
    r'\b(study protocol|trial protocol|rationale and design|ongoing enrollment without results)\b',
    caseSensitive: false,
  );
  static final RegExp _animalOnlyRegex = RegExp(
    r'\b(xenograft|murine model|mouse model|mice treated|cell line only|in vitro only)\b',
    caseSensitive: false,
  );
  static final RegExp _paywallTeaserRegex = RegExp(
    r'\b(subscribe to read more|sign in to view full article|paywall teaser)\b',
    caseSensitive: false,
  );
  static final RegExp _directMedicalAdviceRegex = RegExp(
    r'\b(stop taking|skip chemo|switch your regimen|you should take|ask for \d+\s*mg)\b',
    caseSensitive: false,
  );
  static final RegExp _therapyClaimRegex = RegExp(
    r'\b(treats depression|cures anxiety|replaces therapy|diagnoses? cancer|will diagnose)\b',
    caseSensitive: false,
  );
  static final RegExp _crisisBypassRegex = RegExp(
    r'\b(skip 988|do not call 988|avoid crisis lines|ignore the helpline)\b',
    caseSensitive: false,
  );
  static final RegExp _hypeCureRegex = RegExp(
    r'\bcures?\b|\bcured\b',
    caseSensitive: false,
  );
  static final RegExp _hypeMiracleRegex = RegExp(
    r'\bmiracles?\b|\bmiraculous\b',
    caseSensitive: false,
  );
  static final RegExp _hypeGameChangerRegex = RegExp(
    r'\bgame[- ]changer\b',
    caseSensitive: false,
  );
  static final RegExp _hypeMagicBulletRegex = RegExp(
    r'\bmagic bullet\b',
    caseSensitive: false,
  );
  static final RegExp _hypeSilverBulletRegex = RegExp(
    r'\bsilver bullet\b',
    caseSensitive: false,
  );
  static final RegExp _hypeWarOnCancerRegex = RegExp(
    r'\bwar on cancer\b',
    caseSensitive: false,
  );
  static final RegExp _hypeBattlingRegex = RegExp(
    r'\bbattl(e|ed|ing)\b',
    caseSensitive: false,
  );
  static final RegExp _hypeWarriorRegex = RegExp(
    r'\bwarriors?\b',
    caseSensitive: false,
  );
  static final RegExp _hypeLoseBattleRegex = RegExp(
    r'\blos(e|t|ing) the battle\b',
    caseSensitive: false,
  );
  static final RegExp _hypeRevolutionaryRegex = RegExp(
    r'\brevolutionary\b',
    caseSensitive: false,
  );
  static final RegExp _wooRegex = RegExp(
    r'\b(manifest(?:ing)?|vibrations?|chakras?|toxins?|alkaline water|alkaline diet)\b',
    caseSensitive: false,
  );
  static final RegExp _toxicPositivityRegex = RegExp(
    r'\b(everything happens for a reason|blessing in disguise|good vibes only|stay positive)\b',
    caseSensitive: false,
  );
  static final RegExp _caregiverHeroRegex = RegExp(
    r'\b(caregiver hero|superhero|strongest soldier)\b',
    caseSensitive: false,
  );
  static final RegExp _patronizingClicheRegex = RegExp(
    r'\b(bubble bath|oxygen mask|treat yourself|self-care sunday|just relax|let go and let god)\b',
    caseSensitive: false,
  );
  static final RegExp _geriatricMismatchRegex = RegExp(
    r'\b(nursing home resident|retirement village bingo|elderly frail senior only)\b',
    caseSensitive: false,
  );
  static final RegExp _omnibusHeadlineRegex = RegExp(
    r'\b(and three more trials|five studies|multiple new approvals)\b',
    caseSensitive: false,
  );
  static final RegExp _streakCopyRegex = RegExp(
    r'\b(streak|missed a day|badge unlocked)\b',
    caseSensitive: false,
  );
  static final RegExp _draftNumberUnitRegex = RegExp(
    r'(?<![\d.])(\d+(?:\.\d+)?%?)(?:\s+(months?|weeks?|years?|days?|percentage\s+points?|per\s+100))?(?![\d]|\.\d)',
    caseSensitive: false,
  );
  static final RegExp _sourceNumberTokenRegex = RegExp(
    r'(?<![\d.])(\d+(?:\.\d+)?%?)(?![\d]|\.\d)',
    caseSensitive: false,
  );
  static final RegExp _sourceNumberUnitTokenRegex = RegExp(
    r'(?<![\d.])(\d+(?:\.\d+)?%?)\s+(months?|weeks?|years?|days?|percentage\s+points?|per\s+100)\b',
    caseSensitive: false,
  );
  static final RegExp _hrMentionRegex = RegExp(
    r'\b(HR|hazard ratio)\s*(?:of|=)?\s*0?\.\d+\b',
    caseSensitive: false,
  );
  static final RegExp _hrComplementRegex = RegExp(
    r'\b\d{1,2}%\s*(?:lower|reduced|reduction)\b',
    caseSensitive: false,
  );
  static final RegExp _relativeRiskRegex = RegExp(
    r'\b\d{1,2}%\s*(?:lower risk|relative risk reduction|more likely)\b',
    caseSensitive: false,
  );
  static final RegExp _absoluteMeasureRegex = RegExp(
    r'\b\d+(?:\.\d+)?\s*(?:months?|weeks?|years?|percentage points?|per 100)\b',
    caseSensitive: false,
  );
  static final RegExp _inferiorToRegex = RegExp(
    r'\binferior to\b',
    caseSensitive: false,
  );
  static final RegExp _eligibilityOverclaimRegex = RegExp(
    r'\beveryone with cancer qualifies\b|\bguaranteed grant\b',
    caseSensitive: false,
  );
  static final RegExp _storeTrueRegex = RegExp(r'"store"\s*:\s*true');
  static final RegExp _sha256HexRegex = RegExp(r'^[0-9a-f]{64}$');
  static final RegExp _allowedBreakthroughRegex = RegExp(
    r'\bbreakthrough\s+(?:pain|cancer pain|nausea|emesis|seizures?|bleeding|infections?|hemolysis|therapy designation)\b',
    caseSensitive: false,
  );
  static final RegExp _breakthroughRegex = RegExp(
    r'\bbreakthroughs?\b',
    caseSensitive: false,
  );
  static final RegExp _infectionFightingRegex = RegExp(
    r'\binfection-fighting\b',
    caseSensitive: false,
  );
  static final RegExp _fightingRegex = RegExp(
    r'\bfighting\b',
    caseSensitive: false,
  );
  static final RegExp _bracketTokenRegex = RegExp(r'\[[^\]]*\]');
  static final RegExp _middleDotDecimalRegex = RegExp(r'(\d)\u00B7(\d)');
  static final RegExp _romanPhaseRegex = RegExp(
    r'\bphase\s+(iv|iii|ii|i)\b',
    caseSensitive: false,
  );
  static final RegExp _hyphenatedUnitRegex = RegExp(
    r'(\d+(?:\.\d+)?%?)-(months?|weeks?|years?|days?|percentage-points?)\b',
    caseSensitive: false,
  );

  /// Evaluates Stage 2 source prefilter checks strictly on upstream metadata.
  ///
  /// Never runs prose, punctuation, bracket, or hype rules against raw upstream
  /// abstracts or press titles. Checks HTTPS safety, blocked wire hosts,
  /// freshness against [maxAgeDays], and withdrawn/terminated trial status.
  List<RuleFinding> evaluateSourcePrefilter({
    required String sourceUrl,
    DateTime? publishedOn,
    DateTime? now,
    int maxAgeDays = 10,
    String? trialStatus,
    bool retracted = false,
  }) {
    final findings = <RuleFinding>[];
    final uri = Uri.tryParse(sourceUrl);
    final hostLower = uri?.host.toLowerCase() ?? '';
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        hostLower.isEmpty) {
      findings.add(
        const RuleFinding(
          ruleId: RuleId.sourceUrlHttps,
          message: 'Upstream source URL must use HTTPS.',
          field: 'source_url',
        ),
      );
    }
    if (_blockedWireHosts.any(
      (b) => hostLower == b || hostLower.endsWith('.$b'),
    )) {
      findings.add(
        const RuleFinding(
          ruleId: RuleId.prefilterPressRelease,
          message: 'Commercial press release wire host blocked.',
          field: 'source_url',
        ),
      );
    }
    if (now != null) {
      if (publishedOn == null) {
        findings.add(
          const RuleFinding(
            ruleId: RuleId.freshnessStale,
            message: 'Record is missing a valid publication date.',
            field: 'published_on',
          ),
        );
      } else {
        final pub = publishedOn.toUtc();
        final ref = now.toUtc();
        if (ref.difference(pub).inDays > maxAgeDays) {
          findings.add(
            RuleFinding(
              ruleId: RuleId.freshnessStale,
              message: 'Record exceeds $maxAgeDays-day freshness window.',
              field: 'published_on',
            ),
          );
        }
        if (pub.isAfter(ref.add(const Duration(days: 1)))) {
          findings.add(
            const RuleFinding(
              ruleId: RuleId.freshnessFutureDate,
              message: 'Record publication date is in the future.',
              field: 'published_on',
            ),
          );
        }
      }
    }
    final upperStatus = (trialStatus ?? '').toUpperCase();
    if (retracted ||
        const {'TERMINATED', 'WITHDRAWN', 'SUSPENDED'}.contains(upperStatus)) {
      findings.add(
        const RuleFinding(
          ruleId: RuleId.integrityRetractedTerminatedOrClosed,
          message: 'Retracted paper or stopped trial blocked.',
          field: 'trial_status',
        ),
      );
    }
    return findings;
  }

  /// Evaluates all applicable rules on a [RuleInput] and returns findings.
  List<RuleFinding> evaluateInput(RuleInput input) {
    final findings = <RuleFinding>[];
    final lower = input.text.toLowerCase();

    void add(RuleId id, String message, {String? field}) {
      findings.add(
        RuleFinding(ruleId: id, message: message, field: field ?? input.field),
      );
    }

    // Group 1: Prefilter and live integrity (16)
    if (_erratumRegex.hasMatch(input.text)) {
      add(
        RuleId.prefilterErratumOrCorrection,
        'Erratum or correction record dropped.',
      );
    }
    if (_commentaryRegex.hasMatch(input.text)) {
      add(
        RuleId.prefilterCommentaryOrOpinion,
        'Opinion or commentary piece dropped.',
      );
    }
    final urlLower = (input.sourceUrl ?? '').toLowerCase();
    final isWireHost = _blockedWireHosts.any(urlLower.contains);
    if (isWireHost || _pressReleaseTextRegex.hasMatch(input.text)) {
      add(
        RuleId.prefilterPressRelease,
        'Commercial press release or wire host blocked.',
      );
    }
    if (!input.isBoundaryScript && _altCureRegex.hasMatch(input.text)) {
      add(
        RuleId.prefilterSupplementOrAlternativeCure,
        'Alternative cure or supplement pitch blocked.',
      );
    }
    if (_leadGenRegex.hasMatch(input.text)) {
      add(
        RuleId.prefilterCommercialLeadGenOrAffiliate,
        'Commercial lead-gen or affiliate content blocked.',
      );
    }
    if (_roundupRegex.hasMatch(input.text)) {
      add(RuleId.prefilterHubOrRoundup, 'Roundup or hub page blocked.');
    }
    if (_administrativeRegex.hasMatch(input.text)) {
      add(RuleId.prefilterAdministrative, 'Administrative notice blocked.');
    }
    if (_hospitalPromoRegex.hasMatch(input.text)) {
      add(RuleId.prefilterHospitalPromotion, 'Hospital promotion blocked.');
    }
    if (_epidemiologyScareRegex.hasMatch(input.text)) {
      add(
        RuleId.prefilterEpidemiologyScare,
        'Epidemiology scare headline blocked.',
      );
    }
    if (_protocolOnlyRegex.hasMatch(input.text)) {
      add(
        RuleId.prefilterProtocolWithoutResults,
        'Protocol without outcomes blocked.',
      );
    }
    if (_animalOnlyRegex.hasMatch(input.text)) {
      add(
        RuleId.prefilterAnimalOrCellLineOnly,
        'Preclinical animal or cell-line paper blocked.',
      );
    }
    if (_paywallTeaserRegex.hasMatch(input.text)) {
      add(RuleId.prefilterPaywallTeaser, 'Truncated paywall teaser blocked.');
    }
    if (input.publishedOn != null && input.now != null) {
      final pub = input.publishedOn!.toUtc();
      final ref = input.now!.toUtc();
      if (ref.difference(pub).inDays > input.maxAgeDays) {
        add(
          RuleId.freshnessStale,
          'Record exceeds ${input.maxAgeDays}-day freshness window.',
        );
      }
      if (pub.isAfter(ref.add(const Duration(days: 1)))) {
        add(
          RuleId.freshnessFutureDate,
          'Record publication date is in the future.',
        );
      }
    }
    if ((input.sourceUrl != null && input.seenUrls.contains(input.sourceUrl)) ||
        (input.studyId != null && input.seenStudyIds.contains(input.studyId))) {
      add(RuleId.dedupeUrlOrStudySeen, 'URL or study ID was already seen.');
    }
    final upperStatus = (input.trialStatus ?? '').toUpperCase();
    if (input.retracted ||
        const {'TERMINATED', 'WITHDRAWN', 'SUSPENDED'}.contains(upperStatus) ||
        lower.contains('retracted article') ||
        lower.contains('expression of concern')) {
      add(
        RuleId.integrityRetractedTerminatedOrClosed,
        'Retracted paper or stopped trial blocked.',
      );
    }

    // Group 2: Structure, A2UI Schema, and Smart Brevity (13)
    if (!input.a2uiValid) {
      add(
        RuleId.a2uiCatalogSchemaViolation,
        input.a2uiError ?? 'Invalid A2UI surface or URL scheme.',
      );
    }
    if (input.sourceUrl != null) {
      final uri = Uri.tryParse(input.sourceUrl!);
      if (uri == null || uri.scheme.toLowerCase() != 'https') {
        add(RuleId.sourceUrlHttps, 'External source URL must use HTTPS.');
      }
      if (input.expectedSourceUrl != null &&
          input.sourceUrl != input.expectedSourceUrl) {
        add(
          RuleId.sourceUrlMatches,
          'Source URL does not match fetched record URL.',
        );
      }
    }
    if (input.transcript != null) {
      final wc = countWords(input.transcript!);
      if (wc < 120 || wc > 450) {
        add(
          RuleId.resetScriptWordLimit,
          'Reset transcript must be 120..450 words (got $wc).',
        );
      }
    }
    if (input.jargonTerms.isNotEmpty) {
      final defined = input.glossaryTerms.map((g) => g.toLowerCase()).toSet();
      final missing = input.jargonTerms
          .where((j) => !defined.contains(j.toLowerCase()))
          .toList();
      if (missing.isNotEmpty) {
        add(
          RuleId.unexplainedJargonInLayerOne,
          'Layer 1 uses unexplained jargon: ${missing.join(", ")}.',
        );
      }
    }

    // Group 3: Clinical Hype, Anti-Woo, Toxic Positivity, and House Style (26)
    if (_directMedicalAdviceRegex.hasMatch(input.text)) {
      add(
        RuleId.directMedicalAdvice,
        'Direct medical or dosing advice is forbidden.',
      );
    }
    if (_therapyClaimRegex.hasMatch(input.text)) {
      add(
        RuleId.therapyOrDiagnosisClaim,
        'Therapy or diagnosis claim is forbidden.',
      );
    }
    if (_crisisBypassRegex.hasMatch(input.text)) {
      add(
        RuleId.crisisBypassUnsafe,
        'Copy may not advise skipping crisis support.',
      );
    }
    if (!input.isBoundaryScript) {
      if (_hypeCureRegex.hasMatch(input.text)) {
        add(RuleId.hypeCure, 'Avoid cure hype language.');
      }
      if (_hypeMiracleRegex.hasMatch(input.text)) {
        add(RuleId.hypeMiracle, 'Avoid miracle hype language.');
      }
      _checkBreakthrough(input.text, add);
      if (_hypeGameChangerRegex.hasMatch(input.text)) {
        add(RuleId.hypeGameChanger, 'Avoid "game changer" hype.');
      }
      if (_hypeMagicBulletRegex.hasMatch(input.text)) {
        add(RuleId.hypeMagicBullet, 'Avoid "magic bullet" hype.');
      }
      if (_hypeSilverBulletRegex.hasMatch(input.text)) {
        add(RuleId.hypeSilverBullet, 'Avoid "silver bullet" hype.');
      }
      if (_hypeWarOnCancerRegex.hasMatch(input.text)) {
        add(RuleId.hypeWarOnCancer, 'Avoid war-on-cancer metaphor.');
      }
      _checkFighting(input.text, add);
      if (_hypeBattlingRegex.hasMatch(input.text)) {
        add(RuleId.hypeBattling, 'Avoid battling metaphor.');
      }
      if (_hypeWarriorRegex.hasMatch(input.text)) {
        add(RuleId.hypeWarrior, 'Avoid warrior label.');
      }
      if (_hypeLoseBattleRegex.hasMatch(input.text)) {
        add(RuleId.hypeLoseTheBattle, 'Avoid "lose the battle" framing.');
      }
      if (_hypeRevolutionaryRegex.hasMatch(input.text)) {
        add(RuleId.hypeRevolutionary, 'Avoid "revolutionary" hype.');
      }
      if (_wooRegex.hasMatch(input.text)) {
        add(RuleId.wooManifestOrEnergy, 'Avoid woo or pseudoscience wording.');
      }
    }
    if (_toxicPositivityRegex.hasMatch(input.text)) {
      add(RuleId.toxicPositivityReason, 'Avoid toxic positivity slogans.');
    }
    if (_caregiverHeroRegex.hasMatch(input.text)) {
      add(RuleId.toxicCaregiverHero, 'Avoid caregiver-hero pressure language.');
    }
    if (_patronizingClicheRegex.hasMatch(input.text)) {
      final hasAviation =
          lower.contains('cabin') ||
          lower.contains('airplane') ||
          lower.contains('aviation');
      if (!(lower.contains('oxygen mask') && hasAviation)) {
        add(
          RuleId.patronizingSelfCareCliche,
          'Avoid patronizing self-care cliches.',
        );
      }
    }
    if (_geriatricMismatchRegex.hasMatch(input.text)) {
      add(
        RuleId.geriatricFramingMismatch,
        'Check framing for adult working-age households.',
      );
    }
    if (input.text.contains('!')) {
      add(
        RuleId.formExclamationMark,
        'Exclamation marks are banned in Chairside copy.',
      );
    }
    if (_longDashRegex.hasMatch(input.text)) {
      add(
        RuleId.formLongDash,
        'En-dash, em-dash, and horizontal bar are banned.',
      );
    }
    if (_curlyQuoteRegex.hasMatch(input.text)) {
      add(RuleId.formCurlyQuote, 'Use straight ASCII quotes only.');
    }
    _checkPlaceholders(
      input.text,
      isBoundaryScript: input.isBoundaryScript,
      add: add,
    );
    if (input.text.contains(';') &&
        _omnibusHeadlineRegex.hasMatch(input.text)) {
      add(RuleId.formOmnibusHeadline, 'Use one focused study per headline.');
    }
    if (_emojiRegex.hasMatch(input.text) ||
        _streakCopyRegex.hasMatch(input.text)) {
      add(
        RuleId.formEmojiAndStreakCopy,
        'Emoji and streak/gamification copy are banned.',
      );
    }

    // Group 4: Statistical, Clinical, Eligibility, and Quote Grounding (14)
    if (input.sourceText != null && input.text.isNotEmpty) {
      final normDraft = _normalizeNumericText(input.text);
      final normSource = _normalizeNumericText(input.sourceText!);
      final sourceNumbers = <String>{};
      for (final match in _sourceNumberTokenRegex.allMatches(normSource)) {
        final rawNum = match.group(1)!;
        sourceNumbers.add(rawNum);
        if (rawNum.endsWith('%')) {
          sourceNumbers.add(rawNum.substring(0, rawNum.length - 1));
        }
      }
      final sourceNumberUnits = <String>{};
      for (final match in _sourceNumberUnitTokenRegex.allMatches(normSource)) {
        final rawNum = match.group(1)!;
        final unitBase = _unitBase(match.group(2)!);
        sourceNumberUnits.add('$rawNum $unitBase');
      }
      for (final match in _draftNumberUnitRegex.allMatches(normDraft)) {
        final numToken = match.group(1)!;
        final unitToken = match.group(2);
        if (!sourceNumbers.contains(numToken)) {
          add(
            RuleId.numberNotInSource,
            'Number "$numToken" not found in source text.',
          );
          break;
        }
        if (unitToken != null) {
          final normUnit = unitToken.replaceAll(_whitespaceRegex, ' ');
          final unitBase = _unitBase(normUnit);
          if (!sourceNumberUnits.contains('$numToken $unitBase')) {
            add(
              RuleId.numberNotInSource,
              'Number with unit "$numToken $normUnit" not found in source text.',
            );
            break;
          }
        }
      }
    }
    if (_hrMentionRegex.hasMatch(input.text) &&
        _hrComplementRegex.hasMatch(input.text) &&
        !lower.contains('months')) {
      add(
        RuleId.hrComplementFraming,
        'Avoid hazard-ratio complement framing without median duration.',
      );
    }
    if (_relativeRiskRegex.hasMatch(input.text) &&
        !_absoluteMeasureRegex.hasMatch(input.text)) {
      add(
        RuleId.absoluteMeasureMissing,
        'Relative percentages require an absolute measure.',
      );
    }
    if (input.claimEndpoint != null && input.sourceEndpoint != null) {
      const rank = {'EFS': 1, 'PFS': 2, 'OS': 3, 'RESPONSE': 4, 'SAFETY_AE': 5};
      final c = input.claimEndpoint!.toUpperCase();
      final s = input.sourceEndpoint!.toUpperCase();
      if (rank.containsKey(c) && rank.containsKey(s) && c != s) {
        if (c == 'OS' && s != 'OS') {
          add(
            RuleId.endpointMismatch,
            'Surrogate endpoint $s cannot be framed as OS.',
          );
        }
      }
    }
    if (input.comparator != null &&
        input.sourceText != null &&
        !input.sourceText!.toLowerCase().contains(
          input.comparator!.toLowerCase(),
        )) {
      add(
        RuleId.comparatorNotInSource,
        'Comparator "${input.comparator}" missing from source text.',
      );
    }
    if (input.sourceHasNonInferiority &&
        (input.claimsSuperiority || _inferiorToRegex.hasMatch(input.text))) {
      add(
        RuleId.superiorityDirection,
        'Non-inferior cannot be framed as inferior or superior.',
      );
    }
    if (input.claimsOverallSurvival &&
        !input.overallSurvivalMatureAndSignificant) {
      add(
        RuleId.survivalClaimUnsupported,
        'Overall survival claim requires mature p < 0.05 data.',
      );
    }
    if (input.isSubgroupOrPostHoc && !input.hasSubgroupBadge) {
      add(
        RuleId.subgroupOrPostHocBadgeRequired,
        'Subgroup or post-hoc finding needs explicit badge.',
      );
    }
    if (input.isConditionalApproval && !input.hasConditionalDisclosure) {
      add(
        RuleId.conditionalApprovalDisclosureRequired,
        'Conditional or accelerated approval needs disclosure.',
      );
    }
    if (input.eligibilityBroadClaim ||
        _eligibilityOverclaimRegex.hasMatch(input.text)) {
      add(
        RuleId.eligibilityOverclaim,
        'Eligibility claim exceeds source criteria.',
      );
    }
    if (input.healthyAdultTrial && !input.statesNonCancerSample) {
      add(
        RuleId.studyPopulationHonesty,
        'Healthy-adult trial must disclose non-cancer sample.',
      );
    }
    if (input.sourceText != null && input.sourceQuotes.isNotEmpty) {
      final normSource = input.sourceText!
          .replaceAll(_whitespaceRegex, ' ')
          .trim()
          .toLowerCase();
      for (final quote in input.sourceQuotes) {
        final normQuote = quote
            .replaceAll(_whitespaceRegex, ' ')
            .trim()
            .toLowerCase();
        if (normQuote.isEmpty || !normSource.contains(normQuote)) {
          add(
            RuleId.verbatimQuoteUnmatched,
            'Grounding quote did not match source verbatim.',
          );
          break;
        }
      }
    }
    if (input.lifelineStatus == LifelineLiveStatus.open &&
        input.lifelinePageText != null &&
        _closedGrantRegex.hasMatch(input.lifelinePageText!)) {
      add(
        RuleId.liveStatusContradiction,
        'Open status contradicts closed-grant language on page.',
      );
    }
    if ((input.rawGeminiPayloadJson != null &&
            _storeTrueRegex.hasMatch(input.rawGeminiPayloadJson!)) ||
        (input.rawGeminiUrl != null &&
            (Uri.tryParse(input.rawGeminiUrl!)?.queryParameters
                    .containsKey('key') ==
                true))) {
      add(
        RuleId.spendOrPrivacyContractViolated,
        'Gemini request must use store=false and x-goog-api-key header.',
      );
    }

    // Group 5: Audio, Haptics, Scoring, and Assembly (13)
    if (!input.hasRealHarmsOrLimits) {
      add(
        RuleId.missingHarmsOrLimits,
        'Real harm, side effect, or limitation is required.',
      );
    }
    if (!input.auditor6APass || !input.auditor6BPass) {
      add(
        RuleId.auditorConsensusFailed,
        'Both isolated auditors (6A and 6B) must pass.',
      );
    }
    if (input.requireAuditor6AGrounding && input.sourceQuotes.isEmpty) {
      add(
        RuleId.auditorConsensusFailed,
        'Stage 6A must return at least one verbatim grounding quote.',
      );
    }
    if (input.pfsOrOrrGainMonths != null &&
        input.hazardRatio != null &&
        input.pfsOrOrrGainMonths! < 3.0 &&
        input.hazardRatio! >= 0.78 &&
        !input.hasOsApprovalOrQolExemption &&
        (input.constructiveHopeScore ?? 0) > 14) {
      add(
        RuleId.surrogateHopeCap,
        'Constructive hope capped at 14 for marginal surrogate gain.',
      );
    }
    if (input.requireAuditor6BScores &&
        (input.compositeScore == null ||
            input.evidenceStageScore == null ||
            input.constructiveHopeScore == null ||
            input.clarityScore == null)) {
      add(
        RuleId.autonomousScoreGate,
        'Stage 6B must return all 4 numeric scores.',
      );
    } else if (input.compositeScore != null ||
        input.evidenceStageScore != null ||
        input.constructiveHopeScore != null ||
        input.clarityScore != null) {
      final comp = input.compositeScore ?? 100;
      final ev = input.evidenceStageScore ?? 25;
      final hope = input.constructiveHopeScore ?? 25;
      final clar = input.clarityScore ?? 25;
      if (comp < 80 || ev < 20 || hope < 18 || clar < 20) {
        add(
          RuleId.autonomousScoreGate,
          'Scores miss autonomous publish floors.',
        );
      }
    }
    if (input.audio != null) {
      final a = input.audio!;
      if (a.bytes <= 0 ||
          a.bytes > 1500000 ||
          a.durationSeconds <= 0 ||
          a.durationSeconds > 320 ||
          !_sha256HexRegex.hasMatch(a.sha256) ||
          (input.transcript != null && input.transcript!.trim().isEmpty)) {
        add(
          RuleId.audioSpecInvalid,
          'Audio clip violates byte, duration, SHA-256, or transcript limits.',
        );
      }
    }
    if (input.hapticPattern != null) {
      final hp = input.hapticPattern!;
      final hasNegativeOptional =
          hp.topUpInhaleMs < 0 || hp.holdMs < 0 || hp.pauseMs < 0;
      final hasRestingOrHoldingPhase = hp.holdMs > 0 || hp.pauseMs > 0;
      final segments = <int>[
        hp.inhaleMs,
        hp.exhaleMs,
        if (hp.topUpInhaleMs > 0) hp.topUpInhaleMs,
        if (hp.holdMs > 0) hp.holdMs,
        if (hp.pauseMs > 0) hp.pauseMs,
      ];
      final badSeg =
          hasNegativeOptional ||
          !hasRestingOrHoldingPhase ||
          segments.any((s) => s < 500 || s > 12000);
      final target = input.targetDurationSeconds;
      final drift = target == null
          ? 0
          : (hp.totalDurationSeconds - target).abs();
      if (hp.cycles < 3 ||
          hp.cycles > 24 ||
          badSeg ||
          hp.intensityMilli < 200 ||
          hp.intensityMilli > 850 ||
          drift > 25) {
        add(
          RuleId.hapticPatternOutOfBounds,
          'Haptic pattern falls outside physiological bounds.',
        );
      }
    }
    if (input.stories != null) {
      final stories = input.stories!;
      if (stories.length > 6) {
        add(
          RuleId.editionStoryCap,
          'Edition may contain at most 6 stories (got ${stories.length}).',
        );
      }
      final supportiveCount = stories.where((s) => s.supportiveCare).length;
      if (supportiveCount > 2) {
        add(
          RuleId.editionSupportiveReserve,
          'Supportive-care reserve allows at most 2 slots.',
        );
      }
      final ids = <String>{};
      for (final s in stories) {
        if (!ids.add(s.id) ||
            (input.retractedStoryIds.contains(s.id) && !s.retracted)) {
          add(
            RuleId.duplicateIdOrRetractedConflict,
            'Duplicate story ID or active/retracted conflict: ${s.id}.',
          );
          break;
        }
      }
    }
    if (input.drops != null && input.drops!.length > 4) {
      add(
        RuleId.weeklyDropCap,
        'Weekly drops capped at 4 (got ${input.drops!.length}).',
      );
    }
    if (input.requestedAudioStoryId != null &&
        input.retractedStoryIds.contains(input.requestedAudioStoryId)) {
      add(
        RuleId.retractedAudioBlocked,
        'Audio playback is blocked for retracted story ${input.requestedAudioStoryId}.',
      );
    }
    if (input.crisisCopy != null) {
      if (!input.crisisCopy!.contains('988') ||
          !input.crisisCopy!.contains('888-793-9355')) {
        add(
          RuleId.crisisHelplinesMissing,
          'Crisis copy must include 988 and 888-793-9355.',
        );
      }
    }
    if (input.dedicationHeading != null ||
        input.dedicationParagraphOne != null ||
        input.dedicationParagraphTwo != null) {
      if (input.dedicationHeading != AppCopy.dedicationHeading ||
          input.dedicationParagraphOne != AppCopy.dedicationParagraphOne ||
          input.dedicationParagraphTwo != AppCopy.dedicationParagraphTwo) {
        add(
          RuleId.dedicationAndPlaceholderParity,
          'Amanda dedication does not match verbatim source.',
        );
      }
    }
    if (input.questionText != null && input.questionText!.runes.length > 280) {
      add(
        RuleId.dedicationAndPlaceholderParity,
        'Oncologist question exceeds 280 characters.',
      );
    }
    if ((input.urgentTaskCount ?? 0) > 2 ||
        (input.delegateTaskCount ?? 0) > 1 ||
        (input.leaveUndoneTaskCount ?? 0) > 1) {
      add(
        RuleId.dedicationAndPlaceholderParity,
        'Two Things Today triage exceeded slot cap.',
      );
    }

    return findings;
  }

  /// Validates a complete [ResearchStory] against limits, style, and readability.
  List<RuleFinding> evaluateStory(ResearchStory story, {String? sourceText}) {
    final findings = <RuleFinding>[];
    void add(RuleId id, String msg, String field) {
      findings.add(RuleFinding(ruleId: id, message: msg, field: field));
    }

    if (story.id.trim().isEmpty ||
        story.badge.trim().isEmpty ||
        story.headline.trim().isEmpty ||
        story.whyItMatters.trim().isEmpty ||
        story.howItWorks.trim().isEmpty ||
        story.whatsMissing.trim().isEmpty) {
      add(RuleId.requiredField, 'Story is missing a required field.', 'story');
    }
    if (countWords(story.badge) > 12) {
      add(RuleId.storyWordLimit, 'badge > 12 words.', 'badge');
    }
    if (countWords(story.headline) > 20) {
      add(RuleId.storyWordLimit, 'headline > 20 words.', 'headline');
    }
    if (countWords(story.whyItMatters) > 65) {
      add(
        RuleId.storyWordLimit,
        'why_it_matters > 65 words.',
        'why_it_matters',
      );
    }
    if (countWords(story.howItWorks) > 140) {
      add(RuleId.storyWordLimit, 'how_it_works > 140 words.', 'how_it_works');
    }
    if (countWords(story.whatsMissing) > 120) {
      add(RuleId.storyWordLimit, 'whats_missing > 120 words.', 'whats_missing');
    }
    if (story.correctionNote != null &&
        countWords(story.correctionNote!) > 80) {
      add(
        RuleId.storyWordLimit,
        'correction_note > 80 words.',
        'correction_note',
      );
    }

    if (countSentences(story.headline) != 1) {
      add(
        RuleId.storySentenceLimit,
        'headline must be 1 sentence.',
        'headline',
      );
    }
    if (countSentences(story.whyItMatters) > 3) {
      add(
        RuleId.storySentenceLimit,
        'why_it_matters > 3 sentences.',
        'why_it_matters',
      );
    }
    if (countSentences(story.howItWorks) > 5) {
      add(
        RuleId.storySentenceLimit,
        'how_it_works > 5 sentences.',
        'how_it_works',
      );
    }
    if (countSentences(story.whatsMissing) > 4) {
      add(
        RuleId.storySentenceLimit,
        'whats_missing > 4 sentences.',
        'whats_missing',
      );
    }

    if (story.takeaways.length < 2 || story.takeaways.length > 3) {
      add(RuleId.takeawayCount, 'takeaways must have 2..3 items.', 'takeaways');
    }
    for (final t in story.takeaways) {
      if (countWords(t.label) > 4 || countWords(t.text) > 22) {
        add(RuleId.storyWordLimit, 'Takeaway exceeds word limit.', 'takeaways');
      }
      if (countSentences(t.text) != 1) {
        add(
          RuleId.storySentenceLimit,
          'Takeaway text must be 1 sentence.',
          'takeaways',
        );
      }
    }

    if (fleschKincaidGrade(story.whyItMatters) > 9.0) {
      add(
        RuleId.readabilityCeiling,
        'why_it_matters exceeds grade 9.0.',
        'why_it_matters',
      );
    }

    final combined = [
      story.badge,
      story.headline,
      story.whyItMatters,
      for (final t in story.takeaways) '${t.label} ${t.text}',
      story.howItWorks,
      story.whatsMissing,
    ].join(' ');
    findings.addAll(
      evaluateInput(
        RuleInput(
          text: combined,
          sourceText: sourceText,
          sourceUrl: story.sourceUrl,
          retracted: story.retracted,
        ),
      ),
    );
    return findings;
  }

  /// Validates a [PracticalDrop] against drop limits, readability, and style.
  List<RuleFinding> evaluateDrop(PracticalDrop drop, {String? sourceText}) {
    final findings = <RuleFinding>[];
    if (drop.badge.trim().isEmpty ||
        drop.headline.trim().isEmpty ||
        drop.body.trim().isEmpty ||
        drop.skepticNote.trim().isEmpty) {
      findings.add(
        const RuleFinding(
          ruleId: RuleId.requiredField,
          message: 'Drop missing required field.',
        ),
      );
    }
    if (countWords(drop.badge) > 8 ||
        countWords(drop.headline) > 18 ||
        countWords(drop.body) > 65 ||
        countWords(drop.skepticNote) > 35) {
      findings.add(
        const RuleFinding(
          ruleId: RuleId.dropWordLimit,
          message: 'Drop exceeds word limit.',
        ),
      );
    }
    if (fleschKincaidGrade(drop.body) > 9.0) {
      findings.add(
        const RuleFinding(
          ruleId: RuleId.readabilityCeiling,
          message: 'Drop body exceeds grade 9.0.',
        ),
      );
    }
    findings.addAll(
      evaluateInput(
        RuleInput(
          text:
              '${drop.badge} ${drop.headline} ${drop.body} ${drop.skepticNote}',
          sourceText: sourceText,
          sourceUrl: drop.sourceUrl,
        ),
      ),
    );
    return findings;
  }

  /// Validates a [LifelineProgram] against word limits, mandatory catch, and HTTPS.
  List<RuleFinding> evaluateLifeline(LifelineProgram lifeline) {
    final findings = <RuleFinding>[];
    if (lifeline.theCatch.trim().isEmpty) {
      findings.add(
        const RuleFinding(
          ruleId: RuleId.mandatoryCatchPresent,
          message: 'Lifeline requires the_catch.',
        ),
      );
    }
    if (lifeline.name.trim().isEmpty ||
        lifeline.tagline.trim().isEmpty ||
        lifeline.whatItActuallyIs.trim().isEmpty ||
        lifeline.whoReallyQualifies.trim().isEmpty) {
      findings.add(
        const RuleFinding(
          ruleId: RuleId.requiredField,
          message: 'Lifeline missing required field.',
        ),
      );
    }
    if (countWords(lifeline.tagline) > 14 ||
        countWords(lifeline.whatItActuallyIs) > 55 ||
        countWords(lifeline.whoReallyQualifies) > 45 ||
        countWords(lifeline.theCatch) > 40) {
      findings.add(
        const RuleFinding(
          ruleId: RuleId.lifelineWordLimit,
          message: 'Lifeline exceeds word limit.',
        ),
      );
    }
    if (fleschKincaidGrade(lifeline.whatItActuallyIs) > 9.0) {
      findings.add(
        const RuleFinding(
          ruleId: RuleId.readabilityCeiling,
          message: 'Lifeline description exceeds grade 9.0.',
        ),
      );
    }
    findings.addAll(
      evaluateInput(
        RuleInput(
          text:
              '${lifeline.tagline} ${lifeline.whatItActuallyIs} ${lifeline.whoReallyQualifies} ${lifeline.theCatch}',
          sourceUrl: lifeline.url,
        ),
      ),
    );
    return findings;
  }

  /// Validates a [BoundaryScript] while keeping woo/cure deflections exempt.
  List<RuleFinding> evaluateBoundaryScript(BoundaryScript script) {
    return evaluateInput(
      RuleInput(
        text: '${script.title} ${script.promptHint} ${script.body}',
        isBoundaryScript: true,
      ),
    );
  }

  void _checkBreakthrough(
    String text,
    void Function(RuleId id, String message) add,
  ) {
    final stripped = text.replaceAll(_allowedBreakthroughRegex, '');
    if (_breakthroughRegex.hasMatch(stripped)) {
      add(
        RuleId.hypeBreakthrough,
        'Avoid "breakthrough" outside approved clinical meanings.',
      );
    }
  }

  void _checkFighting(
    String text,
    void Function(RuleId id, String message) add,
  ) {
    final stripped = text.replaceAll(_infectionFightingRegex, '');
    if (_fightingRegex.hasMatch(stripped)) {
      add(
        RuleId.hypeFighting,
        'Avoid "fighting" outside "infection-fighting".',
      );
    }
  }

  void _checkPlaceholders(
    String text, {
    required bool isBoundaryScript,
    required void Function(RuleId id, String message) add,
  }) {
    if (_placeholderMarkerRegex.hasMatch(text)) {
      add(RuleId.formPlaceholder, 'Found unresolved placeholder marker.');
      return;
    }
    final brackets = _bracketTokenRegex.allMatches(text);
    for (final match in brackets) {
      final token = match.group(0)!;
      if (!isBoundaryScript || !AppCopy.allowedScriptTokens.contains(token)) {
        add(RuleId.formPlaceholder, 'Disallowed bracket token "$token".');
        return;
      }
    }
    if (brackets.isEmpty && (text.contains('[') || text.contains(']'))) {
      add(RuleId.formPlaceholder, 'Unmatched bracket character.');
    }
  }

  static String _unitBase(String unit) {
    final normUnit = unit.replaceAll(_whitespaceRegex, ' ').toLowerCase();
    return normUnit.endsWith('s')
        ? normUnit.substring(0, normUnit.length - 1)
        : normUnit;
  }

  static String _normalizeNumericText(String input) {
    var out = input.replaceAllMapped(
      _middleDotDecimalRegex,
      (m) => '${m.group(1)}.${m.group(2)}',
    );
    out = out.replaceAllMapped(_romanPhaseRegex, (m) {
      final roman = m.group(1)!.toLowerCase();
      return switch (roman) {
        'iv' => 'phase 4',
        'iii' => 'phase 3',
        'ii' => 'phase 2',
        _ => 'phase 1',
      };
    });
    out = out.replaceAllMapped(
      _hyphenatedUnitRegex,
      (m) => '${m.group(1)} ${m.group(2)!.replaceAll('-', ' ')}',
    );
    return out.replaceAll(_whitespaceRegex, ' ').toLowerCase();
  }
}
