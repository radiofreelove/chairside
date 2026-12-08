# Chairside Charter

## 1. Mission and Stewardship

Chairside ([readchairside.com](https://readchairside.com), bundle/application ID `com.readchairside.app`) is an independent public-interest software and science-editorial project maintained by `the Editor` (`editorial@readchairside.com`).

Chairside exists to give people sitting in chemotherapy infusion chairs a calm, finite, zero-pressure edition of verified human advances in cancer care and supportive-care symptom relief. Every design, data-modeling, and editorial rule in this repository serves a reader who may have an IV line in one arm, low cognitive bandwidth from premedication, and a rightful expectation of complete privacy.

---

## 2. Editorial Scope

Chairside publishes plain-English clinical summaries across 13 `cancer_tag` categories (`Breast`, `Lung`, `Colorectal & GI`, `Blood & Marrow`, `Prostate`, `Gynecologic`, `Melanoma`, `Kidney & Bladder`, `Brain & CNS`, `Head & Neck`, `Sarcoma`, `Other & Multi-Cancer`, and `Supportive Care`), drawing strictly from four verified public source lanes:

1. **Regulatory approvals and labels:** U.S. Food and Drug Administration (FDA) Biologics and Press Releases RSS feeds, openFDA Drug Approvals API, and openFDA Drug Label enrichment.
2. **Peer-reviewed human clinical and supportive-care journals:** PubMed E-utilities and Europe PMC (`SRC:MED`) scoped to Tier 1B clinical oncology journals and Tier 1C supportive-care journals, restricted to human trials, guidelines, and systematic reviews.
3. **Systematic reviews and trial registries:** Completed Cochrane Oncology and Supportive Care reviews (protocols excluded) and ClinicalTrials.gov API v2 trial-status and primary-outcome verification.
4. **Public oncology societies:** NCI Cancer Currents and News Releases, ESMO Oncology News, and MASCC Supportive Care updates.

---

## 3. Clinical-Verification Boundaries

Chairside maintains hard architectural boundaries between automated assistance, editorial verification, and medical care:

1. **Not a medical device:** Chairside is an informational reading companion only. It does not diagnose, treat, cure, or prevent any medical condition, does not calculate doses, and does not provide clinical decision support or personalized treatment advice.
2. **Human publication gate:** No automated scraper or language model can publish directly to readers. Every candidate passes deterministic prefiltering, Crossref/Retraction Watch and ClinicalTrials.gov v2 checks, XML-isolated rubric scoring (`composite >= 76`, `evidence_stage >= 15`, `constructive_hope >= 18`, zero hard fails), deterministic numeric/style verification in `post_validator.ts`, and explicit approval by an allowlisted human editor (`public.editor_allowlist`) inside `/admin/`.
3. **Absolute plus relative framing:** Relative risk reductions require an accompanying absolute metric (such as median months, response proportions, or percentage-point differences) and explicit study limitations in `study_context`.
4. **Verbatim primary links:** Every card locks `primary_source_url` verbatim to the ingested `https://` source URL (`stories_primary_source_url_https_check`).
5. **Post-publication retraction safety:** Published stories undergo weekly automated `check-retractions` sweeps against Crossref/Retraction Watch and HTTPS source liveness. Compromised rows transition to `retraction_status = 'flagged'` and are hidden immediately by Row Level Security.

---

## 4. Explicit Non-Goals

Chairside intentionally excludes features and patterns that create noise, surveillance risk, or false hope:

- **No user accounts or profiles:** No logins, passwords, email collection, or cross-session identity.
- **No infinite scroll:** Every reading session ends cleanly at `AppConfig.sessionCap = 6` followed by [`EndOfFeedCard`](app/lib/src/features/feed/end_of_feed_card.dart) ("You're all caught up for today. Rest easy.").
- **No miracle or martial language:** Copy bans hype and battle terms (`cure`, `cured`, `cures`, `miracle`, `breakthrough`, `game-changer`, `magic bullet`, `silver bullet`, `war on cancer`, `fighting`, `battling`, `warrior`, `lose the battle`, `revolutionary`) plus exclamation marks, em dashes, and en dashes.
- **No preclinical animal or cell hype:** Mouse, rat, murine, xenograft, organoid, and cell-line items without human clinical markers are dropped before editorial review.
- **No sterile hospital blue or pure white:** Pure white (`#FFFFFF`) and blue-cast surfaces are forbidden across both Warm Dark and Warm Paper palettes.
- **No medical advice, diagnosis, triage, or dosing:** Zero personalized guidance or symptom scoring.
- **No press-release wires, paywalls, or alternative-medicine claims:** Commercial press wires (`prnewswire`, `businesswire`, `globenewswire`, `eurekalert`, `accesswire`), `STAT+:` paywall teasers, single-hospital promotional pieces, and unverified alternative claims are excluded.
- **No audio, meditations, comments, or chat:** Zero social threads, zero live chat, and zero user-facing AI chatbots.

---

## 5. Non-Negotiable Patient-Privacy and Chemotherapy-Ergonomics Guarantees

### Patient Privacy ("Data Not Collected")

1. **Zero tracking and zero analytics SDKs:** `NSPrivacyTracking` is `false` in `PrivacyInfo.xcprivacy`. Chairside collects zero advertising IDs, telemetry, crash beacons, or behavioral profiles (Apple `Data Not Collected`; Google Play `No data collected`).
2. **Unparameterized network reads:** The client issues a single unparameterized `GET /rest/v1/stories` request (`limit=360`) and runs 100% of diagnosis filtering locally in memory. `cancer_tag` never appears in any URL, query parameter, header, or server log.
3. **Zero user data sent to AI models:** Language-model drafting runs offline on public scientific sources only during editorial ingestion. Zero reader inputs, topic choices, or device tokens ever reach an AI endpoint.
4. **Local-only state with backup lockdown:** Topic filters, comfort settings, offline cache, Quiet Nods (`chairside_nodded_ids_v1`), and "Save for my oncologist" bookmarks (`chairside_saved_ids_v1`) reside exclusively in on-device `SharedPreferences` (`CA92.1`). `public.send_quiet_nod` is revoked from `public`, `anon`, and `authenticated`. Android sets `android:allowBackup="false"`, `android:fullBackupContent="false"`, and `data_extraction_rules.xml` excluding `sharedpref`.
5. **Discreet home-screen presence:** The launcher icon and title read strictly `Chairside`, displaying zero medical or oncology words on the user's device home screen.

### Chemotherapy-Chair Ergonomics and Accessibility

1. **Warm Dark default:** `#1A1715` charcoal canvas and `#EDE6DC` cream text minimize glare in dim infusion rooms, paired with Warm Paper (`#EFE8DC`) for bright clinics.
2. **Gloved/fatigued touch geometry:** Card action pills measure `>= 52dp` tall; bottom thumb-bar targets measure `>= 56dp` across with selectable left-hand or right-hand alignment and a zero-button top 25% masthead zone.
3. **Typography and `3.1x` Dynamic Type reflow:** Offline bundled `Source Serif 4`, `Atkinson Hyperlegible Next`, and `Atkinson Hyperlegible Mono` pair `1.0x`/`1.2x`/`1.4x` in-app scaling with verified OS Dynamic Type reflow up to `3.1x` on `320x568` viewports on both iOS and Android.
4. **WCAG 2.2 AA/AAA and non-text contrast:** Primary text meets `>= 7.0:1` across canvas, card, and well; secondary text meets `>= 6.5:1` on canvas; interactive borders (`controlBorder`) meet `>= 3.0:1` (WCAG 1.4.11); reduced-motion settings clamp scroll physics and card expansion transitions.
