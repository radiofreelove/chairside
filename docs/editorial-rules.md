# Editorial rules

Every rule on this page is enforced by code in `packages/chairside_rules`, with passing and failing test cases for each (`test/rule_coverage_test.dart` fails if any rule lacks either). The rules run when the pipeline drafts a story, while the editor types in the desk, and again in the publish job. Every rule is blocking: a story with any finding cannot be approved or published, and the editor sees which rule failed and why.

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

The filter adds two views that are not tags: "All Cancer Advances" and "Saved". On the wire, a cancer tag is written exactly as its label (for example `Supportive Care`).

### Other enums

These wire values were frozen with edition format version 1 on 15 December 2026 (`packages/chairside_model/lib/src/enums.dart`). Changing or removing one is an incompatible change.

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

Matching uses whole words, not substrings, and ignores case. The prefilter reads the title, the public text, the URL and, when the source gives them, PubMed publication types. Checks run in this order, and the first match is stored as the reason. A candidate is dropped when it is:

| Reason | Caught by |
| --- | --- |
| `erratum_or_correction` | An erratum, corrigendum, correction, retraction notice or expression of concern, in the title or the publication type. These feed the correction workflow instead. |
| `commentary_or_opinion` | A title that starts with commentary, editorial, opinion, viewpoint, perspective, letter, reply or comment, or names a letter to the editor or invited commentary; or a publication type of comment, editorial, letter, news or interview. |
| `press_release` | A commercial press wire host (PR Newswire, Business Wire, GlobeNewswire and others), a stock ticker such as "(Nasdaq: ...)", "forward-looking statements", or a company that "today announced". |
| `hub_or_roundup` | A roundup, highlights, digest, "top 5" or approvals-and-safety-notifications title, or a tag, category, topic, archive, search or index page. |
| `administrative` | Meetings and calls for abstracts, webinars, appointments, board news, funding and grant announcements, annual reports. |
| `hospital_promotion` | Appointment booking, "our hospital" or "our team", rankings, grand openings, "now offers", "first in the region". |
| `epidemiology_scare` | A title linking something to a higher cancer risk ("linked to", "raises", "doubles"), "causes cancer", "carcinogenic", or "cancer rates are soaring". |
| `protocol_without_results` | A study protocol, trial protocol, "rationale and design", statistical analysis plan, a title labeled "Protocol:", public text that opens "This is a protocol for a Cochrane review", or a publication type of clinical trial protocol. |
| `animal_or_cell_line_only` | Animal or laboratory terms (mice, rats, xenograft, in vitro, cell lines, organoids, preclinical) with no human terms (patients, participants, people, adults, a trial phase, randomized, cohort). |
| `paywall_teaser` | Subscription prompts ("subscribe to read", "to continue reading"), or fewer than 40 words of public text. |

### Freshness

- 30 days from publication for most items.
- 90 days for clinical guidelines, Cochrane reviews and other systematic reviews. Before triage sets an evidence stage, the longer window applies when the title or publisher names a guideline, Cochrane, a systematic review, a meta-analysis or a consensus statement.
- A publication date one day in the future is accepted, because sources date items in their own time zone. Two days is not.

### Deduplication and authority

- Every candidate gets a canonical key `url:<sha256 of the normalized URL>`; repeats, including URLs the desk has already seen, are dropped. Normalizing makes the scheme `https`, lowercases the host and removes `www.`, drops default ports, the fragment, tracking parameters (`utm_*`, `fbclid`, `gclid` and similar) and trailing slashes, and sorts the remaining query parameters. The path keeps its case. SHA-256 is implemented in the package and tested against the NIST example vectors.
- Candidates that share a study identifier (DOI, NCT number or PMID), directly or through other candidates, form one cluster. One story per cluster. Identifiers are normalized first: DOIs lowercase without a `doi.org` or `doi:` prefix, NCT numbers uppercase, PMIDs without leading zeros.
- Within a cluster, the most authoritative source becomes the primary source: `us_fda`, then `peer_reviewed_journal`, then `nci_society`, then `secondary`. Ties go to the candidate fetched first.
- Each cluster has a stable key: its smallest identifier key (for example `doi:10.5555/x`), or the primary's URL key when no candidate has an identifier. The desk uses it to avoid drafting the same study twice.

### Integrity

- DOIs are checked against Crossref and retraction databases; retracted or withdrawn papers are dropped.
- PMIDs are linked to trial registrations through Europe PMC.
- Trials are checked on ClinicalTrials.gov (API v2). Trials with status `TERMINATED` or `WITHDRAWN` are quarantined. Registry status and primary outcomes are given to the drafting step as separate, labeled metadata.

