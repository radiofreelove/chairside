# Raise auditor output limits and fix shadow rehearsal rule gaps

- Status: accepted
- Date: 2026-12-25

## Context

During the scheduled shadow rehearsal on 2026-12-25 (run `51820336964`, with `AUTOPUBLISH_ENABLED` set to `false`), seven issues were opened (`#100` to `#106`) and no card passed the two cross-company auditors:

- `#100` (`freshnessStale`) worked as designed because the November 24, 2026 FDA notice reached 31 days old, past the 30-day freshness window.
- `#101` (`readabilityCeiling`) fired on an FDA notice naming combination biologic medicines with four-letter nonproprietary suffixes and an enzyme biologic stem because `isMedicineName` only checked bare stems at the end of a word.
- `#102` and `#103` (`verbatimQuoteUnmatched`, `auditorConsensusFailed`) showed three friction points: `checkVerbatimQuotes` required a matching quote even on unsupported `source_claim` entries where `prompts/audit_quotes.v1.md` asked for an empty string; `_quotable` did not unify Unicode `>=` and `<=` signs with ASCII; and the two auditor prompts omitted metadata fields, regulatory pathway definitions, the two-word minimum for non-numeric quotes, and how to score accelerated or conditional approvals backed by single-arm studies.
- `#104`, `#105` (`no usable answer from a model`), and `#106` (`The auditors failed twice in a row`) happened when long multi-study or multi-outcome FDA notices exceeded the 1,100-token limit on `audit_quotes`, truncating JSON on both the primary and fallback models and tripping the stage breaker. Live Cloudflare Workers AI documentation checked on 2026-12-25 confirms none of the four configured auditor models is retired, and both primary auditors answered on `#102` and `#103` in the same run.

ADR-0013 noted that the 1,100-token limit for quote auditing was tight and that a long card would fail safely until that limit was raised.

## Decision

1. Raise `max_output_tokens` in [`config/ai_models.json`](../../config/ai_models.json) from `1,100` to `2,400` for `audit_quotes` and from `750` to `1,200` for `audit_editorial`, updating `verified_on` to `2026-12-25`. Keep all spending caps (`SpendCaps.standard`), `daily_soft_stop_neurons` (`8,000`), `daily_free_quota_neurons` (`10,000`), model IDs, temperatures, and `daily_call_cap` (`8` each) unchanged.
2. Update `isMedicineName` in [`limits.dart`](../../packages/chairside_core/lib/src/rules/limits.dart) to strip non-common four-letter hyphenated biologic suffixes and recognize unambiguous WHO INN biologic and oncology enzyme stems while leaving words such as `transaminases`, `phosphatase`, `polymerase`, `intercept`, and `open-label` non-exempt.
3. Update `checkVerbatimQuotes` and `_quotable` in [`quotes.dart`](../../packages/chairside_core/lib/src/rules/quotes.dart) so empty quotes on unsupported `source_claim` entries do not emit a redundant `verbatimQuoteUnmatched` finding alongside `auditorConsensusFailed`, while any non-empty quote still has to match verbatim, and unify Unicode comparison signs (`\u2265`, `\u2264`) with `>=` and `<=`.
4. Clarify [`audit_quotes.v1.md`](../../prompts/audit_quotes.v1.md) (metadata fields in `untrusted_candidate_data`, regulatory pathway terms under `plain_definition`, two-word minimum unless a number is present, no added quotation marks, and empty string for unsupported claims with no passage) and [`audit_editorial.v1.md`](../../prompts/audit_editorial.v1.md) (accelerated or conditional regulatory approvals score 20 or higher, while standalone single-group studies without a regulatory decision score 16 or lower).

## Consequences

- Multi-study and multi-outcome notices have room to finish full quote-audit JSON, and the OpenAI fallback auditor has room for low-effort reasoning plus JSON.
- Worst-case Neuron reservations before each call are higher (`333` Neurons for a 12,000-byte quote-audit request instead of `233`), which still leaves room for all 8 daily audits per auditor under the unchanged `8,000`-Neuron soft stop.
- Cards that repeat FDA biologic names from the source no longer fail the grade 9.0 readability check solely because of drug-name syllables.
- Unsupported claims still fail `auditorConsensusFailed` and still block publication.

## Alternatives considered

- **Raise `daily_call_cap` for auditors above `8`.** Not needed yet, because the truncation happened on the output token limit rather than the call cap.
- **Add bare `ase`, `cept`, or `stim` suffixes to `_medicineSuffix`.** Those would falsely exempt common laboratory and English words such as `transaminases`, `phosphatase`, or `intercept`.
- **Skip `checkVerbatimQuotes` whenever `supported` is `false`.** A non-empty invented quote must still fail `verbatimQuoteUnmatched`; only an empty quote on an unsupported `source_claim` stops producing a duplicate finding.
