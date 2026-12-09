# Chairside v1.0 Store Submission & Release Playbook (December 2026)

This playbook contains ready-to-paste metadata, December 2026 App Store Connect and Google Play Console compliance disclosures, Cloudflare Pages + Email Routing steps, pre-submission live edition gates, and GitHub Actions release secrets for publishing Chairside v1.0 (`com.readchairside.app`).

---

## 1. Canonical App Identity

| Field | Value |
| --- | --- |
| App Name | `Chairside` |
| Bundle ID (iOS) | `com.readchairside.app` |
| Application ID (Android) | `com.readchairside.app` |
| Primary Public Site | `https://readchairside.com/` |
| Privacy Policy URL | `https://readchairside.com/privacy` |
| Editorial Standards URL | `https://readchairside.com/editorial-standards` |
| Robots Policy URL | `https://readchairside.com/robots.txt` |
| Support & Editorial Email | `editorial@readchairside.com` |
| Editor Workbench URL | `https://readchairside.com/admin/` (Cloudflare Access + Supabase Auth; disallowed in `robots.txt` with `X-Robots-Tag: noindex, nofollow, noarchive`) |

---

## 2. Pre-Submission Live 2026 Edition Gate (Required Before Store Review)

Production release builds (`isReleaseMode: true`) fail fast if `SUPABASE_URL` or `SUPABASE_ANON_KEY` are missing and **never** fall back silently to `assets/mock/sample_edition.json`.

Before submitting to Apple App Store Connect or Google Play Console:

1. Verify `public.stories` in production Supabase contains a fresh, human-approved **2026 edition** (`status = 'published'` and `retraction_status = 'clear'`, at least 6 stories spanning multiple `cancer_tag` topics with valid `https://` primary source URLs).
2. Confirm the single unparameterized live view endpoint used by the mobile app returns live 2026 stories:
   `GET /rest/v1/published_stories?order=edition_date.desc,published_at.desc&limit=360`
3. Confirm direct `anon` access to `/rest/v1/stories` is denied (`401` or `403`).
4. Verify the mobile release binary renders live stories from production Supabase, expands Layer 2 study context, opens outbound `https://` primary sources, toggles local Quiet Nod and local bookmarks ("Save for my oncologist"), and never shows an empty error screen during reviewer inspection.

---

## 3. Cloudflare Pages & Email Routing Setup

### A. Publish `readchairside.com` with Cloudflare Pages

1. Open the Cloudflare dashboard for `readchairside.com` -> **Workers & Pages** -> **Create** -> **Pages** -> **Connect to Git**.
2. Select `radiofreelove/chairside` and branch `main`.
3. Configure build settings:
   - **Framework preset**: `None`
   - **Build command**: `bash tools/build_cloudflare_site.sh`
   - **Build output directory**: `dist_site`
4. Configure optional Cloudflare Pages **Environment variables** (Production & Preview) if you want `/admin/` pre-configured at build time without storing keys in git:
   - `SUPABASE_URL`: `https://<project-ref>.supabase.co`
   - `SUPABASE_ANON_KEY`: `<your-supabase-anon-key>`
   (`tools/build_cloudflare_site.sh` injects these safely into `<meta name="chairside-supabase-...">` inside `dist_site/admin/index.html` while keeping `admin/index.html` clean in git.)
5. Attach custom domains `readchairside.com` and `www.readchairside.com` (redirect `www` to apex).
6. Verify live URLs after deployment:
   - `https://readchairside.com/`
   - `https://readchairside.com/privacy`
   - `https://readchairside.com/editorial-standards`
   - `https://readchairside.com/robots.txt`
   - `https://readchairside.com/admin/` (verify Cloudflare Access gate and `X-Robots-Tag: noindex, nofollow, noarchive`)

### B. Enable Free Email Routing for `editorial@readchairside.com`

