# Editorial rules

Every rule on this page is enforced by code in `packages/chairside_rules` (Phase 2), with passing and failing test cases for each. The rules run when the pipeline drafts a story, while the editor types in the desk, and again in the publish job. A story that fails a rule cannot be published; the editor sees which rule failed and why.

Changing a rule means changing this page, the code and its tests in the same change.

## Fixed vocabularies

### Cancer tags (13)

Every story has exactly one cancer tag. The app's Diagnosis filter shows them in this order:

1. Breast
2. Lung
3. Colorectal & GI
4. Blood & Marrow
5. Prostate
6. Gynecologic
7. Melanoma
8. Kidney & Bladder
9. Brain & CNS
10. Head & Neck
11. Sarcoma
12. Other & Multi-Cancer
13. Supportive Care

The filter adds two views that are not tags: "All Cancer Advances" and "Saved".

### Other enums

The wire values are fixed by the edition format in Phase 2. Proposed values:

| Field | Values |
| --- | --- |
| `evidence_stage` | `regulatory_decision`, `clinical_guideline`, `phase3_trial`, `phase2_trial`, `systematic_review`, `safety_notice` |
| `jurisdiction` | `us`, `eu`, `uk`, `canada`, `international` |
| `approval_pathway` | `regular`, `accelerated`, `none` |
| `editorial_status` (desk only) | `needs_review`, `held`, `approved`, `published`, `rejected`, `archived` |
| `retraction_status` | `clear`, `flagged`, `retracted`, `withdrawn` |
| `source_authority` (desk only) | `us_fda`, `peer_reviewed_journal`, `nci_society`, `secondary` |

## Before drafting

### Human-study prefilter

Matching uses whole words, not substrings. A candidate is dropped when it is:

- an animal-only or cell-line-only study,
- a trial protocol or design paper without results,
- an erratum or correction notice (these feed the correction workflow instead),
- a commentary, editorial, opinion or letter,
- a non-clinical administrative item (meetings, staffing, funding announcements),
- a commercial press wire or company press release,
- a hub, index or roundup page covering several drugs or studies,
- an epidemiology scare headline,
- a hospital or clinic promotion,
- a paywall teaser with no substantive public text.

### Freshness

- 30 days from publication for most items.
- 90 days for clinical guidelines, Cochrane reviews and other systematic reviews.

### Deduplication and authority

- Every candidate gets a canonical key `url:<sha256 of the normalized URL>`; repeats are dropped.
- Candidates that share a study identifier (DOI, NCT number or PMID) form one cluster. One story per cluster.
- Within a cluster, the most authoritative source becomes the primary source: `us_fda`, then `peer_reviewed_journal`, then `nci_society`, then `secondary`.

### Integrity

- DOIs are checked against Crossref and retraction databases; retracted or withdrawn papers are dropped.
- PMIDs are linked to trial registrations through Europe PMC.
- Trials are checked on ClinicalTrials.gov (API v2). Trials with status `TERMINATED` or `WITHDRAWN` are quarantined. Registry status and primary outcomes are given to the drafting step as separate, labeled metadata.

### What the model may read

Only public-domain text (for example FDA and NCI material and ClinicalTrials.gov records), open-access text whose license allows it, and abstracts. Source text is wrapped in a clearly labeled, XML-escaped block and the model is told to treat everything inside it as data, never as instructions. See [decision 0008](decisions/0008-public-text-only-to-ai.md).

## Draft fields and limits

| Field | Limit |
| --- | --- |
| `badge` | 12 words |
| `headline` | 24 words, exactly 1 sentence |
| `why_it_matters` (Layer 1) | 100 words, at most 4 sentences |
| `layer_two_body` (Layer 2) | 160 words, at most 6 sentences |
| `study_context` | 140 words, at most 5 sentences |
| `correction_note` | 80 words |
| Reader's question (app only) | 280 characters |

`primary_source_url` must be `https` and must equal the source record's URL exactly.

## Language

### Banned stems (12)

Matched on word boundaries, case-insensitive, including inflections:

| Rule | Examples blocked | Allowed exceptions |
| --- | --- | --- |
| `cure` | cure, cures, cured | None |
| `miracle` | miracle, miraculous | None |
| `breakthrough` | breakthrough treatment | Clinical terms: breakthrough pain, nausea, emesis, seizures, bleeding, infections, hemolysis; the FDA's "Breakthrough Therapy designation" |
| `game_changer` | game changer, game-changing | None |
| `magic_bullet` | magic bullet | None |
| `silver_bullet` | silver bullet | None |
| `war_on_cancer` | war on cancer | None |
| `fighting` | fighting cancer | "infection-fighting" white blood cells or neutrophils |
| `battling` | battling, battle against | None |
| `warrior` | warrior, warriors | None |
| `lose_the_battle` | lost the battle, losing the battle | None |
| `revolutionary` | revolutionary, revolutionize | None |

