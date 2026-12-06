Chairside - Architecture and Editorial Specification
=====================================================

Chairside is a calm, finite, zero-pressure companion for solo
chemotherapy patients sitting in infusion chairs. It serves a small
daily edition of rigorously vetted, genuinely hopeful news about human
advances in cancer care and side-effect relief. The home-screen label
reads "Chairside" and carries no medical or oncology words.

Non-goals
---------

- No audio and no meditations.
- No comments and no chat.
- No user accounts and no personal data collection.
- No infinite scroll. Each session holds at most 6 stories.
- No alternative-medicine claims.
- No single-hospital promotional material.

Design tokens
-------------

Warm Dark Mode is the default.

- Canvas: 0xFF1A1715
- Card: 0xFF24201D
- Well: 0xFF2E2925
- Border: 0xFF3A332E
- Primary text: 0xFFEDE6DC
- Secondary text: 0xFFB8AFA3
- Sage accent: 0xFF8FB996
- Amber accent: 0xFFDFA86A
- Presence dot: 0xFFA3BFA8

Warm Paper Mode is the light alternative.

- Canvas: 0xFFEFE8DC
- Card: 0xFFF8F3EB
- Well: 0xFFE6DEC9
- Border: 0xFFD5CBB8
- Primary text: 0xFF231F1C
- Secondary text: 0xFF574E46
- Sage accent: 0xFF2D5A3C
- Amber accent: 0xFF8A4F17
- Presence dot: 0xFF3E6B4E

Pure white and sterile hospital blue never appear. Primary text reaches
WCAG AAA contrast (7.0 to 1 or better) on canvas, card, and well in both
palettes, and the test suite asserts those ratios. Secondary text sits
on the canvas only. It reaches AAA in Warm Dark and 6.6 to 1 in Warm
Paper with the tokens above, which clears WCAG AA by a wide margin.

Typography ships inside the app bundle. The app never fetches fonts at
runtime.

- Source Serif 4: headlines, 21sp, weight 600, height 1.32.
- Atkinson Hyperlegible Next: Layer 1 body 18sp at height 1.55,
  Layer 2 body 17sp at height 1.60, UI labels 15sp at weight 600.
- Atkinson Hyperlegible Mono: badges and counts, 13sp, weight 500.
- Comfort text scaling offers 1.0x, 1.2x, and 1.4x, and layouts support
  iOS Dynamic Type up to a 2.0 linear scale with wrap layouts.

Motion and layout rules
-----------------------

- No spring bounce, no parallax, and no horizontal carousels.
- Card expansion uses a 220ms easeOutCubic size change. Scrolling uses
  180ms opacity-safe easing. The app honors reduced-motion settings.
- The top 25 percent of the screen holds the wordmark and the passive
  co-presence line only. It holds zero buttons.
- A 72dp bottom thumb bar holds Filter, Comfort, and Next card. Every
  target measures at least 56 by 56dp. The Quiet Nod pill measures at
  least 52dp tall.
- The layout respects the 59pt top clearance and the 34pt bottom Home
  Indicator clearance plus an 8dp extra buffer.
- The co-presence line shows a count only when at least 3 people read
  at the same time. Below that floor it reads "Curated for quiet company
  in the chair".

Story cards and the finite session
----------------------------------

Layer 1 shows a credibility badge, a sentence-case headline, a 2 to 3
sentence "Why this matters" takeaway, and the Quiet Nod pill with its
aggregate counter. The whole card is one tap target. Layer 2 expands in
place and shows a plain-English breakdown, study context and limits,
and a primary source button that opens the source in the mobile
browser. The feed ends with a terminal card that reads "You're all
caught up for today. Rest easy."

Verified source endpoints
-------------------------

- PubMed E-utilities search and fetch at eutils.ncbi.nlm.nih.gov.
  Terms use MeSH neoplasms plus Phase II or Phase III or randomized
  controlled trial, humans only, and exclude mice, rats, and tumor cell
  lines.
