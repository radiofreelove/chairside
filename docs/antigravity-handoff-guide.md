Chairside - Antigravity Handoff Guide
=====================================

This guide documents the complete v1.0 repository layout, verification
commands, required secrets, mockup rules, and production launch
checklist for Chairside (https://readchairside.com, com.readchairside.app),
maintained by the Editor (editorial@readchairside.com).

Repository map
--------------

- app/ - Offline-first Flutter 3.50 native client (iOS, Android, Web):
  - app/pubspec.yaml - package:material_ui, package:cupertino_ui,
    flutter_riverpod, shared_preferences, http, url_launcher, and
    bundled offline fonts.
  - app/lib/main.dart - ChairsideApp root widget and entry point.
  - app/lib/src/core/config/app_config.dart - sessionCap = 6,
    feedFetchLimit = 360, httpTimeout = 12s, canonical readchairside.com
    URLs, editorial@readchairside.com, verbatim disclaimers, and
    SUPABASE_URL / SUPABASE_ANON_KEY dart-defines.
  - app/lib/src/core/links/safe_url_launcher.dart - strict https/mailto
    validation, encoded issue-report mailto builder, and calm fallback
    snackbar UX.
  - app/lib/src/design_system/ - CompanionTokens (Warm Dark default and
    Warm Paper light mode with WCAG 1.4.11 controlBorder),
    CompanionTheme, TypographyScale (13.5sp mono badges, tabular
    figures), AdaptiveControls (haptics and reduced-motion physics),
    and IosSafeFrame.
  - app/lib/src/features/copresence/quiet_presence_header.dart - static
    passive masthead (QuietPresenceHeader) with zero interactive buttons
    in the top 25% zone and zero WebSocket co-presence in v1.0.
  - app/lib/src/features/feed/ - Story, EditionPayload, FeedRepository
    (MockFeedRepository for debug/profile, CachedRestFeedRepository with
    unparameterized GET and fail-fast release guard), FeedNotifier
    (local SharedPreferences nod and bookmark persistence), FeedScreen,
    StoryCard, TwoLayerStoryCard, QuietNodButton,
    SaveForOncologistButton, and EndOfFeedCard.
  - app/lib/src/features/filters/ - ComfortPreferencesNotifier (13-tag
    cancer_tag migration and JSON storage), DiagnosisFilterSheet,
    ComfortSettingsSheet, AboutSafetySheet, and state-aware
    BottomThumbBar.
  - app/assets/fonts/ - bundled Source Serif 4, Atkinson Hyperlegible
    Next, and Atkinson Hyperlegible Mono TTF files.
  - app/assets/mock/sample_edition.json - bundled 6-story sample
    edition matching supabase/seed/0001_sources_and_sample_stories.sql.
  - app/android/ and app/ios/ - Android API 36 / allowBackup="false" /
    data_extraction_rules.xml and iOS PrivacyInfo.xcprivacy (CA92.1,
    NSPrivacyTracking = false, ITSAppUsesNonExemptEncryption = false,
    ExportOptions.plist, opaque RGB brand icons).
  - app/test/chairside_test.dart - 21 unit and widget tests.
  - app/test/mockups/generate_ios_mockups_test.dart - 6 Retina golden
    mockup generators/tests (iOS and Android).
- supabase/ - PostgreSQL schema, seed, and Deno Edge Functions:
  - supabase/migrations/0001_initial_schema.sql - initial enums, tables,
    indexes, and RLS.
  - supabase/migrations/0002_hardening.sql - raw_candidates ingest status
    and extracted_ids, 13-value cancer_tag enum, stories editorial,
    jurisdiction, and retraction columns, send_quiet_nod lockdown,
    retraction-aware public RLS, and editor_allowlist.
  - supabase/seed/0001_sources_and_sample_stories.sql - verified 4-lane
    active source registry and 6 clinically verified sample stories.
  - supabase/functions/_shared/ - edge_auth.ts, supabase_client.ts,
    dedupe.ts, prefilter.ts, science_editor_prompt.ts, and
    post_validator.ts, tested by _shared/tests/pipeline_test.ts (14
    tests) and _shared/tests/functions_test.ts (8 tests).
  - supabase/functions/ingest-feeds/index.ts - multi-adapter ingestion.
  - supabase/functions/vet-candidates/index.ts - Crossref/CT.gov checks,
    XML-isolated vetting, and deterministic validation.
  - supabase/functions/check-retractions/index.ts - weekly post-publish
    retraction and HTTPS liveness sweep.
  - supabase/functions/admin-stories/index.ts - allowlisted human
    editor backend with server-side post_validator re-verification.
- site/ and admin/ - Zero-JS public Cloudflare Pages site (/, /privacy,
  /editorial-standards, styles.css, _headers) and the authenticated
  Clinical Review Workbench (/admin/ with offline Demo Mode).
- tools/ - build_cloudflare_site.sh (assembles dist_site/) and
  generate_brand_icons.py (deterministic non-medical brand icon suite).
- docs/ - architecture-and-editorial-spec.md, antigravity-handoff-guide.md,
  docs/mockups/ (01 through 07 PNGs plus chairside_ios_preview.html), and
  docs/store/submission-playbook.md.
- .github/workflows/ - ci.yml, release-android.yml, and release-ios.yml.

Verification commands
---------------------

Run every command from the repository root unless a line changes into
app/:

- bash tools/build_cloudflare_site.sh
- deno test supabase/functions/
- cd app && flutter pub get && flutter analyze && flutter test
- cd app && flutter test --update-goldens test/mockups/generate_ios_mockups_test.dart

Do not run heavy Android Gradle release builds unnecessarily in local
resource-constrained environments; .github/workflows/ci.yml builds the
release .aab and checks 16 KB ELF LOAD alignment on every push and PR.

Required secrets
----------------

Backend and Edge Function secrets:
- SUPABASE_URL - production Supabase project URL.
- SUPABASE_ANON_KEY - public Supabase anon/publishable key.
- SUPABASE_SERVICE_ROLE_KEY - Edge Functions only (never ship in client).
- CHAIRSIDE_CRON_SECRET - shared secret checked via constant-time
  comparison on X-Chairside-Cron-Secret for ingest-feeds,
  vet-candidates, and check-retractions.
- LLM_API_KEY, LLM_API_URL, LLM_MODEL - Science Editor endpoint config
  for vet-candidates.
- NCBI_API_KEY - NCBI E-utilities key for PubMed ingestion.
- ADMIN_ALLOWED_ORIGIN - strict exact-match CORS origin allowlist for
  admin-stories (set `ADMIN_ALLOWED_ORIGIN=https://readchairside.com` in
  production; optionally comma-separated with an explicit localhost dev
  port such as `http://localhost:8788` only when testing locally). Never
  unset or use `*` in production; mismatched origins receive HTTP 403
  on state-changing requests with no `Access-Control-Allow-Origin` header.
- ADMIN_REQUIRE_MFA - optional boolean override for `admin-stories`
  (defaults to required / `true` in production); editors must verify
  TOTP MFA (`aal2`) before any write action succeeds, and accounts with
  any verified factor enrolled always require `aal2`.

For Android Play Console and Apple App Store Connect signing secrets
(ANDROID_KEYSTORE_BASE64, APPLE_*, APP_STORE_CONNECT_*), see Section 5
of docs/store/submission-playbook.md.

Mockup rule for every UI pull request
-------------------------------------

Whenever intentional UI changes affect layout, typography, colors, or
sheets, regenerate the 6 Retina golden PNGs:

cd app && flutter test --update-goldens test/mockups/generate_ios_mockups_test.dart

Inspect the resulting PNGs under docs/mockups/ (01 through 05 plus 07),
alongside 06_ios_editor_queue.png and docs/mockups/chairside_ios_preview.html,
and include the updated PNGs in the pull request.

Verified v1.0 baseline status
-----------------------------

- flutter analyze exits 0 with zero errors or deprecation notices.
- flutter test passes 27 tests (21 in test/chairside_test.dart plus 6
  golden mockup tests in test/mockups/generate_ios_mockups_test.dart).
- deno test supabase/functions/ passes 22 tests (14 in pipeline_test.ts
  plus 8 in functions_test.ts).
- bash tools/build_cloudflare_site.sh outputs dist_site/ cleanly with
  strict site/_headers CSP rules.
- GitHub Actions ci.yml enforces domain/icon hygiene, static site build,
  Deno tests, Flutter analyze/test, Android .aab build, and 16 KB ELF
  LOAD alignment (>= 0x4000) across all packaged .so binaries.

Production launch checklist
---------------------------

Follow docs/store/submission-playbook.md for full copy and store forms:

1. Deploy supabase/migrations/0001_initial_schema.sql,
   0002_hardening.sql, and supabase/seed/0001_sources_and_sample_stories.sql,
   then insert editor user UUIDs into public.editor_allowlist.
2. Deploy ingest-feeds, vet-candidates, check-retractions, and
   admin-stories Edge Functions with backend secrets and configure cron
   triggers using X-Chairside-Cron-Secret.
3. Connect radiofreelove/chairside to Cloudflare Pages using
   bash tools/build_cloudflare_site.sh -> dist_site/, attach
   readchairside.com, and configure Email Routing for
   editorial@readchairside.com.
4. Configure GitHub Actions release secrets and tag v1.0.x (or trigger
   workflow_dispatch) to ship signed Android .aab and iOS .ipa builds.
