# Harden intake, approval pathways, and trial stage gates after Round 3

- Status: accepted
- Date: 2026-12-25

## Context

On 2026-12-24, an independent Round-3 adversarial audit ran on the real Dart VM (3.14.5) against `main` at `ca896bc` using invented drug, trial, and company names. Step 0 confirmed all tested Round-2 fixes at `ca896bc` held on the real VM. The audit then examined five previously uncovered surfaces:

- **Non-US conditional approvals and borrowed past years (`R3-4`):** Japanese "conditional early approval", Australian "provisional approval" and "provisionally approved", EU "marketing authorisation under exceptional circumstances", and Canadian `NOC/c` returned `ApprovalPathway.none` (scoring 22 with no conditional marker). A past year from an unrelated phase 2 readout beside a second full approval could still push a live conditional authorisation to `ApprovalPathway.regular`.
- **Interim, subgroup, and post-hoc notices (`R3-3`):** No record-level check stopped subgroup-only papers, post-hoc landmark analyses, or early-cutoff (`40%` of planned events) updates from settling as `phase3_trial` with the `Phase 3 trial` badge. Separately, design detection missed subordinate-clause phrasing such as "At this interim analysis of the randomized phase 3 KESTREL trial, 402 adults had been assigned by chance...".
- **Systematic review detection (`R3-5`):** `isSystematicReview` missed pooled analyses of trials, systematic literature reviews, and unhyphenated "meta analysis" titles, mislabelled a primary trial that appended "with a systematic review of earlier evidence", and allowed empty Cochrane reviews that found no eligible trials to settle at 20 points.
- **Press wires (`R3-1`):** Syndicated investor releases bypassed `prefilterPressRelease` when reposted on investor subdomains or paths, written in present tense ("announces"), using unparenthesized tickers (`NASDAQ: HTX`), dropping the hyphen in "forward looking statements", or carrying a company announcement under `nci_news_releases`.
- **Protocols without results (`R3-2`):** Present-tense protocols, recruiting registry pages, conference abstracts mentioning "Trial in progress" in the body, power-calculation-only design papers, and "will evaluate" protocols accompanied by earlier trial results bypassed `prefilterProtocolWithoutResults`.

## Decision

Keep `RuleId.values.length` at 58 and keep `EvidenceStage`, `ApprovalPathway`, `Jurisdiction`, and `evidenceCertainty` unchanged, so no wire schema or generated contract changes. Harden the existing deterministic gates and badge logic:

- **Regulatory pathways (`approval_pathway.dart`, `evidence_labels.dart`):** Recognize conditional early approval, provisional approval/registration, approval under exceptional circumstances, and `NOC/c` as `ApprovalPathway.accelerated`. Bind past-year evidence directly to each early approval mention rather than scanning unrelated sentence years, and require an explicit conversion verb before treating a replacement clause as `regular`. Label EMA, MHRA, and Health Canada regulatory decisions explicitly as `<Agency> approval`, `<Agency> conditional approval`, or `<Agency> decision` (and other regulators as `Regulator approval`, `Conditional approval`, or `Regulator decision`).
- **Phase 3 trial stage and interim badge (`trial_design.dart`, `badge.dart`, `decision.dart`):** Accept subordinate-clause report openings ("At this prespecified interim analysis of the randomized phase 3 ...") and "by chance" allocation. Add `isRestrictedOrExploratoryAnalysis` to block subgroup-only, post-hoc, exploratory, unplanned, and early-cutoff (`< 50%` of planned events) analyses from `EvidenceStage.phase3Trial`. Per the owner's decision, allow prespecified Phase 3 interim primary readouts and label them `Phase 3 interim analysis` (or `Phase 2/3 interim analysis` for combined phase 2/3) via `isInterimAnalysis`, while keeping unphased randomized trials as `Randomized trial`.
- **Systematic reviews (`freshness.dart`, `decision.dart`):** Broaden `_reviewTitle` to cover pooled analyses of trials, systematic literature/evidence/clinical/rapid reviews, umbrella reviews, and unhyphenated meta analysis titles. Strip trailing background review clauses when preceded by a singular primary trial in the title. Add `isEmptyReview` to refuse reviews that explicitly report zero eligible trials or studies.
- **Prefilter (`prefilter.dart`):** Catch corporate investor hosts and paths on non-public domains, unparenthesized tickers, unhyphenated forward looking statements, investor/corporate boilerplate, and present-tense corporate announcements; narrow the NCI announcement exemption to government agency subjects rather than any record in `nci_*`. For protocols, evaluate `_hasOwnResults` per sentence while skipping earlier-trial and power-calculation sentences, recognize present-tense enrollment, recruiting registry statuses, in-body "trial in progress", and power-only design papers, and guard "this trial will evaluate" under `_futurePeople`.

## Consequences

- Zero new `RuleId` values, no generated-file churn, and no changes to `test_vectors/`, `ios/`, or `apps/chairside_flutter/`.
- Live conditional approvals outside the US no longer fall through as unmarked `FDA/EMA/MHRA/Health Canada decision` cards or get promoted to `regular` by an unrelated past year.
- Subgroup-only, post-hoc, exploratory, unplanned, and `< 50%` event-cutoff analyses no longer receive the `Phase 3 trial` badge; prespecified interim primary readouts are labeled plainly as `Phase 3 interim analysis`.
- Syndicated releases, recruiting protocols, and empty reviews are stopped deterministically before any AI model runs.

## Alternatives considered

- **Block all interim analyses from `phase3_trial`.** Turned down by the owner so prespecified Phase 3 interim primary readouts remain eligible when labeled plainly as `Phase 3 interim analysis`.
- **Add new `ApprovalPathway` or `EvidenceStage` enum values.** Turned down because it would change the signed wire format and Swift/Dart generated contracts without adding safety beyond the existing `accelerated` pathway and code-written badges.