- ClinicalTrials.gov API v2 at clinicaltrials.gov/api/v2/studies.
  Queries cover interventional Phase 2 and Phase 3 oncology studies
  with results, using aggFilters=results:with.
- FDA Drugs RSS, FDA Press Releases RSS, FDA DISCO RSS, and the openFDA
  drug approvals API at api.fda.gov/drug/drugsfda.json.
- NPR Shots RSS and NPR Health RSS at feeds.npr.org.
- STAT News Biotech, Pharma, and In the Lab category RSS feeds. The
  pipeline drops paywalled items that carry the "STAT+:" title prefix.
- Nature Cancer RSS, Nature Medicine RSS, and the Nature cancer
  subjects RSS.
- NCI Syndication RSS as a reference source at cancer.gov.

The seed file supabase/seed/0001_sources_and_sample_stories.sql lists
every endpoint verbatim.

Database schema
---------------

The migration supabase/migrations/0001_initial_schema.sql defines:

- evidence_stage enum: fda_approval, phase_3_trial, phase_2_trial,
  phase_1_trial, real_world_outcomes, supportive_care_guideline.
- editorial_status enum: quarantined_auto, in_review, published,
  rejected_human, archived.
- sources: the verified endpoint registry.
- raw_candidates: fetched items with a unique dedupe_key and a shared
  story_cluster_key.
- stories: publishable drafts and published stories.
- curation_audit_logs: four rubric sub-scores from 0 to 25, a generated
  composite_score, hard_fail_triggered, hard_fail_reasons,
  validator_warnings, and raw_llm_json.
- story_nod_dedupe: one row per story and device nod hash.

Row Level Security allows public SELECT on stories only where status
equals published. No public policies exist for the other tables. The
security-definer RPC send_quiet_nod inserts the dedupe row and
increments the counter in one transaction, and a repeat nod returns the
current count without a second increment.

Ingestion and vetting pipeline
------------------------------

1. ingest-feeds fetches active sources, runs the deterministic
   prefilter, computes dedupe and cluster keys, and stores survivors
   as quarantined_auto.
2. The prefilter drops "STAT+:" paywalled titles, press wire hosts
   (prnewswire, businesswire, globenewswire, eurekalert), preclinical
   animal or cell work with no human clinical markers, and
   epidemiological scare headlines.
3. Dedupe canonicalizes DOI, NCT ID, PMID, or a SHA-256 hash of the
   normalized URL. Coverage of one study from several outlets shares
   one story_cluster_key.
4. vet-candidates sends survivors to the Science Editor model. The
   prompt lives in supabase/functions/_shared/science_editor_prompt.ts
   and uses an XML structure with a JSON schema.
5. The editorial gate runs in code. A candidate enters in_review only
   when composite_score reaches 76 or more, evidence_stage reaches 15
   or more, constructive_hope reaches 18 or more, and
   hard_fail_triggered is false.
6. The post-validator rejects exclamation marks, em dashes, en dashes,
   banned hype and martial words, and any number that does not appear
   in the raw source text. It locks primary_source_url verbatim from
   raw_candidates.external_url.
7. A human editor approves, edits and approves, or rejects each
   in_review story in The Editor queue under admin/. Only a human
   decision publishes a story.

Science Editor rubric
---------------------

Each sub-score runs from 0 to 25.

- Evidence stage: FDA approvals and Phase III human trials score high.
  Phase I and preclinical work scores low.
- Human relevance: direct benefit or relief for patients scores high.
- Readability: a tired reader can grasp the point in 15 seconds.
- Constructive hope: the advance is real, specific, and honestly
  bounded.

Hard fails cover animal-only or cell-only studies, press releases,
paywalled summaries, single-hospital promotion, alternative-medicine
claims, headlines that claim more than the study shows, and risk-only
items with no constructive care advance.

Editorial style
---------------

All copy uses plain, literal sentences in active voice with straight
quotation marks. Copy never uses exclamation marks, em dashes, en
dashes, martial metaphors, or hype words. The banned list lives in
supabase/functions/_shared/post_validator.ts, and the Flutter test
suite scans the bundled sample edition against the same list.
