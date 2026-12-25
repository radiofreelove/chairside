/// The shared brain of Chairside.
///
/// Wire models, signature checks, spend math, editorial rules, design tokens,
/// the reader state machine, and code generation all live here. Nothing in
/// this library touches the network.
library;

export 'src/crypto/ed25519.dart';
export 'src/crypto/edition_keyring.dart';
export 'src/crypto/edition_verifier.dart';
export 'src/crypto/encoding.dart';
export 'src/crypto/trusted_keys.dart';
export 'src/design/app_copy.dart';
export 'src/design/app_links.dart';
export 'src/design/color.dart';
export 'src/design/design_tokens.dart';
export 'src/design/house_style.dart' hide curlyQuotePattern, longDashPattern;
export 'src/design/line_icons.dart';
export 'src/design/pane_drawings.dart';
export 'src/design/token_validator.dart';
export 'src/enums/evidence_labels.dart';
export 'src/enums/wire_enums.dart';
export 'src/model/calendar_date.dart' hide utcEpochSecond;
export 'src/model/corrections_log.dart';
export 'src/model/edition.dart';
export 'src/model/edition_format_exception.dart';
export 'src/model/json_object.dart';
export 'src/model/signed_edition_envelope.dart';
export 'src/model/source_registry.dart';
export 'src/model/story.dart';
export 'src/model/wire_patterns.dart';
export 'src/reader/comparison.dart';
export 'src/reader/dates.dart';
export 'src/reader/edition_deck.dart';
export 'src/reader/model_names.dart';
export 'src/reader/notices.dart';
export 'src/reader/reader_state.dart';
export 'src/reader/reader_state_machine.dart';
export 'src/reader/visit_prep.dart';
export 'src/rules/badge.dart';
export 'src/rules/balance.dart';
export 'src/rules/dedupe.dart';
export 'src/rules/doubt.dart';
export 'src/rules/draft_check.dart' hide checkDraftWithContext;
export 'src/rules/edition.dart';
export 'src/rules/endpoints.dart'
    hide
        attributeEndpointsForQuantities,
        checkEndpointsWithContext,
        sourceOutcomesFromParsed;
export 'src/rules/findings.dart';
export 'src/rules/freshness.dart';
export 'src/rules/grounding.dart' hide checkGroundingWithContext;
export 'src/rules/integrity.dart';
export 'src/rules/language.dart' hide checkLanguageWithSentences;
export 'src/rules/limits.dart' hide checkLimitsWithContext;
export 'src/rules/numbers.dart'
    hide
        checkNumbersWithContext,
        sourceNumbersContains,
        sourceNumbersFromParsed;
export 'src/rules/prefilter.dart';
export 'src/rules/quantities.dart';
export 'src/rules/quotes.dart';
export 'src/rules/request_contract.dart';
export 'src/rules/scoring.dart';
export 'src/rules/sentence.dart';
export 'src/rules/source_record.dart';
export 'src/rules/story_draft.dart';
export 'src/rules/survival.dart'
    hide checkSurvivalClaimsWithContext, provesLongerSurvivalWithContext;
export 'src/rules/text.dart';
export 'src/rules/trial_design.dart';
export 'src/rules/trial_registry_record.dart';
export 'src/spend/gemini_cost.dart';
export 'src/spend/spend_caps.dart';