These checks call outside services, so they live in the pipeline (Phase 3), not in `chairside_rules`.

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
| Glossary term and definition | No length limit; the language rules apply |
| Reader's question (app only) | 280 characters |

Every field above that a story has must be present and not blank (`required_field`). How the code counts:

- **Words** are runs of non-space characters that hold at least one letter or digit, so "5,100", "non-small" and "U.S." are one word each and "&" is none.
- **Sentences** end at `.`, `?` or `!` (and any closing quote or bracket) followed by a space and a word that does not start in lowercase, or by the end of the text. Decimal points, common abbreviations ("vs.", "e.g.", "U.S.", "et al.") and single initials do not end a sentence. Text with no end mark is one sentence.
- **Characters** in a reader's question are Unicode code points.

`primary_source_url` must be an `https` URL (`source_url_https`) and must equal the source record's URL exactly, character for character (`source_url_matches`).

The app also re-checks the word and sentence limits of every published story and leaves out a story that fails (`readerCheck`).

## Language

### Banned stems (12)

Matched on word boundaries, case-insensitive, including inflections. Allowed phrases are set aside before matching, so an allowed use never hides a banned one elsewhere in the same text.

| Rule | Examples blocked | Allowed exceptions |
| --- | --- | --- |
| `cure` | cure, cures, cured, curing | None |
| `miracle` | miracle, miracles, miraculous | None |
| `breakthrough` | breakthrough treatment, breakthroughs | Clinical terms: breakthrough pain (including breakthrough cancer pain), nausea, emesis, seizures, bleeding, infections, hemolysis; the FDA's "Breakthrough Therapy designation" |
| `game_changer` | game changer, game-changing | None |
| `magic_bullet` | magic bullet | None |
| `silver_bullet` | silver bullet | None |
| `war_on_cancer` | war on cancer, war against cancer | None |
| `fighting` | fight, fights, fighting, fought, fighter | "infection-fighting" white blood cells, white cells or neutrophils |
| `battling` | battle, battles, battled, battling | None |
| `warrior` | warrior, warriors | None |
| `lose_the_battle` | lost the battle, losing the battle, lost their battle | None |
| `revolutionary` | revolutionary, revolutionize, revolutionise | None |

### Punctuation and form

- `exclamation_mark`: no exclamation marks.
- `long_dash`: no en or em dashes, nor the other long dashes (U+2012 to U+2015).
- `curly_quote`: no curly or low quotes (U+2018 to U+201F) and no primes used as quotes; straight quotes only.
- `placeholder`: no unreplaced placeholders from manual drafting. Manual drafts mark gaps with `[[ ... ]]`, so any square bracket or brace fails, as do `TODO`, `TBD`, `TBC`, `FIXME`, `XXX` and "lorem ipsum".
- `omnibus_headline`: no headline that bundles several therapies or studies into one story. The check catches roundup words (roundup, highlights, recap, digest, "in brief", "top 5") and a count of several treatments, therapies, drugs, trials, studies, approvals, advances or findings ("Three new treatments ..."). A review or analysis of many studies is one study, so "A review of 48 studies ..." passes.

## Grounding: every claim must come from the source

The source text is the record's title and public text, including any labeled registry metadata. Grounding checks the badge, headline, Layer 1, Layer 2 and study context.

### Numbers

Before comparison, numbers in both the draft and the source are normalized:

- leading-dot decimals (`.5` becomes `0.5`), thousands separators, and trailing zeros after the point (`12.0` is `12`),
- Phase and Stage numerals in Roman or Arabic form, with `a`, `b`, `c` sub-labels (`Phase IIb` equals `Phase 2b`; `phase 1/2` is phases 1 and 2),
- number words (`twelve` equals `12`, `twenty-five` equals `25`); "one" counts only with a unit ("one year", not "one of them"),
- "half" when it refers to a cohort (equals 50 percent or 0.5), but not inside "half-life",
- confidence interval figures (`95% CI, 0.48 to 0.80`) are masked so they are not mistaken for results,
- text that holds digits but is not a quantity is skipped: links, DOIs, gene and drug names (BRCA1, HER2, CDK4/6, PD-L1, 5-FU), ordinals and ratios such as 2:1.

