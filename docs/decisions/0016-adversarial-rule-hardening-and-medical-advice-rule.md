# Add a medical advice rule and harden editorial rule checks

- Status: accepted
- Date: 2026-12-24

## Context

On 2026-12-24, an independent adversarial audit ran 20 invented oncology edge cases (all using fictional drug names and no real abstract text) against `checkDraft` at commit `38d620a`. Eighteen predictions held as written, one held in a two-sentence form (`FN-10b`), and one (`FN-13`, escalating a phase 2 badge to phase 3) was already blocked by `numberNotInSource` and withdrawn.

The audit exposed gaps where misleading or unsafe sentences passed all 57 deterministic rules:

- No deterministic rule checked for direct dosing or treatment instructions (`FN-15`).
- `survivalClaimUnsupported` could let overall survival borrow significance from a coordinated progression-free survival clause (`FN-1`), miss a subgroup limit introduced in the preceding sentence (`FN-2`), miss bare landmark survival percentages (`FN-4`) or raw death counts (`FN-5`), and miss informal longevity promises such as "more birthdays" (`FN-6`).
- `hrComplementFraming` and `absoluteMeasureMissing` missed hazard ratio complements framed as a risk level ("fell to 36% of what it was", `FN-7`) and allowed plain rates from an unrelated outcome such as nausea to satisfy a relative progression claim (`FN-8`).
- `hypeCure` missed a separate-sentence promise that "the cancer will not come back" (`FN-10b`).
- `superiorityDirection` and `comparatorNotInSource` missed phrases like "came out ahead of" and "clear winner against" (`FN-11`, `FN-12`) and missed invented randomized or placebo design wording (`FN-14`).
- `missingHarmsOrLimits` returned early on a takeaway label such as "The catch" even when the takeaway text named no harm or limit (`FN-16`).

Two false positives were also valid candidates for tightening without lowering safety:

- A hazard ratio whose 95% to 99% confidence interval stays strictly below 1.0 proves a survival gain even without a printed p-value or the word "significant" (`FP-1`).
- An earlier sentence reporting immature interim survival data should not permanently block a later sentence reporting a final, mature, statistically significant survival analysis (`FP-4`).

## Decision

Add a 58th rule, `RuleId.directMedicalAdvice`, to [`language.dart`](../../packages/chairside_core/lib/src/rules/language.dart). It refuses imperative dosing or treatment instructions addressed to readers (such as stopping, pausing, lowering, or restarting a medicine, "your pill", "you should/must/need to", or "ask your doctor to prescribe") across every draft field.

Harden the existing deterministic rules for the remaining confirmed gaps:

- `survival.dart`: split coordinated `and` clauses before checking significance so progression-free survival significance cannot spill onto overall survival (`FN-1`); inherit subgroup qualifiers across a preceding introductory sentence (`FN-2`); treat bare landmark alive percentages (`FN-4`) and unequal or unadjusted raw death count pairs (`FN-5`) as survival claims needing proof; add `birthdays`, `anniversaries`, `holidays`, and `milestones` to longevity promise patterns (`FN-6`); accept a 95% to 99% hazard ratio confidence interval wholly below 1.0 (`FP-1`); and allow a final mature analysis to supersede a clearly historical interim immature look (`FP-4`).
- `grounding.dart`: detect risk-level phrasing such as "fell to X% of" in ratio-complement and relative-framing checks (`FN-7`); match `givesAbsoluteMeasure` against the same outcome family as the relative claim, excluding side-effect-only rates unless the claim is about safety (`FN-8`); recognize "ahead of" and "against" comparators and winner/ahead superiority wording (`FN-11`, `FN-12`); and refuse invented randomization, placebo, or control-group wording (`FN-14`).
- `language.dart`: extend `RuleId.hypeCure` to refuse unqualified promises that cancer will not return or is gone for good (`FN-10b`), while allowing doubted statements.
- `balance.dart`: remove the `_signalLabel` bypass so every card must actually name a harm or limit in a takeaway's text, not just its label (`FN-16`), and broaden `_limitTerms` and `_commonHarm` to match ordinary clinical harms such as liver injury, grade 3 events, or treatment stops due to side effects.

Keep the remaining four cases unchanged:

- `FP-2` (OS gain and significance split across a semicolon): keep the single-clause bar so significance from another endpoint cannot slip across punctuation.
- `FP-3` ("no cure"): keep banning `cure` in any form, because readers scanning quickly can misread the word and the editorial house rule forbids it.
- `FN-3` (immature OS with short follow-up and no immaturity words) and `FN-9` (unmeasured symptom benefit rewritten from response rate): leave to the Gate-6 editorial auditors, since both require contextual judgment beyond reliable surface patterns without rejecting valid short summaries.

Keep `prompts/draft.v1.md` unchanged for now, because it already forbids medical advice, hazard-ratio complements without group numbers, unproven survival claims, and invented comparators.

## Consequences

- Every story card is now checked against 58 deterministic rules instead of 57.
- All 21 generated contract and test-vector files, `sample_edition.dart`, `docs/`, `wiki/`, and `AGENTS.md` move from 57 to 58 rules together.
- Cards written with a misleading label ("The catch") over a harmless fact, dosing instructions in any field, or ungrounded randomization language are rejected at Gate 5 before any auditor call.
- Valid overall survival trials that print a confidence interval below 1.0 or report an earlier immature look alongside a final analysis can now pass Gate 5.

## Alternatives considered

- **Allow "no cure" or split-clause OS proofs (`FP-3`, `FP-2`).** Turned down to stay fail-closed on high-harm medical wording and endpoint spillover.
- **Leave `directMedicalAdvice` to the Gate-6 auditors.** Turned down because a deterministic check catches direct dosing imperatives cheaply and reliably before publication.
- **Add a separate badge-matching `RuleId` for `FN-13`.** Turned down because the pipeline writes `draft.badge` from code via `badgeFor(source)`, and `numberNotInSource` already blocked the synthetic `checkDraft` mismatch.