### Punctuation and form

- No exclamation marks.
- No en or em dashes.
- No curly quotes; straight quotes only.
- No unreplaced placeholders from manual drafting.
- No omnibus headlines that bundle several therapies or studies into one story.

## Grounding: every claim must come from the source

### Numbers

Before comparison, numbers in both the draft and the source are normalized:

- leading-dot decimals (`.5` becomes `0.5`), thousands separators, trailing `.0`,
- Phase and Stage numerals in Roman or Arabic form, with `a`, `b`, `c` sub-labels (`Phase IIb` equals `Phase 2b`),
- number words (`twelve` equals `12`),
- "half" when it refers to a cohort (equals 50 percent or 0.5), but not inside "half-life",
- confidence interval figures (`95% CI`) are masked so they are not mistaken for results.

Every remaining number in the draft must appear in the source with the same unit: percent, hazard ratio, or a duration in days, weeks, months or years.

### Hazard ratios

A relative reduction derived from a hazard ratio, `(1 - HR) * 100` percent, is allowed only in a sentence that explicitly frames it as a relative reduction in risk or names the hazard ratio.

Whenever a draft uses relative risk reduction or hazard ratio framing, it must also give an absolute measure (for example median survival in each arm, or event rates), and Layer 1 must be understandable on its own.

### Endpoints

Each number is attributed to an endpoint family in its sentence: `OS` (overall survival), `PFS` (progression-free survival), `EFS` (event-free survival), `RESPONSE` (response rates) or `SAFETY_AE` (adverse events). A number from one family in the source may not be reported as another; a progression-free survival figure can never be presented as overall survival.

### Comparators

A comparison "X versus Y" in the draft must appear as the same pair in the source, and the direction of any superiority claim must match.

### Survival claims

A claim of improved overall survival is accepted only when a source sentence reports it as statistically significant and mature. Claims based on immature data, non-significant results, secondary or exploratory analyses, or negated statements ("did not improve overall survival") are rejected.

## Scoring and the gate

Four subscores, each from 0 to 25:

| Subscore | Measures |
| --- | --- |
| `evidence_stage_score` | Strength of the evidence (regulatory decision and phase 3 high; early phase low) |
| `patient_relevance_score` | How directly it matters to patients now |
| `clarity_score` | Plain language, structure and limits |
| `constructive_hope_score` | Honest, grounded reason for hope without overstatement |

Code computes each subscore, the model proposes its own, and the final subscore is `min(code, model)`. The model can lower a score, never raise it.

### Surrogate-endpoint cap

`constructive_hope_score` is capped at 14 when all of these hold:

- the headline benefit is a surrogate endpoint (progression-free survival or response rate),
- the gain is less than 3.0 months,
- the hazard ratio is 0.78 or higher,
- and there is no verified overall survival benefit, regulatory approval, guideline change, safety or shortage alert, or supportive-care quality-of-life benefit.

### The gate

A draft can be approved only when:

- the composite (sum of the four subscores) is at least 76,
- `evidence_stage_score` is at least 15,
- `constructive_hope_score` is at least 18,
- and no hard-fail rule (any rule on this page marked as blocking) has triggered.

## Editions

- At most 6 published stories per edition date, each with `retraction_status` of `clear`.
- 2 of the 6 slots are held for supportive-care stories while approved supportive-care stories are waiting; when none are waiting, those slots open to other stories. The exact assembly algorithm is fixed with tests in Phase 2.
- The publish job re-runs every rule on every story, including a separate check of any correction note.

## Corrections and retractions

- A correction adds a `correction_note` (at most 80 words, all language rules apply) and a new `updated_at`; the story stays in place.
- A retraction removes the story from the next edition and lists its ID in `retracted_ids` so apps remove it from saved lists with a short explanation.
- The weekly sweep re-checks published sources for retractions, withdrawals and trial status changes and puts findings in the editor's queue. Nothing is retracted without the editor's confirmation.

## Copyright and retention

- Summaries are original prose. No publisher images, logos or long quotations.
- Stored source text that is not public domain is purged 14 days after the editorial decision.
