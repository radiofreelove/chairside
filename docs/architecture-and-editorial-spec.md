Chairside - Architecture and Editorial Specification
=====================================================

Chairside (https://readchairside.com, com.readchairside.app) is a calm,
finite, zero-pressure companion for people sitting in chemotherapy
infusion chairs. It serves a small daily edition of rigorously vetted,
genuinely hopeful news about human advances in cancer care and
side-effect relief. The home-screen icon and label read "Chairside" and
carry no medical or oncology words. Maintained by the Editor
(editorial@readchairside.com), Chairside is not a medical device, does
not diagnose, treat, cure, or prevent any medical condition, and does
not provide medical advice.

Non-goals
---------

- No audio and no meditations.
- No comments, no live chat, and no user-facing AI chatbots.
- No user accounts, no analytics SDKs, and no personal data collection.
- No infinite scroll. Each reading edition holds at most 6 stories.
- No preclinical mouse, rat, organoid, or cell-line hype.
- No commercial press-release wires, paywalls, or alternative-medicine
  claims.
- No single-hospital promotional material.
- No sterile hospital blue or pure white (#FFFFFF).

Design tokens and WCAG 2.2 contrast
-----------------------------------

Warm Dark Mode is the default.

- Canvas: 0xFF1A1715
- Card: 0xFF24201D
- Well: 0xFF2E2925
- Border: 0xFF3A332E
- Control border: 0xFF857B71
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
- Control border: 0xFF786E62
- Primary text: 0xFF231F1C
- Secondary text: 0xFF574E46
- Sage accent: 0xFF2D5A3C
- Amber accent: 0xFF8A4F17
- Presence dot: 0xFF3E6B4E

Pure white and sterile hospital blue never appear in either palette.
Primary text achieves WCAG AAA contrast (11.61:1 to 14.80:1 across
canvas, card, and well in both palettes). Secondary text reaches 8.24:1
on Warm Dark canvas (AAA) and 6.68:1 on Warm Paper canvas (AA).
Interactive borders use controlBorder, achieving 3.47:1 to 4.52:1 across
all three surfaces to clear WCAG 1.4.11 Non-text Contrast (>= 3.0:1).
The test suite asserts these floors directly.

Typography ships inside the app bundle (app/assets/fonts/). The client
never fetches fonts at runtime.

- Source Serif 4: headlines, 21sp, weight 600, height 1.32.
- Atkinson Hyperlegible Next: Layer 1 body 18sp at height 1.55,
  Layer 2 body 17sp at height 1.60, UI labels 15sp at weight 600.
- Atkinson Hyperlegible Mono: metadata badges and indices, 13.5sp,
  weight 500, tabular figures.
- In-app comfort scaling offers 1.0x, 1.2x, and 1.4x, and all screens
  and bottom sheets support OS Dynamic Type up to 3.1x scale on 320x568
  viewports across both iOS and Android without horizontal overflow.

Motion, layout, and privacy rules
---------------------------------

- No spring bounce, no parallax, and no horizontal carousels.
- Card expansion uses a 220ms Curves.easeOutCubic size change. Feed
  navigation uses Scrollable.ensureVisible with 220ms easeOutCubic.
  Reduced-motion settings force zero animation duration and clamping
  scroll physics on iOS.
- The top 25 percent of the screen holds QuietPresenceHeader only: the
  Chairside wordmark and the static companion line "Curated for quiet
  company in the chair" (zero WebSocket co-presence in v1.0 and zero
  interactive buttons).
- A 72dp bottom thumb bar (BottomThumbBar) holds Filter, Comfort, and
  Next card (switching to Back to top at the end of multi-card feeds,
  hiding Next card when visible count <= 1, and wrapping cleanly above
  1.5x text scale). Every thumb-bar target measures at least 56 by 56dp,
  with selectable left-hand or right-hand alignment.
- Card action pills (QuietNodButton and SaveForOncologistButton) measure
  at least 52dp tall.
- IosSafeFrame enforces system safe areas plus an extra 8dp bottom
  buffer on iOS above the Home Indicator clearance.
- Privacy invariants: CachedRestFeedRepository fetches published rows via
  one unparameterized GET request (?select=*&status=eq.published&
  retraction_status=eq.clear&order=published_at.desc&limit=360).
  Diagnosis filtering across 13 cancer_tag values plus Saved runs 100%
  on-device. Quiet Nods, saved bookmarks, comfort settings, and cached
  editions persist strictly in SharedPreferences / UserDefaults. Android
  enforces allowBackup="false", fullBackupContent="false", and
  data_extraction_rules.xml excluding sharedpref. iOS declares
  NSPrivacyTracking = false and CA92.1 in PrivacyInfo.xcprivacy. Release
  builds throw StateError if SUPABASE_URL or SUPABASE_ANON_KEY is
  absent and never fall back silently to bundled sample_edition.json.

Story cards, local actions, and the finite session
--------------------------------------------------

Layer 1 shows the credibility badge, cancer_tag/jurisdiction/date
metadata, a sentence-case headline, and a 2 to 3 sentence "Why this
matters" takeaway. The card summary area toggles Layer 2 in place via
unmerged Semantics nodes so VoiceOver and TalkBack keep Layer 1, Layer 2,
and the action pills distinct. Layer 2 shows the plain-English
breakdown, study context and limits, any dated correction_note, an HTTPS
primary source button, and a "Report an issue" mailto link to
editorial@readchairside.com.

Below Layer 1/2 sit local-only "Send a quiet nod" and "Save for my
oncologist" pills plus the "Study notes" toggle. The feed ends with
EndOfFeedCard ("You're all caught up for today. Rest easy.") and a
concise medical disclaimer. ComfortSettingsSheet also exposes
AboutSafetySheet containing the verbatim non-medical-device disclaimer,
AI/editorial disclosure, and links to https://readchairside.com/privacy
and https://readchairside.com/editorial-standards.

Verified four-lane source registry
----------------------------------

Active sources live in supabase/seed/0001_sources_and_sample_stories.sql:

1. Regulatory approvals and safety labels:
   - FDA Biologics RSS and FDA Press Releases RSS (fda.gov).
   - openFDA Drug Approvals API (api.fda.gov/drug/drugsfda.json) with
     openFDA Drug Label enrichment (api.fda.gov/drug/label.json).
2. Peer-reviewed human clinical and supportive-care journals:
   - PubMed E-utilities (esearch -> efetch XML) for Tier 1B top-11
     clinical oncology journals and Tier 1C supportive-care journals,
     filtered to Neoplasms[MeSH], Humans[MeSH], and Phase II/III trials,
     RCTs, or guidelines while excluding Mice, Rats, and Cell Line,
     Tumor.
   - Europe PMC REST search (ebi.ac.uk/europepmc/webservices/rest/search
     with SRC:MED) as a live fallback.
3. Systematic reviews and trial registries:
   - PubMed Completed Cochrane Oncology and Supportive Care Reviews
     (excluding protocol titles).
   - ClinicalTrials.gov API v2 (clinicaltrials.gov/api/v2/studies) for
     trial overallStatus and primaryOutcomes verification.
4. Public oncology societies:
   - NCI Cancer Currents RSS and NCI News Releases RSS (cancer.gov).
   - ESMO Oncology News RSS (esmo.org).
   - MASCC Supportive Care RSS (mascc.org).

Legacy NPR, STAT News, Nature RSS, FDA Drugs, and FDA DISCO endpoints
from pre-v1.0 drafts are retired and deactivated in the seed migration.

Database schema and Row Level Security
--------------------------------------

Migrations supabase/migrations/0001_initial_schema.sql and
0002_hardening.sql define:

- evidence_stage enum: fda_approval, phase_3_trial, phase_2_trial,
  phase_1_trial, real_world_outcomes, supportive_care_guideline.
- editorial_status enum: quarantined_auto, in_review, published,
  rejected_human, archived.
- cancer_tag enum (13 values): Breast, Lung, Colorectal & GI, Blood &
  Marrow, Prostate, Gynecologic, Melanoma, Kidney & Bladder, Brain & CNS,
  Head & Neck, Sarcoma, Supportive Care, Other & Multi-Cancer.
- sources: verified endpoint registry with widened source_kind check
  ('api', 'rss', 'reference', 'pubmed_query', 'europe_pmc_query').
- raw_candidates: fetched items with unique dedupe_key ('url:<sha256>'),
  ingest_status ('pending_vet', 'vetted_pass', 'vetted_fail',
  'skipped_duplicate'), extracted_ids jsonb, and story_cluster_key.
- stories: editorial drafts and published cards including source_name,
  edition_date, source_published_at, jurisdiction, approval_pathway,
  is_supportive_care, reviewed_by, reviewed_at, archived_at,
  retraction_status ('clear', 'flagged', 'retracted', 'withdrawn'),
  retraction_checked_at, correction_note, unique raw_candidate_id, and
  HTTPS primary_source_url constraint.
- curation_audit_logs: four 0-25 rubric scores, generated
  composite_score, hard_fail_triggered, hard_fail_reasons,
  validator_warnings, and raw_llm_json.
- editor_allowlist: allowlisted human editors (self-read RLS for
  authenticated callers; writes restricted to service_role).

Public SELECT RLS on public.stories permits reads only where
status = 'published' and retraction_status = 'clear'. Execute privileges
on public.send_quiet_nod(uuid, text) are revoked from public, anon, and
authenticated for Apple "Data Not Collected" parity.

Ingestion, vetting, retraction, and admin pipeline
--------------------------------------------------

All cron Edge Functions require POST with constant-time
X-Chairside-Cron-Secret authentication (supabase/functions/_shared/edge_auth.ts).

1. ingest-feeds fetches active sources using a 15-second timeout,
   CDATA-safe RSS/Atom/RDF, PubMed, Europe PMC, and openFDA adapters,
   and HTTP-200 HTML bot-wall detection.
2. prefilter.ts enforces oncology relevance on general feeds, word-
   boundary human-cohort vs preclinical filtering (mice, rats, murine,
   xenografts, organoids, cell lines), and excludes press-release wires
   (prnewswire, businesswire, globenewswire, eurekalert, accesswire),
   STAT+ paywalls, protocols, errata, recalls, and risk-only scare items.
3. dedupe.ts computes canonical url:<sha256> dedupe keys, extracts
   DOI/PMID/NCT IDs, groups cross-outlet coverage by story_cluster_key,
   and ranks authority (us_fda 100 > peer_reviewed_journal 80 >
   nci_society 60 > secondary 40) so secondary summaries never suppress
   primary regulatory or peer-reviewed records.
4. vet-candidates runs Crossref/Retraction Watch DOI integrity checks,
   resolves PMID -> NCT via Europe PMC Annotations, checks
   ClinicalTrials.gov v2 status (auto-quarantining TERMINATED/WITHDRAWN
   studies) and primaryOutcomes, wraps untrusted source fields in XML-
   escaped <untrusted_candidate_data> tags, and calls the Science Editor
   model with ESMO-MCBS/GRADE calibration.
5. Code enforces the editorial gate: composite_score >= 76,
   evidence_stage_score >= 15, constructive_hope_score >= 18, and
   hard_fail_triggered === false.
6. post_validator.ts rejects straight-quote violations, exclamation
   marks, em/en dashes, 12 banned hype/martial stem rules, empty fields,
   word/sentence overruns, non-HTTPS URLs, ungrounded numbers (with
   normalization for commas, .0 decimals, Roman/Arabic phases, and HR
   complements), and relative risk reductions missing an absolute
   metric. It locks primary_source_url verbatim from raw_candidates.
7. check-retractions sweeps clear published stories against Crossref and
   HTTPS source liveness and flags compromised rows
   (retraction_status = 'flagged') for immediate RLS removal.
8. admin-stories authenticates callers against public.editor_allowlist,
   re-runs validateDraft and validateCorrectionNote server-side on
   approve, edit_and_approve, and add_correction, and enforces the 6-
   story daily edition cap with up to 2 reserved supportive-care slots.

Static Cloudflare Pages surface and CI/CD
-----------------------------------------

- tools/build_cloudflare_site.sh assembles dist_site/ from zero-JS
  public pages (site/index.html, privacy.html, editorial-standards.html),
  shared CSS and icons, Cloudflare security/CSP rules (site/_headers),
  and the Clinical Review Workbench (admin/).
- .github/workflows/ci.yml runs domain/icon hygiene checks, Cloudflare
  site build verification, Deno tests, Flutter analyze and test,
  Android release .aab build, and 16 KB ELF LOAD alignment verification.
- .github/workflows/release-android.yml and release-ios.yml automate
  signed Play Store (.aab) and App Store / TestFlight (.ipa) builds.
