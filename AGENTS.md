# AGENTS.md - Chairside Contributor and Agent Guardrails

Every human contributor and automated coding agent modifying this repository must satisfy the four non-negotiable invariants below before opening a pull request or pushing to `main`.

---

## 1. Zero-PII and "Data Not Collected" Privacy Invariants

1. **Single unparameterized feed request:** [`CachedRestFeedRepository.buildFeedUri`](app/lib/src/features/feed/feed_repository.dart) must issue one unparameterized `GET /rest/v1/published_stories?order=edition_date.desc,published_at.desc&limit=360`. Never append `cancer_tag`, user selections, search strings, or device identifiers to any URL, HTTP header, or RPC payload.
2. **100% on-device filtering and local state:** Topic filtering (`cancer_tag` and `Saved`), comfort settings (`chairside_comfort_preferences_v1`), Quiet Nod toggles (`chairside_nodded_ids_v1`), "Save for my oncologist" bookmarks (`chairside_saved_ids_v1`), saved story snapshots (`chairside_saved_snapshots_v1`), and clinic visit notes (`chairside_visit_note_v1`) must stay local in `SharedPreferences` / `NSUserDefaults`, with the temporary offline edition cache stored separately as `chairside_cached_edition_v2.json` in the app cache directory.
3. **Keep `send_quiet_nod` locked down:** Do not re-grant execute permissions on `public.send_quiet_nod` to `public`, `anon`, or `authenticated` (`supabase/migrations/0002_hardening.sql`), and do not add network telemetry, analytics SDKs, crash beacons, or WebSocket co-presence clients without explicit architectural review.
4. **Preserve Android and iOS privacy manifests:** Keep `android:allowBackup="false"`, `android:fullBackupContent="false"`, and `android:dataExtractionRules="@xml/data_extraction_rules"` (excluding `sharedpref`) in `app/android/app/src/main/AndroidManifest.xml`, and keep `NSPrivacyTracking = false`, empty `NSPrivacyCollectedDataTypes`, and `NSPrivacyAccessedAPICategoryUserDefaults` reason `CA92.1` in `app/ios/Runner/PrivacyInfo.xcprivacy`.
5. **Release fail-fast safety:** `defaultFeedRepository(isReleaseMode: true)` must throw `StateError` when `SUPABASE_URL` or `SUPABASE_ANON_KEY` is missing, and offline/corrupt network failures in release builds must never fall back silently to `assets/mock/sample_edition.json`.
6. **Zero user data to AI:** Never pass reader behavior, preferences, or device metadata to any LLM API.
7. **Canonical domain hygiene:** Never introduce superseded `.ai` or bare `.app` domain variants. Canonical public identifiers are `https://readchairside.com`, `com.readchairside.app`, and `editorial@readchairside.com`.

---

## 2. Clinical Pipeline and `post_validator.ts` Invariants

1. **Primary `https://` URLs locked verbatim:** `validateDraft` in [`post_validator.ts`](supabase/functions/_shared/post_validator.ts) must lock `primary_source_url` verbatim to `raw_candidates.external_url` and enforce `https://` (`stories_primary_source_url_https_check`).
2. **Pre-vetting clinical integrity checks:** `vet-candidates` must preserve Crossref/Retraction Watch DOI integrity checks (`checkCrossrefIntegrity`), Europe PMC annotation PMID-to-NCT lookup, ClinicalTrials.gov v2 status/primary-outcome verification (`TERMINATED`/`WITHDRAWN` quarantine and `<clinicaltrials_registry_metadata>` injection), and XML-escaped `<untrusted_candidate_data>` prompt boundaries.
3. **Code-enforced rubric gate:** `passesEditorialGate` in `vet-candidates` must enforce `composite_score >= 76`, `evidence_stage_score >= 15`, `constructive_hope_score >= 18`, and `hard_fail_triggered === false` in code, never delegating pass/fail authority solely to LLM text output.
4. **Deterministic `post_validator.ts` rules:** Preserve all 12 banned hype/martial stem rules (`BANNED_STEM_RULES`), word/sentence limits (`FIELD_LIMITS`), straight-quote/zero-exclamation/zero-dash checks (`checkStyleAndBannedStems`), normalized numeric grounding (`canonicalizeNumberToken`, `extractPhasesAndNumbers`, `addHrComplementNumbers`), and mandatory absolute metric pairing whenever relative risk reduction framing appears.
5. **Authenticated admin and cron protection:** Cron Edge Functions (`ingest-feeds`, `vet-candidates`, `check-retractions`) must verify POST requests via constant-time `X-Chairside-Cron-Secret` comparison ([`edge_auth.ts`](supabase/functions/_shared/edge_auth.ts)). `admin-stories` must verify caller JWTs against `public.editor_allowlist` and always re-run `validateDraft` and `validateCorrectionNote` server-side before saving or publishing.
6. **Retraction-aware RLS and 13-tag enum parity:** Public SELECT on `public.stories` must stay restricted to `status = 'published' and retraction_status = 'clear'`. Keep the 13 `cancer_tag` enum values identical across `supabase/migrations/0002_hardening.sql`, `supabase/functions/_shared/science_editor_prompt.ts`, and `ComfortPreferences.diagnosisTags` in `app/lib/src/features/filters/comfort_preferences.dart`.

