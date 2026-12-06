Chairside - Antigravity Handoff Guide
=====================================

This guide hands the Chairside groundwork to Antigravity for live
deployment. The repository holds a complete Flutter client, a Supabase
schema and seed, TypeScript vetting modules with tests, a mobile-first
Editor queue, and rendered iPhone mockups.

Repository map
--------------

- app/ - Flutter client for iOS, Android, and the web PWA.
  - app/lib/main.dart - ChairsideApp root widget and entry point.
  - app/lib/src/core/config/ - constants, sessionCap = 6, and the
    optional SUPABASE_URL and SUPABASE_ANON_KEY dart-defines. The app
    falls back to MockFeedRepository when both values are absent.
  - app/lib/src/design_system/ - CompanionTokens, CompanionTheme,
    TypographyScale, and IosSafeFrame.
  - app/lib/src/features/feed/ - Story and EditionPayload models,
    FeedRepository with Mock and Cached REST implementations,
    FeedNotifier, FeedScreen, TwoLayerStoryCard, EndOfFeedCard, and
    QuietNodButton.
  - app/lib/src/features/copresence/ - PresenceService,
    MockPresenceService, RealtimePresenceWrapper with the 3-reader
    privacy floor, and QuietPresenceHeader.
  - app/lib/src/features/filters/ - ComfortPreferencesNotifier with
    SharedPreferences persistence, DiagnosisFilterSheet,
    ComfortSettingsSheet, and BottomThumbBar.
  - app/assets/fonts/ - bundled Source Serif 4, Atkinson Hyperlegible
    Next, and Atkinson Hyperlegible Mono TTF files. Builds work fully
    offline.
  - app/assets/mock/sample_edition.json - the bundled 6-story edition.
  - app/test/chairside_test.dart - unit and widget tests.
  - app/test/mockups/generate_ios_mockups_test.dart - the iPhone
    Retina golden mockup generator.
- supabase/migrations/0001_initial_schema.sql - enums, tables, indexes,
  RLS, and the send_quiet_nod RPC.
- supabase/seed/0001_sources_and_sample_stories.sql - verified source
  endpoints and the 6 sample published stories.
- supabase/functions/_shared/ - dedupe.ts, prefilter.ts,
  science_editor_prompt.ts, and post_validator.ts, with fixture tests
  in _shared/tests/pipeline_test.ts.
- supabase/functions/ingest-feeds/index.ts - feed ingestion.
- supabase/functions/vet-candidates/index.ts - candidate vetting.
- admin/ - The Editor review queue in plain HTML, CSS, and JavaScript.
  Demo Mode runs offline with 4 sample candidates.
- docs/mockups/ - the 5 iPhone Retina PNG mockups, the Editor queue
  screenshot, and chairside_ios_preview.html.
- .github/workflows/ci.yml - Flutter and Deno test workflow.
- binaries/ and tools/restore_binaries.py - a base64 pack of every
  binary file (fonts, mockup PNGs, app icons) with a restore script.
  The GitHub snapshot push carries text files only, so run
  python3 tools/restore_binaries.py once after cloning from GitHub to
  recreate every binary at its original path before you build.

Test commands
-------------

Run every command from the repository root unless a line says
otherwise.

- cd app && flutter pub get
- cd app && flutter analyze
- cd app && flutter test test/chairside_test.dart
- cd app && flutter test --update-goldens test/mockups/generate_ios_mockups_test.dart
- cd app && flutter test test/mockups/generate_ios_mockups_test.dart
- cd app && flutter build web
- deno test supabase/functions/_shared/tests/pipeline_test.ts

The Flutter SDK in this workspace lives at $HOME/flutter-sdk. Add
$HOME/flutter-sdk/bin to PATH first. Deno lives at $HOME/bin/deno in
this workspace.

Required secrets
----------------

- SUPABASE_URL - the Supabase project URL.
- SUPABASE_ANON_KEY - the Supabase anonymous key for the client.
- SUPABASE_SERVICE_ROLE_KEY - Edge Functions only. Never ship this key
  in the client.
- LLM_API_KEY - the Science Editor model key for vet-candidates.
- NCBI_API_KEY - the NCBI E-utilities key for PubMed ingestion.

Mockup rule for every UI pull request
-------------------------------------

Antigravity must re-run the golden generator on every UI pull request:

flutter test --update-goldens test/mockups/generate_ios_mockups_test.dart

Antigravity must then surface the updated iPhone mockups from
docs/mockups/ and the interactive chairside_ios_preview.html in Canvas
on every UI pull request, so the reviewer can inspect every screen on
an iPhone before merge. A UI pull request without updated mockups in
Canvas is incomplete.

Three-PR finishing plan
-----------------------

Work one pull request per fresh chat. Type STOP after each PR merges
and start the next PR in a new chat.

PR 1 - Live backend
- Deploy the schema migration and the seed to the live Supabase
  project.
- Deploy the ingest-feeds and vet-candidates Edge Functions with the
  required secrets.
- Run one live ingestion pass and confirm that vetted candidates land
  in The Editor queue at admin/ in in_review status.
- Confirm that RLS returns published stories only to the client.

PR 2 - Visual polish and live presence
- Polish iOS Safari and iPhone viewport rendering, and tune typography
  spacing against the golden mockups.
- Wire Realtime Presence into RealtimePresenceWrapper and keep the
  3-reader privacy floor.
- Include before and after golden mockups in Canvas, per the mockup
  rule above.

PR 3 - Icons and release build
- Add the discreet Chairside home-screen icons with no medical or
  oncology words on the icon or the title.
- Verify the PWA service worker and offline behavior on a physical
  iPhone with Add to Home Screen.
- Configure the iOS release build and submit a TestFlight build.

Current groundwork status
-------------------------

- flutter analyze exits 0. The analyzer reports info-level notices
  only, and each notice flags the Flutter SDK deprecation of its own
  material.dart import in this SDK build.
- flutter test test/chairside_test.dart passes 7 tests.
- The golden generator passes 5 tests and writes 1179 by 2556 PNG
  files into docs/mockups/.
- flutter build web completes and writes app/build/web.
- deno test passes 11 backend tests.
- The full groundwork sits on GitHub at
  github.com/radiofreelove/chairside on branch main. The upload used
  the GitHub Contents API file by file, because the snapshot push
  route cannot create git trees through this App installation. Run
  python3 tools/restore_binaries.py after cloning to recreate the
  binary files from the pack in binaries/.
