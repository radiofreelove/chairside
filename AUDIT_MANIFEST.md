# Chairside v1.0 Audit Manifest

- **Release Version:** `1.0.0+1` (`app/pubspec.yaml`)
- **Bundle / Application ID:** `com.readchairside.app`
- **Public Domain:** `https://readchairside.com`
- **Steward Contact:** `the Editor` (`editorial@readchairside.com`)
- **Snapshot Date:** `2026-12-07`

---

## 1. Verified Test Inventory

| Surface | Command | Verified Scope | Count |
| --- | --- | --- | ---: |
| Flutter Unit & Widget Suite | `cd app && flutter test test/chairside_test.dart` | Token WCAG contrast, zero white/blue guard, 13-tag & style audit, unparameterized GET, release fail-fast config, offline cache & timeout recovery, corrupt prefs migration, `https`/`mailto` URL launcher, semantics flags, `3.1x` Dynamic Type on `320x568` (iOS + Android), reduced-motion clamping | 21 |
| Flutter Golden Mockup Suite | `cd app && flutter test test/mockups/generate_ios_mockups_test.dart` | Retina PNG verification for `01_ios_warm_dark_feed.png` through `05_ios_caught_up_end_card.png` plus `07_android_comfort_sheet.png` | 6 |
| Deno Pipeline Unit Suite | `deno test supabase/functions/_shared/tests/pipeline_test.ts` | Prefilter exclusions, word-boundary human vs preclinical checks, `url:<sha256>` dedupe, authority promotion, XML escaping, `post_validator.ts` normalized numbers, HR complements, absolute/relative framing, banned stems | 14 |
| Deno Edge Function Suite | `deno test supabase/functions/_shared/tests/functions_test.ts` | Constant-time `X-Chairside-Cron-Secret` auth, bot-wall detection, CDATA RSS/Atom/RDF + PubMed + Europe PMC + openFDA ingestion, Crossref & CT.gov quarantine, `check-retractions` flagging, `admin-stories` allowlist + `validateDraft` + supportive-care cap | 8 |
| **Total Automated Checks** | **`flutter test` + `deno test supabase/functions/`** | **All unit, widget, golden, pipeline, and Edge Function assertions** | **49** |

Static analysis (`cd app && flutter analyze`) passes with `0` errors, warnings, or deprecation notices on Flutter `3.50.0` (`package:material_ui` and `package:cupertino_ui`).

---

## 2. Computed WCAG 2.2 Contrast Matrix

All values below are computed from the sRGB luminance definitions in [`companion_tokens.dart`](app/lib/src/design_system/companion_tokens.dart) and verified in [`chairside_test.dart`](app/test/chairside_test.dart):

### Warm Dark (Default)

Surfaces: `canvas = #1A1715`, `card = #24201D`, `well = #2E2925`.

| Token | Hex | vs Canvas (`#1A1715`) | vs Card (`#24201D`) | vs Well (`#2E2925`) | Floor / Status |
| --- | --- | ---: | ---: | ---: | --- |
| `primaryText` | `#EDE6DC` | `14.40:1` | `13.05:1` | `11.61:1` | AAA (`>= 7.0:1` pass) |
| `secondaryText` | `#B8AFA3` | `8.24:1` | `7.46:1` | `6.64:1` | AAA on canvas/card, AA on well (`>= 6.5:1` pass) |
| `controlBorder` | `#857B71` | `4.31:1` | `3.90:1` | `3.47:1` | WCAG 1.4.11 (`>= 3.0:1` pass) |
| `sage` | `#8FB996` | `8.11:1` | `7.35:1` | `6.54:1` | AAA on canvas/card, AA on well |
| `amber` | `#DFA86A` | `8.45:1` | `7.66:1` | `6.81:1` | AAA on canvas/card, AA on well |
| `presence` | `#A3BFA8` | `8.98:1` | `8.14:1` | `7.24:1` | AAA across all surfaces |

### Warm Paper (Light Alternative)

Surfaces: `canvas = #EFE8DC`, `card = #F8F3EB`, `well = #E6DEC9`.

| Token | Hex | vs Canvas (`#EFE8DC`) | vs Card (`#F8F3EB`) | vs Well (`#E6DEC9`) | Floor / Status |
| --- | --- | ---: | ---: | ---: | --- |
| `primaryText` | `#231F1C` | `13.43:1` | `14.80:1` | `12.19:1` | AAA (`>= 7.0:1` pass) |
| `secondaryText` | `#574E46` | `6.68:1` | `7.36:1` | `6.06:1` | AA on canvas/well, AAA on card (`>= 6.5:1` canvas pass) |
| `controlBorder` | `#786E62` | `4.10:1` | `4.52:1` | `3.72:1` | WCAG 1.4.11 (`>= 3.0:1` pass) |
| `sage` | `#2D5A3C` | `6.53:1` | `7.20:1` | `5.93:1` | AA/AAA (`>= 4.5:1` pass) |
| `amber` | `#8A4F17` | `5.37:1` | `5.92:1` | `4.88:1` | AA (`>= 4.5:1` pass) |
| `presence` | `#3E6B4E` | `5.05:1` | `5.56:1` | `4.58:1` | AA (`>= 4.5:1` pass) |

---

## 3. Native Build, Icon, and 16 KB ELF Alignment Verification