1. In the Cloudflare dashboard for `readchairside.com`, go to **Email** -> **Email Routing**.
2. Click **Enable Email Routing** and confirm the automatic MX/SPF DNS records.
3. Under **Routing rules**, add a custom address:
   - **Custom address**: `editorial@readchairside.com`
   - **Action**: `Send to an email` -> enter your verified editorial inbox.
4. Send a test message to `editorial@readchairside.com` to confirm Apple and Google reviewers reach a live inbox.

---

## 4. Account & Entity Verification Requirements

### Google Play Console Account Type
- **Medical Category (`Medical Reference and Education`)**: Publish under a verified **Organization** Google Play Console account with a verified **D-U-N-S** number, matching corporate/entity identity, phone verification, and public website (`https://readchairside.com`).
- **If an Individual Play Account is ever used**: Google Play enforces mandatory **closed testing with at least 12 opted-in testers continuously for 14 days** before production publishing is unlocked, and `Medical` / Health Apps scrutiny may require Organization entity documentation. Plan Organization verification early.

### Apple Developer & Guideline 5.1.1(ix)
- **Apple Guideline 5.1.1(ix) & Healthcare/Medical Categories**: Apps providing medical or health-related content in regulated categories (`Medical` or `Health & Fitness`) are expected to be submitted by a verified legal **Organization** Apple Developer entity (with a **D-U-N-S** number) rather than an unverified individual account.
- **Category Fallback Guidance**: If publishing prior to Organization/D-U-N-S migration, select **`Reference`** as Primary Category (and omit `Medical` / `Health & Fitness` or document clearly in App Review Notes that Chairside is strictly an informational science literature reader collecting **zero** personal or health data and is not a healthcare provider or medical device). Never select `News` or `News & Magazines`.

---

## 5. Apple App Store Connect (`com.readchairside.app`)

### App Information & Store Listing Copy

- **Name**: `Chairside`
- **Subtitle (30 chars max)**: `Calm Clinical Science Reader`
- **Primary Category**: `Reference` (recommended fallback when submitting without a healthcare Organization entity) or `Medical` (Organization account with D-U-N-S)
- **Secondary Category**: Leave blank if avoiding Medical/Health & Fitness regulatory declarations, OR select `Health & Fitness` / `Reference` on an Organization account (never select `News`).
- **Content Rights**: Contains original plain-English editorial summaries and factual citations/links to public-domain U.S. government regulatory records (FDA, openFDA, ClinicalTrials.gov, NCI) and linked peer-reviewed journals; zero copyrighted full-text journal articles are redistributed.
- **Targeted Device Family**: iPhone only (`TARGETED_DEVICE_FAMILY = "1"`).

#### Promotional Text (170 chars max)

```text
A calm, finite daily reader of human-verified cancer research and supportive-care advances. Six stories max, zero tracking, warm dark paper comfort.
```

#### Description

```text
Chairside is a calm, finite companion feed of verified clinical oncology and supportive-care science designed for people sitting through infusion days and quiet evenings.

WHAT MAKES CHAIRSIDE DIFFERENT
- Finite editions: Each edition ends cleanly after at most six verified stories, followed by a simple resting card. There is no infinite scroll and no noise.
- Human-verified clinical science: Every card starts from public regulatory approvals (FDA, openFDA), peer-reviewed human clinical and supportive-care journals (PubMed, Europe PMC), completed Cochrane reviews, or major oncology societies (NCI, ESMO, MASCC) used as discovery signals grounded in primary DOIs/PMIDs. Preclinical animal-only studies, press-release wires, and alternative-medicine claims are excluded before a human editor approves each card.
- Plain-English clarity: Start with a 15-second takeaway, then expand in place to read plain-English context, sample size, study limits, and a direct link to the primary source.
- Comfortable reading: Warm Dark mode by default to avoid harsh hospital glare, plus a Warm Paper light theme, 1.0x to 1.4x comfort text scaling, iOS Dynamic Type support up to 3.1x, and left-handed thumb controls.
- Complete privacy: Zero accounts, zero analytics SDKs, zero ads, and zero tracking. Your diagnosis topic filters, bookmarks ("Save for my oncologist"), clinic visit notes, comfort settings, and Quiet Nods stay 100% on your device.

MEDICAL DISCLAIMER
Chairside is not a medical device and does not diagnose, treat, cure, or prevent any medical condition. Chairside shares plain-language summaries of published cancer research for informational reading only. Always discuss treatments, clinical trials, and side effects with your oncologist or care team before making any care decisions.
```