---

## 3. Flutter 3.50 (`material_ui`/`cupertino_ui`) and WCAG 2.2 Accessibility Floors

1. **Separated Material/Cupertino imports:** Import `package:material_ui/material_ui.dart` and `package:cupertino_ui/cupertino_ui.dart` instead of legacy `package:flutter/material.dart`.
2. **Color and contrast floor ([`companion_tokens.dart`](app/lib/src/design_system/companion_tokens.dart)):**
   - Never introduce `#FFFFFF` or sterile hospital blue (`b <= max(r, g) + 0.08`).
   - Preserve `primaryText >= 7.0:1` across `canvas`, `card`, and `well`, `secondaryText >= 6.5:1` on `canvas`, and `controlBorder >= 3.0:1` (WCAG 1.4.11 Non-text Contrast) across all three surfaces in both Warm Dark and Warm Paper.
3. **Offline fonts only:** Load `SourceSerif4`, `AtkinsonHyperlegibleNext`, and `AtkinsonHyperlegibleMono` from bundled TTF files under `app/assets/fonts/`. Never add Google Fonts or runtime font downloads.
4. **Ergonomics, Semantics, and `3.1x` Dynamic Type:**
   - Maintain `>= 52dp` pill heights (`QuietNodButton`, `SaveForOncologistButton`, `AboutSafetySheet` links) and `>= 56dp` thumb-bar hit targets (`BottomThumbBar`).
   - Preserve zero interactive controls in the top 25% `QuietPresenceHeader` zone.
   - Maintain `Semantics` (`header`, `toggled`, `selected`, `expanded`, unmerged card buttons), reduced-motion clamping (`disableAnimationsOf`), and verified `3.1x` Dynamic Type overflow-free layout at `320x568` on iOS and Android.
5. **Icons and static site security:** Keep all iOS `AppIcon.appiconset/*.png` assets opaque RGB (`color_type = 2`, no `tRNS`) with zero stock Flutter icon hashes. Public Cloudflare Pages routes (`/`, `/privacy`, `/editorial-standards`) must ship zero JavaScript and preserve the strict CSP directives in [`site/_headers`](site/_headers).

---

## 4. Mandatory Pre-Push Verification Gates

Run every applicable check from the repository root before pushing changes:

1. **Domain and icon hygiene + Cloudflare Pages site build:**
   ```bash
   bash tools/build_cloudflare_site.sh
   ```
   Confirm `dist_site/` contains non-empty `index.html`, `privacy.html`, `editorial-standards.html`, `styles.css`, `_headers`, `favicon.png`, and `admin/index.html`, and verify zero superseded `.ai` or bare `.app` domain references (matching `.github/workflows/ci.yml`).
2. **Supabase Edge Function tests (`22` tests):**
   ```bash
   deno test supabase/functions/
   ```
3. **Flutter analysis and unit/widget/mockup tests (`27` tests):**
   ```bash
   cd app
   flutter pub get
   flutter analyze
   flutter test
   ```
4. **Golden mockups on any UI change:**
   ```bash
   cd app
   flutter test --update-goldens test/mockups/generate_ios_mockups_test.dart
   ```
   Commit updated PNGs under `docs/mockups/` whenever intentional UI changes alter visual snapshots.
5. **Android release verification (run in GitHub Actions [`.github/workflows/ci.yml`](.github/workflows/ci.yml) on push/PR):**
   - `flutter build appbundle --release` with `compileSdk = 36` / `targetSdk = 36`.
   - `readelf -lW` / `llvm-objdump -p` verification asserting `LOAD` segment alignment `>= 0x4000` (16 KB ELF page size compliance) across every packaged `.so` in `app-release.aab`.