Every remaining number in the draft must appear in the source (`number_not_in_source`). A number with a unit must match a source number with the same value and the same unit: percent, hazard ratio, phase, stage, or a duration in days, weeks, months or years. A number with no unit matches any source number with the same value. Units are not converted, so 6 months does not match 0.5 years. One unit can cover a comparison or a list ("30.1 vs. 25.4 months", "10, 20 and 30 percent"). A hazard ratio is a number written after "hazard ratio" or "HR", including "hazard ratio for death, 0.72".

### Hazard ratios

A relative reduction derived from a hazard ratio, `(1 - HR) * 100` percent (rounded to a whole number or one decimal place), is allowed only in a sentence that explicitly frames it as a relative reduction in risk or names the hazard ratio (`hr_complement_framing`).

Whenever a draft uses relative risk reduction or hazard ratio framing, it must also give an absolute measure (`absolute_measure_missing`), and if Layer 1 uses that framing it must hold its own absolute measure (`layer_one_self_contained`). Relative framing is: "hazard ratio", "HR", "relative risk", a lowered or reduced risk, chance, odds or likelihood, or a percent lower or higher risk. An absolute measure is a duration (for example median survival in each group), two rates in one sentence, or a rate of a group of people ("68 percent of people").

### Endpoints

Each number is attributed to an endpoint family in its sentence (`endpoint_mismatch`): the nearest endpoint named before it, or failing that the nearest named after it. Families are searched in this order, and each family's words are set aside before the next is searched, so "progression-free survival" is never also read as survival:

| Family | Words |
| --- | --- |
| `EFS` | event-free, disease-free, relapse-free, recurrence-free and metastasis-free survival; EFS, DFS, RFS, iDFS, MFS; recurrence or death; "alive without the cancer"; "without the cancer returning"; recurrence; relapse |
| `PFS` | progression-free survival, PFS, time to progression; progression or death; "without their cancer growing"; "slowed cancer growth"; "kept the cancer from growing"; progression |
| `OS` | overall survival, OS, median survival, survival benefit, "lived longer", risk of death, deaths, died, alive, survival |
| `RESPONSE` | response, responded, ORR, pCR, MRD, remission, tumors shrank |
| `SAFETY_AE` | side effects, adverse events or reactions, toxicity, safety, grade 3 to 5, AE, SAE |

A draft number with a family must match a source number with the same family, or one whose sentence names no endpoint. A progression-free survival figure can never be presented as overall survival.

### Comparators

A comparison "X versus Y" (or "vs.") in the draft must appear as the same pair in the source, in either order (`comparator_not_in_source`). In the source, "compared with", "compared to" and "than" also count. Each side is read as up to four words next to the comparison word, and two sides match when they share a content word (numbers, units, and words such as "the", "group", "plus" and "patients" are ignored). A draft that renames a treatment group in plain language should keep at least one word of the source's name for it.

The direction of any superiority claim ("better than", "superior to", "more effective than", "outperformed", "beat", and the opposites "worse than", "inferior to", "less effective than") must match a claim in the source, and the source must not say the opposite (`superiority_direction`). Sides are compared by the words that tell them apart, so "radiation plus systemic therapy was better than systemic therapy alone" is about radiation. "Non-inferior" is not read as "inferior".

### Survival claims

A draft sentence claims improved overall survival when it says overall survival improved or was longer, that people lived longer, that a treatment lowered the risk of death, or that there was a survival benefit. Hedged or negated sentences are not claims: "not", "no", "whether", "unknown", "unclear", "yet to" or "too early to" within the six words before, or "whether" anywhere before ("it is not yet known whether people live longer", "did not improve overall survival").

A claim is accepted only when a source sentence names overall survival, reports an improvement, is statistically significant ("significant", "significantly", or a p-value below 0.05), and is mature (`survival_claim_unsupported`). Sentences that mention immature or preliminary data, non-significant or numerical results, a trend, an end point that was not met, secondary, exploratory, descriptive, subgroup or post hoc analyses, or a negated result do not count. A key secondary end point tested in the trial's planned order does count, because it is a formal test rather than an exploratory one.

## Scoring and the gate

Four subscores, each a whole number from 0 to 25:

| Subscore | Measures |
| --- | --- |
| `evidence_stage_score` | Strength of the evidence (regulatory decision and phase 3 high; early phase low) |
| `patient_relevance_score` | How directly it matters to patients now |
| `clarity_score` | Plain language, structure and limits |
| `constructive_hope_score` | Honest, grounded reason for hope without overstatement |

Code computes each subscore, the model proposes its own, and the final subscore is `min(code, model)`. The model can lower a score, never raise it.

### How code scores