#### Keywords (100 chars max - omit `medical news` / `news`)

```text
oncology,clinical trials,cancer research,supportive care,patient reader,infusion,caregiver
```
*(90 characters; avoids triggering News category expectations or Google Play News freshness rules.)*

#### Support, Marketing, & Privacy URLs

- **Support URL**: `https://readchairside.com/`
- **Marketing URL**: `https://readchairside.com/editorial-standards`
- **Privacy Policy URL**: `https://readchairside.com/privacy`

### Export Compliance

- `ITSAppUsesNonExemptEncryption = false` is set in `app/ios/Runner/Info.plist`. App Store Connect will bypass manual export compliance questionnaires on upload.

### Mandatory March 2026 Regulated Medical Device Declaration

- Whenever `Medical` or `Health & Fitness` is selected as Primary or Secondary Category, App Store Connect requires the **March 2026 Regulated Medical Device Declaration**:
  - **Is this app a regulated medical device in any jurisdiction?** -> **`No`**
  - Confirm Chairside is strictly an informational science reader linking to published literature and regulatory summaries; it performs no clinical diagnosis, dosing, monitoring, or clinical decision support.

### App Privacy (`Data Not Collected`)

- **Data Collection**: Select **No, we do not collect data from this app** (`Data Not Collected`).
- **Tracking**: `NSPrivacyTracking` is `false` and `NSPrivacyCollectedDataTypes` is empty in `app/ios/Runner/PrivacyInfo.xcprivacy`.
- **Single Unparameterized Feed Read**: The app issues one unparameterized HTTPS `GET` for the public story view (`/rest/v1/published_stories?order=edition_date.desc,published_at.desc&limit=360`) with zero user parameters, cancer tags, or device identifiers attached; direct `anon` reads on `/rest/v1/stories` are denied (`401` or `403`).
- **100% On-Device Local State**: Comfort preferences and diagnosis filters (`chairside_comfort_preferences_v1`), local Quiet Nod acknowledgments (`chairside_nodded_ids_v1`), saved bookmarks ("Save for my oncologist", `chairside_saved_ids_v1`), saved story snapshots (`chairside_saved_snapshots_v1`), clinic visit notes (`chairside_visit_note_v1`), and the temporary offline edition cache file (`chairside_cached_edition_v2.json` in the app temporary/cache directory) stay strictly on-device with zero telemetry and zero RPC transmission.
- **Required Reason API (`PrivacyInfo.xcprivacy`)**:
  - Category: `NSPrivacyAccessedAPICategoryUserDefaults`
  - Reason: `CA92.1` (accessing UserDefaults exclusively to persist on-device reading preferences, comfort theme, text scale, cancer topic filters, bookmarks, local Quiet Nods, saved story snapshots, and clinic visit notes (while the temporary offline edition cache is stored separately as chairside_cached_edition_v2.json in the app cache directory)).

### App Store Age Rating (2026 Questionnaire: `13+`)

Apple's updated 2026 age-rating scale replaced `12+` with **`13+`** (4+, 9+, 13+, 16+, 18+) and added mandatory November 2026 social/location/dating disclosures:

- **Medical / Treatment Information**: **Infrequent/Mild** (educational summaries of published oncology research; zero graphic depictions) -> yields **`13+`**.
- **All Other Content Descriptors** (Violence, Sexual Content, Profanity, Horror, Gambling, Alcohol/Tobacco/Drugs): **None / No**.
- **November 2026 Mandatory Questionnaire Answers**:
  - **Social Media Features / Networking**: **`No`**
  - **Shared Location / Location Sharing**: **`No`**
  - **Dating / Matchmaking**: **`No`**
  - **User-Generated Content / Chat**: **`No`**
  - **Unrestricted Web Access (embedded open browser)**: **`No`** (outbound primary-source links open explicitly in the user's system browser via `url_launcher`)
  - **In-App Controls / Parental Controls / Loot Boxes / In-App Purchases**: **`No`**
  - **AI / Chatbot Interaction**: **`No`** (zero user-facing AI prompts or chat)

### Apple Accessibility Nutrition Labels Checklist

Verify all declared Accessibility features against the live build before ticking boxes in App Store Connect:

- [x] **VoiceOver**: Full `Semantics` annotations (`header`, `toggled`, `selected`, `expanded`, unmerged card buttons, clear labels on `BottomThumbBar`, `QuietNodButton`, `SaveForOncologistButton`, and `AboutSafetySheet`).
- [x] **Larger Text**: Scales cleanly with iOS Dynamic Type up to **`3.1x`** at `320x568` with zero text clipping or overflow, plus in-app `1.0x` to `1.4x` comfort text scale.
- [x] **Dark Interface**: Warm Dark charcoal palette (`#1A1715`) default to eliminate hospital room glare, plus Warm Paper light option (`#EFE8DC`).
- [x] **Sufficient Contrast**: `primaryText >= 7.0:1` across canvas/card/well surfaces, `secondaryText >= 6.5:1` on canvas, and `controlBorder >= 3.0:1` (WCAG 1.4.11) in both Warm Dark and Warm Paper.
- [x] **Reduced Motion**: Respects `MediaQuery.disableAnimationsOf` (clamps expandable transitions and scroll animations).
- [x] **Differentiate Without Color Alone**: Filter badges, active states, nod toggles, and saved bookmark indicators pair color with explicit icons, borders, and text labels.

### App Review Notes (Copy-Paste for Apple Reviewers)

```text
Thank you for reviewing Chairside.

1. Zero login required: Open the app directly into the daily finite reader (no demo account needed).
2. Finite reading session: The feed holds at most 6 curated clinical oncology and supportive-care stories and ends cleanly on a resting card.
3. Educational nature (Not a Medical Device / Guideline 1.4): Chairside is not a medical device and does not diagnose, treat, cure, or prevent any medical condition. Chairside is strictly an informational science reader linking to public regulatory and peer-reviewed human research sources (FDA, PubMed, Cochrane, NCI, ESMO, MASCC). It never offers medical advice, triage, dosing, or diagnosis, and displays a persistent medical disclaimer in the reader and at https://readchairside.com/editorial-standards.
4. Independent publication: Chairside is not affiliated with or endorsed by the FDA, NIH/NCI, EMA, MHRA, or Health Canada.
5. Complete Privacy (Data Not Collected): Zero analytics, zero tracking, zero ads, and zero user data sent to AI models. The client issues one unparameterized read-only GET request for the public edition. All topic filters, bookmarks ("Save for my oncologist"), clinic visit notes, comfort preferences, Quiet Nod toggles, and edition caches stay 100% on-device.
6. Contact: editorial@readchairside.com
```

---

## 6. Google Play Console (`com.readchairside.app`)

### Store Listing Copy

- **App Name (30 chars max)**: `Chairside`
- **Short Description (80 chars max)**: `Calm, human-verified clinical oncology & supportive-care reading, 6 stories max.`
- **App Category**: `Medical` (Do **NOT** select `News & Magazines`, which triggers Google Play's News Policy and `<30-day` freshness enforcement).
- **Contact Email**: `editorial@readchairside.com`
- **Website**: `https://readchairside.com/`
- **Privacy Policy URL**: `https://readchairside.com/privacy`

#### Full Description (Includes Verbatim Medical Disclaimer)

```text
Chairside is a calm, finite reading companion offering vetted human clinical oncology and supportive-care updates for people sitting through infusion sessions and quiet evenings.

- Finite sessions: At most six stories per edition, ending cleanly with a calm resting card.
- Rigorous source verification: Every card starts from public regulatory notices (FDA, openFDA), peer-reviewed human journals (PubMed, Europe PMC), completed Cochrane reviews, or oncology societies (NCI, ESMO, MASCC) used as discovery signals grounded in primary DOIs/PMIDs, verified for numeric accuracy, and approved by a human editor before publication.
- Calm visual comfort: Warm Dark charcoal default and Warm Paper light mode with Atkinson Hyperlegible and Source Serif typography, 1.0x to 1.4x scaling, and large accessible thumb targets.
- Private by design: No account required, no ad trackers, no behavioral analytics. Quiet Nod toggles, saved bookmarks ("Save for my oncologist"), clinic visit notes, topic filters, and comfort preferences stay 100% on your device with Android backup disabled.

MEDICAL DISCLAIMER
Chairside is not a medical device and does not diagnose, treat, cure, or prevent any medical condition. Chairside shares plain-language summaries of published cancer research for informational reading only. Always discuss treatments, clinical trials, and side effects with your oncologist or care team before making any care decisions.

Editorial standards: https://readchairside.com/editorial-standards
Privacy policy: https://readchairside.com/privacy
Contact: editorial@readchairside.com
```

### Complete Google Play Console Policy & Questionnaire Answers

1. **Target Audience and Content**:
   - **Target age group**: **`18 and over` (`18+`)**. (Do NOT target children or select "Appeal to children".)
2. **Content Rating (IARC)**:
   - Category: **Reference, News, or Educational** (informational medical reference reader; choose Educational/Reference where prompted).
   - Violence / Sexuality / Controlled Substances / Gambling / Profanity: **No**.
   - User interaction / UGC / Chat / Sharing location / Digital purchases: **No**.
3. **Ads**:
   - **Does your app contain ads?** -> **`No`** (`No, my app does not contain ads`).
4. **App Access**:
   - **All functionality is available without special access** (zero login, zero paywall, zero region lock).
5. **Government Apps**:
   - **Is your app developed by or on behalf of a government agency?** -> **`No`**.
   - **Non-affiliation statement**: Chairside is an independent publication (`https://readchairside.com`) not affiliated with or endorsed by any government entity, including the U.S. FDA, NIH/NCI, EMA, MHRA, or Health Canada. All regulatory notices cited are publicly available official records linked directly to their primary government URLs.
6. **Health Apps Declaration**:
   - **Does your app contain health features?** -> **`Yes`**.
   - **Applicable Health App Categories**: Select **`Medical Reference and Education`** ONLY. Do NOT select clinical decision support, disease diagnosis/tracking, or medication management.
   - **Disclaimer & Non-Device Attestation**: Confirm verbatim that `Chairside is not a medical device and does not diagnose, treat, cure, or prevent any medical condition`, and confirm the disclaimer is shown both inside the app (`AboutSafetySheet` / end-of-feed card) and in the Play Store description.
7. **AI-Generated Content / Editorial AI Disclosure**:
   - In-app reader experience: **Zero user-facing AI chat, prompt input, or on-demand AI generation**.
   - Backend editorial workflow: Offline editorial LLM pre-drafting on public-domain and open-access sources (zero user data sent to AI) + mandatory human science-editor review, gated by deterministic code validation (`post_validator.ts`) before publication.
8. **Google Play Data Safety Answers**:
   - **Does your app collect or share any of the required user data types?** -> **`No`** (`No data collected` / `No data shared with third parties`).
   - **Note for reviewers**: All reader state (comfort preferences and `cancer_tag` topic filters in `chairside_comfort_preferences_v1`, local Quiet Nod toggles in `chairside_nodded_ids_v1`, "Save for my oncologist" bookmarks in `chairside_saved_ids_v1`, saved story snapshots in `chairside_saved_snapshots_v1`, clinic visit notes in `chairside_visit_note_v1`, and the temporary offline edition cache file `chairside_cached_edition_v2.json` in the app temporary/cache directory) stays 100% on-device with `android:allowBackup="false"`, `android:fullBackupContent="false"`, and `android:dataExtractionRules="@xml/data_extraction_rules"` excluding `sharedpref`, local files, and databases from cloud backup and device-to-device transfer. Tapping Quiet Nod performs zero network calls and sends zero RPCs, identifiers, or hashes. The app issues only a single unparameterized HTTPS `GET` (`/rest/v1/published_stories?order=edition_date.desc,published_at.desc&limit=360`) to fetch the shared public edition.
   - **Is all user data encrypted in transit?** -> **`Yes`** (HTTPS/TLS enforced across all public reads and outbound source links).

---

## 7. GitHub Secrets Setup for Headless CI/CD

Configure these repository secrets in **GitHub** -> **Settings** -> **Secrets and variables** -> **Actions**:

### Shared Backend Secrets (Both Release Workflows)

- `SUPABASE_URL`: Your production Supabase project URL (`https://<project-ref>.supabase.co`).
- `SUPABASE_ANON_KEY`: Your production Supabase anon/publishable key.

### Android Release Secrets (`.github/workflows/release-android.yml`)

Generate your Android upload keystore locally once (never commit `.jks` or `key.properties`):

```bash
keytool -genkey -v \
  -keystore chairside-upload.jks \
  -alias chairside_upload \
  -keyalg RSA -keysize 2048 -validity 10000

base64 -i chairside-upload.jks | tr -d '\n' > chairside-upload.jks.b64
```

Add these GitHub Secrets:

| Secret Name | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Contents of `chairside-upload.jks.b64` |
| `CHAIRSIDE_KEYSTORE_PASSWORD` | Keystore password |
| `CHAIRSIDE_KEY_ALIAS` | `chairside_upload` |
| `CHAIRSIDE_KEY_PASSWORD` | Key password |
| `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` | *(Optional)* Google Play API service account JSON to auto-upload `.aab` drafts to the `internal` track |

### iOS Release Secrets (`.github/workflows/release-ios.yml`)

Export an Apple Distribution certificate (`.p12`), download an App Store provisioning profile for `com.readchairside.app` (`.mobileprovision`), and create an App Store Connect API Key (`.p8` with App Manager or Developer/Admin upload permissions):

```bash
base64 -i Certificates.p12 | tr -d '\n' > cert.p12.b64
base64 -i Chairside_AppStore.mobileprovision | tr -d '\n' > profile.mobileprovision.b64
```

Add these GitHub Secrets:

| Secret Name | Value |
| --- | --- |
| `APPLE_TEAM_ID` | Your 10-character Apple Developer Team ID |
| `APPLE_DISTRIBUTION_CERTIFICATE_BASE64` | Base64-encoded `.p12` distribution certificate |
| `APPLE_DISTRIBUTION_CERTIFICATE_PASSWORD` | Password used when exporting `.p12` |
| `APPLE_PROVISIONING_PROFILE_BASE64` | Base64-encoded App Store `.mobileprovision` file for `com.readchairside.app` |
| `APP_STORE_CONNECT_KEY_ID` | 10-character App Store Connect API Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | App Store Connect Issuer UUID |
| `APP_STORE_CONNECT_PRIVATE_KEY` | Contents of `AuthKey_<KEY_ID>.p8` (or base64-encoded `.p8`) |

### Triggering a Release Build

1. Bump `version:` in `app/pubspec.yaml` (for example `1.0.0+2`).
2. Confirm a live 2026 edition is published in production Supabase (`status = 'published'`, `retraction_status = 'clear'`).
3. Tag and push (`git tag v1.0.0 && git push origin v1.0.0`) or manually run **Release Android** / **Release iOS** from the GitHub **Actions** tab (`workflow_dispatch`).