- **Android configuration ([`build.gradle.kts`](app/android/app/build.gradle.kts)):** `namespace = "com.readchairside.app"`, `applicationId = "com.readchairside.app"`, `compileSdk = 36`, `targetSdk = 36`, `isMinifyEnabled = true`, `isShrinkResources = true`, `debugSymbolLevel = "FULL"`, and fail-fast `-PrequireReleaseSigning=true` guard in [`release-android.yml`](.github/workflows/release-android.yml).
- **16 KB ELF page-size compliance ([`ci.yml`](.github/workflows/ci.yml)):** CI builds `app/build/app/outputs/bundle/release/app-release.aab`, extracts every `base/lib/*.so`, inspects `LOAD` segments via `readelf -lW` (or `llvm-objdump -p`), and fails if any shared library reports a `LOAD` alignment below `0x4000` (16384 bytes) or if zero `.so` libraries are present.
- **iOS configuration (`project.pbxproj`, `Info.plist`, `ExportOptions.plist`, [`release-ios.yml`](.github/workflows/release-ios.yml)):** `PRODUCT_BUNDLE_IDENTIFIER = com.readchairside.app`, `TARGETED_DEVICE_FAMILY = "1"` (iPhone), `IPHONEOS_DEPLOYMENT_TARGET = 15.0`, `ITSAppUsesNonExemptEncryption = false`, and Xcode 26 runner selection on macOS.
- **Brand icon checks ([`ci.yml`](.github/workflows/ci.yml)):** Verifies zero stock Flutter launcher icon SHA-256 hashes across iOS, Android, and Web assets, and verifies every PNG under `app/ios/Runner/Assets.xcassets/AppIcon.appiconset/` is opaque RGB (`color_type = 2`, zero `tRNS` alpha chunk).

---

## 4. Cloudflare Pages Security Headers and CSP ([`site/_headers`](site/_headers))

Built by `bash tools/build_cloudflare_site.sh` into `dist_site/` with zero third-party requests and zero public JavaScript:

- **Global headers (`/*`):** `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: strict-origin-when-cross-origin`, `Permissions-Policy: camera=(), geolocation=(), microphone=()`, `Cross-Origin-Opener-Policy: same-origin`, `Cross-Origin-Resource-Policy: same-origin`.
- **Public pages (`/`, `/index.html`, `/privacy`, `/privacy.html`, `/editorial-standards`, `/editorial-standards.html`):** `Content-Security-Policy: default-src 'none'; style-src 'self'; img-src 'self'; font-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'; object-src 'none'; upgrade-insecure-requests`.
- **Clinical Review Workbench (`/admin`, `/admin/*`):** `Content-Security-Policy: default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self' https://*.supabase.co; base-uri 'none'; form-action 'self'; frame-ancestors 'none'; object-src 'none'; upgrade-insecure-requests`.

---

## 5. 2026 Apple App Store and Google Play Compliance Mapping

| Store Requirement | Technical Control in Chairside | Verification Source |
| --- | --- | --- |
| Apple App Privacy (`Data Not Collected`) | `NSPrivacyTracking = false`, empty `NSPrivacyCollectedDataTypes`, zero analytics/ad SDKs, unparameterized feed GET, local-only `QuietNodButton` and `SaveForOncologistButton`, revoked `send_quiet_nod` | [`PrivacyInfo.xcprivacy`](app/ios/Runner/PrivacyInfo.xcprivacy), [`feed_repository.dart`](app/lib/src/features/feed/feed_repository.dart), [`0002_hardening.sql`](supabase/migrations/0002_hardening.sql) |
| Apple Required Reason API | `NSPrivacyAccessedAPICategoryUserDefaults` declared with reason `CA92.1` | [`PrivacyInfo.xcprivacy`](app/ios/Runner/PrivacyInfo.xcprivacy) |
| Apple Export Compliance | `ITSAppUsesNonExemptEncryption = false` | [`Info.plist`](app/ios/Runner/Info.plist) |
| Apple Guideline 1.4 & Jan 2026 Age Rating | Prominent verbatim non-medical-device disclaimer in `AboutSafetySheet` and `EndOfFeedCard`, zero user-facing AI chat, zero UGC | [`about_safety_sheet.dart`](app/lib/src/features/filters/about_safety_sheet.dart), [`end_of_feed_card.dart`](app/lib/src/features/feed/end_of_feed_card.dart), [`submission-playbook.md`](docs/store/submission-playbook.md) |
| Google Play Data Safety (`No data collected`) | On-device `SharedPreferences` only, `android:allowBackup="false"`, `android:fullBackupContent="false"`, `sharedpref` excluded from cloud backup and device transfer | [`AndroidManifest.xml`](app/android/app/src/main/AndroidManifest.xml), [`data_extraction_rules.xml`](app/android/app/src/main/res/xml/data_extraction_rules.xml) |
| Google Play Health Apps Declaration | Scoped to `Medical Reference and Education` only; `AboutSafetySheet`, `EndOfFeedCard`, and `https://readchairside.com/editorial-standards` disclaimers | [`app_config.dart`](app/lib/src/core/config/app_config.dart), [`editorial-standards.html`](site/editorial-standards.html) |
| Google Play API 36 & 16 KB Page Size | `compileSdk = 36`, `targetSdk = 36`, R8 shrink + full debug symbols, CI `LOAD >= 0x4000` ELF check | [`build.gradle.kts`](app/android/app/build.gradle.kts), [`ci.yml`](.github/workflows/ci.yml) |