| Evidence stage | Evidence | Relevance (before adjustments) | Hope (before adjustments) |
| --- | --- | --- | --- |
| `regulatory_decision` | 25 regular approval, 21 accelerated, 22 other decisions | 22 | 20 for an approval, 18 otherwise |
| `clinical_guideline` | 24 | 21 | 20 |
| `safety_notice` | 23 | 23 | 19 |
| `phase3_trial` | 22 | 19 | 18 |
| `systematic_review` | 20 | 18 | 18 |
| `phase2_trial` | 16 if randomized, 12 if not | 14 | 18 |

- **Relevance adjustments:** for regulatory decisions, guidelines and safety notices, plus 2 when they apply in the United States or internationally and minus 3 when they apply only in the EU, UK or Canada; plus 2 for supportive care. Kept within 0 to 25.
- **Clarity** starts at 25. It loses 3 when Layer 1 averages more than 22 words a sentence (6 above 28), 2 for each unexplained abbreviation in Layer 1 (up to 6; FDA, US, UK, EU and NHS are known), 3 when more than 6 percent of the words in Layers 1 and 2 have 13 or more letters, and 4 when the story never states a limit, a side effect or what is still unknown.
- **Hope adjustments:** plus 3 for a verified overall survival benefit (as defined under survival claims), plus 2 for a supportive-care story about symptoms or quality of life, minus 6 when the headline reports no benefit. Kept within 0 to 25, then the surrogate-endpoint cap below.

A phase 2 trial therefore reaches the gate's evidence minimum of 15 only when it is randomized, and with relevance of 14 it passes only with strong clarity and hope.

### Surrogate-endpoint cap

`constructive_hope_score` is capped at 14 when all of these hold:

- the headline benefit is a surrogate endpoint (progression-free survival or response rate),
- the gain is less than 3.0 months,
- the hazard ratio is 0.78 or higher,
- and there is no verified overall survival benefit, regulatory approval, guideline change, safety or shortage alert, or supportive-care quality-of-life benefit.

The headline benefit is the first endpoint the headline names, or Layer 1's when the headline names none. The gain is the difference between the first two durations for that endpoint in one sentence of Layers 1 and 2, in months. The hazard ratio is the first one in the source (then the draft) attributed to that endpoint or to none. A gain or hazard ratio the story does not give cannot show a larger benefit, so it counts as meeting the condition: a surrogate headline without numbers is capped. Response rates have no gain in months, so a response headline is capped unless its hazard ratio is below 0.78 or an exemption applies.

### The gate

A draft can be approved only when:

- the composite (sum of the four final subscores) is at least 76,
- `evidence_stage_score` is at least 15,
- `constructive_hope_score` is at least 18,
- and no rule on this page has a finding. Every rule is blocking.

## Editions

- At most 6 published stories per edition date, each with `retraction_status` of `clear`, and no story twice (`edition_story_cap`, `edition_retraction`, `edition_duplicate`, checked before signing).
- 2 of the 6 slots are held for supportive-care stories while approved supportive-care stories are waiting; when fewer are waiting, the unused slots open to other stories (`edition_supportive_reserve`). The check counts supportive-care stories in the edition and those still waiting: with two or more approved, at most 4 of the edition's stories may be others; with one, at most 5. An edition with room to spare passes, because nothing was pushed out.
- The publish job re-runs every rule on every story, including a separate check of any correction note.

### Assembly

`assembleEdition` builds an edition from the stories already published for the date and the approved stories waiting:

1. Published stories whose retraction status is not `clear` are dropped; the rest keep their places.
2. Waiting stories with a `clear` status are put in priority order: earliest approval first, then higher composite score, then story ID.
3. Up to 2 slots, less any supportive-care stories already in the edition, go to the first waiting supportive-care stories. When fewer are waiting, the unused slots open to other stories.
4. The remaining slots, up to 6 stories in all, go to the other waiting stories in priority order.
5. The added stories follow the published ones, in priority order. Stories that do not fit wait for a later edition.

## Corrections and retractions

- A correction adds a `correction_note` (at most 80 words, all language rules apply) and a new `updated_at`; the story stays in place.
- A retraction removes the story from the next edition and lists its ID in `retracted_ids` so apps mark any copy a reader saved with a retraction notice.
- The weekly sweep re-checks published sources for retractions, withdrawals and trial status changes and puts findings in the editor's queue. Nothing is retracted without the editor's confirmation.

## Copyright and retention

- Summaries are original prose. No publisher images, logos or long quotations.
- Stored source text that is not public domain is purged 14 days after the editorial decision.
