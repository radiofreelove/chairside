# Chairside

Chairside ([readchairside.com](https://readchairside.com), bundle/application ID `com.readchairside.app`) is a calm, finite, zero-tracking oncology research and supportive-care reader built for people sitting in infusion chairs.

> **Editorial and Medical Notice:** Chairside is an independent public-interest software and science-editorial project maintained by `the Editor` (`editorial@readchairside.com`). Chairside is not a medical device, does not diagnose, treat, cure, or prevent any medical condition, and does not provide medical advice. Always review published studies, clinical trials, and symptom management with your oncology care team. See [`CHARTER.md`](CHARTER.md) for mission boundaries and [`docs/store/submission-playbook.md`](docs/store/submission-playbook.md) for store-compliance disclosures.

---

## Architecture Overview

Chairside separates patient reading, clinical source vetting, and editorial publishing across three focused surfaces:

1. **Offline-First Flutter 3.50 Native Client (`app/`)**
   - Built with `package:material_ui` (`^1.13.0`), `package:cupertino_ui` (`^1.1.8`), `flutter_riverpod` (`^2.6.1`), `shared_preferences` (`^2.3.2`), `http` (`^1.2.2`), and `url_launcher` (`^6.3.0`) on Dart `>=3.13.0 <4.0.0` and Flutter `>=3.47.0` (pinned to `3.50.0` in CI).
   - Ships bundled offline typography under `app/assets/fonts/` (`Source Serif 4`, `Atkinson Hyperlegible Next`, and `Atkinson Hyperlegible Mono`) so the client never makes runtime font network requests.
   - Presents a finite edition capped at 6 stories (`AppConfig.sessionCap = 6`) followed by [`EndOfFeedCard`](app/lib/src/features/feed/end_of_feed_card.dart) ("You're all caught up for today. Rest easy."), with an honest static masthead ([`QuietPresenceHeader`](app/lib/src/features/copresence/quiet_presence_header.dart): "Curated for quiet company in the chair", zero WebSocket co-presence in v1.0), two-layer progressive disclosure cards ([`TwoLayerStoryCard`](app/lib/src/features/feed/two_layer_story_card.dart)), and [`AboutSafetySheet`](app/lib/src/features/filters/about_safety_sheet.dart).
   - Renders Warm Dark by default (`#1A1715` canvas, `#24201D` card, `#2E2925` well, `#EDE6DC` primary text, `#B8AFA3` secondary text, `#857B71` `controlBorder`) and Warm Paper light mode (`#EFE8DC` canvas, `#F8F3EB` card, `#E6DEC9` well, `#231F1C` primary text, `#574E46` secondary text, `#786E62` `controlBorder`), with zero pure white (`#FFFFFF`) and zero sterile hospital blue.
   - Preserves zero-PII network privacy through [`CachedRestFeedRepository`](app/lib/src/features/feed/feed_repository.dart): issues a single unparameterized `GET /rest/v1/stories?select=*&status=eq.published&retraction_status=eq.clear&order=published_at.desc&limit=360` request and performs 100% of category filtering on-device across all 13 `cancer_tag` categories (`Breast`, `Lung`, `Colorectal & GI`, `Blood & Marrow`, `Prostate`, `Gynecologic`, `Melanoma`, `Kidney & Bladder`, `Brain & CNS`, `Head & Neck`, `Sarcoma`, `Other & Multi-Cancer`, `Supportive Care`), `All Cancer Advances`, and `Saved`. Release builds fail fast with `StateError` if `SUPABASE_URL` or `SUPABASE_ANON_KEY` is missing rather than falling back to `sample_edition.json`.
   - Keeps Quiet Nod (`chairside_nodded_ids_v1`), "Save for my oncologist" clinic bookmarks (`chairside_saved_ids_v1`), comfort preferences (`chairside_comfort_preferences_v1`), and cached editions (`chairside_cached_edition_v1`) strictly local in `SharedPreferences`. Android sets `android:allowBackup="false"`, `android:fullBackupContent="false"`, and `data_extraction_rules.xml` excluding `sharedpref`; iOS ships [`PrivacyInfo.xcprivacy`](app/ios/Runner/PrivacyInfo.xcprivacy) declaring `NSPrivacyTracking = false` and `NSPrivacyAccessedAPICategoryUserDefaults` reason `CA92.1`.
   - Enforces WCAG 2.2 AA/AAA text contrast (`>= 7.0:1` primary text on all surfaces; `>= 6.5:1` secondary text on canvas), `>= 3.0:1` non-text `controlBorder` contrast (WCAG 1.4.11), `>= 52dp` action pills, `>= 56dp` bottom thumb-bar controls with left/right handedness, full `Semantics` flags, reduced-motion animation clamping, and verified `3.1x` Dynamic Type reflow down to `320x568` on both iOS and Android.

2. **Four-Lane Structured Ingestion, Clinical Vetting, and Retraction Pipeline (`supabase/`)**
   - PostgreSQL + Row Level Security defined in [`0001_initial_schema.sql`](supabase/migrations/0001_initial_schema.sql) and [`0002_hardening.sql`](supabase/migrations/0002_hardening.sql), paired with the active source registry and verified sample stories in [`0001_sources_and_sample_stories.sql`](supabase/seed/0001_sources_and_sample_stories.sql). Public reads on `public.stories` are restricted to `status = 'published' and retraction_status = 'clear'`; `public.send_quiet_nod(uuid, text)` execution is revoked from `public`, `anon`, and `authenticated`.
   - **`ingest-feeds` ([`index.ts`](supabase/functions/ingest-feeds/index.ts)):** Polls PubMed E-utilities (Tier 1B top-11 clinical oncology journals, Tier 1C supportive-care journals, completed Cochrane oncology and supportive-care reviews), Europe PMC (`SRC:MED`) fallback, FDA Biologics RSS, FDA Press Releases RSS, openFDA Drug Approvals API with openFDA Drug Label enrichment, and NCI, ESMO, and MASCC RSS feeds. Includes a CDATA-safe XML/Atom/RDF parser, HTTP-200 HTML bot-wall detector, 15-second fetch timeout (`AbortSignal.timeout(15000)`), and constant-time `X-Chairside-Cron-Secret` auth ([`edge_auth.ts`](supabase/functions/_shared/edge_auth.ts)).
   - **`vet-candidates` ([`index.ts`](supabase/functions/vet-candidates/index.ts)):** Applies word-boundary human-cohort prefiltering ([`prefilter.ts`](supabase/functions/_shared/prefilter.ts)), canonical `url:<sha256>` deduplication and study-ID (`DOI`, `NCT`, `PMID`) cluster deduplication (`story_cluster_key`) with primary-authority promotion (`us_fda` 100 > `peer_reviewed_journal` 80 > `nci_society` 60 > `secondary` 40 in [`dedupe.ts`](supabase/functions/_shared/dedupe.ts)), Crossref/Retraction Watch DOI integrity checks, ClinicalTrials.gov v2 trial status and primary-outcome verification, XML-escaped `<untrusted_candidate_data>` ESMO-MCBS/GRADE rubric prompting ([`science_editor_prompt.ts`](supabase/functions/_shared/science_editor_prompt.ts)) with code-enforced gates (`composite >= 76`, `evidence_stage >= 15`, `constructive_hope >= 18`, `hard_fail_triggered === false`), and deterministic post-validation ([`post_validator.ts`](supabase/functions/_shared/post_validator.ts)) checking normalized numbers, HR complements, absolute plus relative risk framing, 12 banned hype/martial stem rules, and verbatim `https://` source URL locking.
   - **`check-retractions` ([`index.ts`](supabase/functions/check-retractions/index.ts)):** Weekly post-publish sweep checking clear published stories against Crossref/Retraction Watch and primary-source HTTPS liveness, automatically setting compromised rows to `retraction_status = 'flagged'` so public RLS hides them immediately.
   - **`admin-stories` ([`index.ts`](supabase/functions/admin-stories/index.ts)):** Authenticated Clinical Review Workbench backend verifying caller JWT membership in `public.editor_allowlist` and re-running `post_validator.ts` (`validateDraft` and `validateCorrectionNote`) server-side on every human approval, edit, or dated correction note.

3. **Pure Static Cloudflare Pages Site and Clinical Review Workbench (`site/`, `admin/`, `tools/build_cloudflare_site.sh` -> `dist_site/`)**
   - Zero-JavaScript, zero-tracker public pages (`/`, `/privacy`, `/editorial-standards`) with shared typography and responsive styling (`site/styles.css`) plus generated brand icons.
   - Authenticated Clinical Review Workbench (`/admin/`) supporting offline Demo Mode and live Supabase editor sign-in with strict human-only publication gates.
   - Enforced HTTP security and Content Security Policy headers in [`site/_headers`](site/_headers): `default-src 'none'` on public pages, `script-src 'self'` and `connect-src 'self' https://*.supabase.co` on `/admin/*`, plus `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, `Permissions-Policy`, `Cross-Origin-Opener-Policy`, and `Cross-Origin-Resource-Policy`.

---

## Visual Surface

Committed Retina mockups under [`docs/mockups/`](docs/mockups/) (and the interactive gallery at [`docs/mockups/chairside_ios_preview.html`](docs/mockups/chairside_ios_preview.html)) document all key states:

| Warm Dark Feed | Layer 2 Expanded | Warm Paper 140% Left-Hand | Diagnosis Filter Sheet |
| :---: | :---: | :---: | :---: |
| <img src="docs/mockups/01_ios_warm_dark_feed.png" width="210" alt="iOS Warm Dark feed"> | <img src="docs/mockups/02_ios_layer2_expanded.png" width="210" alt="iOS Layer 2 expanded story card"> | <img src="docs/mockups/03_ios_warm_paper_140pct_lefthand.png" width="210" alt="iOS Warm Paper 140 percent scale left-hand layout"> | <img src="docs/mockups/04_ios_diagnosis_filter_sheet.png" width="210" alt="iOS diagnosis filter sheet"> |
| [`01_ios_warm_dark_feed.png`](docs/mockups/01_ios_warm_dark_feed.png) | [`02_ios_layer2_expanded.png`](docs/mockups/02_ios_layer2_expanded.png) | [`03_ios_warm_paper_140pct_lefthand.png`](docs/mockups/03_ios_warm_paper_140pct_lefthand.png) | [`04_ios_diagnosis_filter_sheet.png`](docs/mockups/04_ios_diagnosis_filter_sheet.png) |

| Caught-Up End Card | Editor Review Queue | Android Comfort Sheet |
| :---: | :---: | :---: |
| <img src="docs/mockups/05_ios_caught_up_end_card.png" width="210" alt="iOS caught up end card"> | <img src="docs/mockups/06_ios_editor_queue.png" width="210" alt="iOS Clinical Review Workbench queue"> | <img src="docs/mockups/07_android_comfort_sheet.png" width="210" alt="Android comfort settings sheet"> |
| [`05_ios_caught_up_end_card.png`](docs/mockups/05_ios_caught_up_end_card.png) | [`06_ios_editor_queue.png`](docs/mockups/06_ios_editor_queue.png) | [`07_android_comfort_sheet.png`](docs/mockups/07_android_comfort_sheet.png) |

---

## Local Build and Verification

Run these commands from the repository root (unless noted):

### Flutter Static Analysis and Test Suite

```bash
cd app
flutter pub get
flutter analyze
flutter test
```

- `flutter analyze` passes with zero issues under `package:material_ui` and `package:cupertino_ui`.
- `flutter test` runs `27` tests (`21` unit and widget tests in [`app/test/chairside_test.dart`](app/test/chairside_test.dart) plus `6` Retina mockup verification tests in [`app/test/mockups/generate_ios_mockups_test.dart`](app/test/mockups/generate_ios_mockups_test.dart)).

### Supabase Edge Functions and Pipeline Tests

```bash
deno test supabase/functions/
```

- Runs `22` Deno tests (`14` in [`pipeline_test.ts`](supabase/functions/_shared/tests/pipeline_test.ts) and `8` in [`functions_test.ts`](supabase/functions/_shared/tests/functions_test.ts)).

### Cloudflare Pages Static Bundle

```bash
bash tools/build_cloudflare_site.sh
```

- Builds `dist_site/` with `/`, `/privacy`, `/editorial-standards`, `/styles.css`, `/_headers`, `/favicon.png`, `/icons/*`, and `/admin/*`.

### CI/CD Workflows

| Workflow | Trigger | Purpose |
| --- | --- | --- |
| [`ci.yml`](.github/workflows/ci.yml) | Push and PR on `main` | Legacy domain sweep, icon PNG/opacity verification, Cloudflare Pages site build, Deno tests (`22`), Flutter analyze and tests (`27`), Android release `.aab` build, and 16 KB ELF `LOAD` alignment verification across all packaged `.so` files. |
| [`release-android.yml`](.github/workflows/release-android.yml) | Tag `v*` or `workflow_dispatch` | Fail-fast secret check, signed Android App Bundle (`.aab`) build with `-PrequireReleaseSigning=true`, optional Play Console `internal` track upload, and artifact export. |
| [`release-ios.yml`](.github/workflows/release-ios.yml) | Tag `v*` or `workflow_dispatch` | Xcode 26 selection on macOS runner, keychain/provisioning setup, signed `.ipa` export (`com.readchairside.app`), and TestFlight upload via App Store Connect API key. |

---

## Clinical Summary Corrections and Steward Contact

If a published summary contains an inaccurate trial figure, dose, endpoint framing, broken primary link, or retraction that needs immediate review:

1. **Clinical summary mismatch issues:** Open an issue using the [Clinical Summary Mismatch form](.github/ISSUE_TEMPLATE/clinical-summary-mismatch.yml).
2. **Direct contact and urgent retractions:** Email `the Editor` at `editorial@readchairside.com` (see [`SECURITY.md`](SECURITY.md) for sensitive or security disclosures).

> **Privacy Warning:** Never include your name, diagnosis, patient identifiers, lab values, treatment center, or other personal medical or health details in GitHub Issues or emails to `editorial@readchairside.com`. GitHub Issues are public.

---

## Governance and Licensing

- [`CHARTER.md`](CHARTER.md) - Public mission, clinical verification scope, explicit non-goals, and patient-privacy/ergonomic guarantees.
- [`AGENTS.md`](AGENTS.md) - Enforceable contributor guardrails for Zero-PII privacy, clinical pipeline integrity, WCAG 2.2 accessibility, and pre-push gates.
- [`AUDIT_MANIFEST.md`](AUDIT_MANIFEST.md) - Verified v1.0 test inventory, computed WCAG contrast matrix, 16 KB ELF alignment evidence, CSP summary, and store compliance map.
- [`SECURITY.md`](SECURITY.md) - Vulnerability and clinical retraction disclosure instructions.
- [`LICENSE`](LICENSE) - MIT License covering all software source code, Flutter client, Edge Functions, validators, build scripts, and stylesheets.
- [`LICENSE-CONTENT.md`](LICENSE-CONTENT.md) - Creative Commons Attribution 4.0 International (`CC BY 4.0`) covering original editorial prose, rubric prompts, schemas, and documentation, with public-domain and publisher notices.
- [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) - License notices for bundled offline fonts (`Source Serif 4`, `Atkinson Hyperlegible Next`, `Atkinson Hyperlegible Mono`) and core open-source dependencies.
