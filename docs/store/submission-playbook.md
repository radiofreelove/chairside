# Chairside v1.0 Store Submission & Release Playbook

This playbook contains ready-to-paste metadata, compliance disclosures, Cloudflare Pages + Email Routing steps, and GitHub Actions release secrets for publishing Chairside v1.0 (`com.readchairside.app`) to Apple App Store Connect and Google Play Console.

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
| Support & Editorial Email | `editorial@readchairside.com` |
| Editor Workbench URL | `https://readchairside.com/admin/` |

---

## 2. Cloudflare Pages & Email Routing Setup (2 Minutes)

### A. Publish `readchairside.com` with Cloudflare Pages

1. Open the Cloudflare dashboard for `readchairside.com` -> **Workers & Pages** -> **Create** -> **Pages** -> **Connect to Git**.
2. Select `radiofreelove/chairside` and branch `main`.
3. Configure build settings:
   - **Framework preset**: `None`
   - **Build command**: `bash tools/build_cloudflare_site.sh`
   - **Build output directory**: `dist_site`
4. Attach custom domains `readchairside.com` and `www.readchairside.com` (optional redirect to apex).
5. Verify live URLs after deployment:
   - `https://readchairside.com/`
   - `https://readchairside.com/privacy`
   - `https://readchairside.com/editorial-standards`
   - `https://readchairside.com/admin/`

### B. Enable Free Email Routing for `editorial@readchairside.com`

1. In the Cloudflare dashboard for `readchairside.com`, go to **Email** -> **Email Routing**.
2. Click **Enable Email Routing** and confirm the automatic MX/SPF DNS records.
3. Under **Routing rules**, add a custom address:
   - **Custom address**: `editorial@readchairside.com`
   - **Action**: `Send to an email` -> enter your verified personal or editorial inbox.
4. Send a quick test message to `editorial@readchairside.com` to confirm Apple and Google reviewers reach a live inbox.

---

## 3. Apple App Store Connect (`com.readchairside.app`)

### App Information & Store Listing Copy

- **Name**: `Chairside`
- **Subtitle (30 chars max)**: `Calm Clinical Science Reader`
- **Primary Category**: `Reference` (or `Medical` / `News`)
- **Secondary Category**: `Health & Fitness`
- **Content Rights**: Does not contain third-party licensed content requiring rights clearance beyond public-domain regulatory notices and linked journal citations.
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
- Human-verified clinical science: Every card starts from public regulatory approvals (FDA, openFDA), peer-reviewed human clinical and supportive-care journals (PubMed, Europe PMC), completed Cochrane reviews, or major oncology societies (NCI, ESMO, MASCC). Preclinical animal-only studies, press-release wires, and alternative-medicine claims are excluded before a human editor reviews each card.
- Plain-English clarity: Start with a 15-second takeaway, then expand in place to read plain-English context, sample size, study limits, and a direct link to the primary source.
- Comfortable reading: Warm Dark mode by default to avoid harsh hospital glare, plus a Warm Paper light theme, 1.0x to 1.4x comfort text scaling, iOS Dynamic Type support, and left-handed thumb controls.
- Complete privacy: Zero accounts, zero analytics SDKs, zero ads, and zero tracking. Your diagnosis topic filters and bookmarks stay strictly on your device.

EDUCATIONAL READER NOTICE
Chairside is an educational medical science reader for informational purposes only. It does not provide medical advice, diagnosis, treatment recommendations, or clinical decision support, and is not a medical device. Always discuss clinical research and symptom management with your oncology care team.
```

#### Keywords (100 chars max)

```text
oncology,clinical trials,cancer research,supportive care,medical news,patient reader,infusion
```

#### Support, Marketing, & Privacy URLs

- **Support URL**: `https://readchairside.com/`
- **Marketing URL**: `https://readchairside.com/editorial-standards`
- **Privacy Policy URL**: `https://readchairside.com/privacy`

### Export Compliance

- `ITSAppUsesNonExemptEncryption = false` is set in `app/ios/Runner/Info.plist`. App Store Connect will bypass manual export compliance questionnaires on upload.

### App Privacy (`Data Not Collected`)

- **Data Collection**: Select **No, we do not collect data from this app** (`Data Not Collected`).
- **Tracking**: `NSPrivacyTracking` is `false` in `app/ios/Runner/PrivacyInfo.xcprivacy`.
- **Required Reason API (`PrivacyInfo.xcprivacy`)**:
  - Category: `NSPrivacyAccessedAPICategoryUserDefaults`
  - Reason: `CA92.1` (accessing UserDefaults exclusively to persist on-device reading preferences, comfort theme, text scale, cancer topic filters, bookmarks, and local nod state).

### App Review Notes (Copy-Paste for Apple Reviewers)

```text
Thank you for reviewing Chairside.

1. Zero login required: Open the app directly into the daily finite reader (no demo account needed).
2. Finite reading session: The feed holds at most 6 curated clinical oncology and supportive-care stories and ends cleanly on a resting card.
3. Educational nature (Not a Medical Device / Guideline 1.4): Chairside is strictly an informational science reader linking to public regulatory and peer-reviewed human research sources (FDA, PubMed, Cochrane, NCI, ESMO, MASCC). It never offers medical advice, triage, dosing, or diagnosis, and includes a persistent medical disclaimer in the reader and at https://readchairside.com/editorial-standards.
4. Privacy: Zero analytics, zero tracking, zero user data sent to AI models. Topic filters and bookmarks stay strictly on-device. Quiet Nod sends only an opaque one-way device hash and story ID to prevent double-counting aggregate nods.
5. Contact: editorial@readchairside.com
```

### App Store Age Rating (Updated Jan 2026 Questionnaire)

Select `None` / `No` across all content descriptors (violence, gambling, mature themes, user-generated content, in-app purchases, web browser unrestricted access without curation), resulting in **4+** (or **13+** / **12+** if prompted on medical/treatment educational text: answer **Infrequent/Mild** only for Medical/Treatment Information if Apple's questionnaire distinguishes clinical science articles, which keeps it accessible while clearly labeled). Specifically:
- **In-App Controls / Parental Controls**: No
- **User-Generated Content / Chat**: No
- **Health / Medical or Treatment Information**: Educational reference summaries of published oncology research (Infrequent/Mild informational content; zero graphic depictions).
- **AI / Chatbot Interaction**: No user-facing generative AI chat or open prompt capability.

---

## 4. Google Play Console (`com.readchairside.app`)

### Store Listing Copy

- **App Name (30 chars max)**: `Chairside`
- **Short Description (80 chars max)**: `Calm, human-verified clinical oncology & supportive-care reading, 6 stories max.`
- **App Category**: `Medical` (or `News & Magazines`)
- **Contact Email**: `editorial@readchairside.com`
- **Website**: `https://readchairside.com/`
- **Privacy Policy URL**: `https://readchairside.com/privacy`

#### Full Description (Include Verbatim Medical Disclaimer)

```text
Chairside is a calm, finite reading companion offering vetted human clinical oncology and supportive-care updates for people sitting through infusion sessions and quiet evenings.

- Finite sessions: At most six stories per edition, ending cleanly with a calm resting card.
- Rigorous source verification: Every card is sourced from public regulatory notices (FDA, openFDA), peer-reviewed human journals (PubMed, Europe PMC), completed Cochrane reviews, or oncology societies (NCI, ESMO, MASCC), verified for numeric accuracy, and approved by a human editor before publication.
- Calm visual comfort: Warm Dark charcoal default and Warm Paper light mode with Atkinson Hyperlegible and Source Serif typography, 1.0x to 1.4x scaling, and large accessible thumb targets.
- Private by design: No account required, no ad trackers, no behavioral analytics, and on-device preferences excluded from cloud backup.

MEDICAL DISCLAIMER
Chairside is an educational medical science reader provided solely for general informational purposes. Chairside does not provide medical advice, clinical decision support, diagnosis, prognosis, or treatment recommendations, and is not intended for use as a medical device. Always consult your physician or oncology care team regarding any medical condition, clinical trial, or treatment decision.

Editorial standards: https://readchairside.com/editorial-standards
Privacy policy: https://readchairside.com/privacy
Contact: editorial@readchairside.com
```

### Health Apps Declaration (Google Play Policy)

- **Does your app contain health features?** -> **Yes**.
- **Select applicable health categories**: Choose **Medical Reference and Education** ONLY. Do NOT select clinical decision support, disease diagnosis/tracking, or medication management.
- **Medical Device / AI Disclaimer**: Confirm the app provides curated educational summaries of published regulatory/peer-reviewed science for general information, does not calculate dosages or recommend patient-specific treatments, and exposes a prominent medical disclaimer on-screen and in the Play Store description.

### Google Play Data Safety Answers

- **Does your app collect or share any of the required user data types?** -> **No** (`No data collected` / `No data shared with third parties`).
- **Note for reviewers**: On-device preferences (topic filters, comfort settings, bookmarks) are stored strictly in local `SharedPreferences` with `android:allowBackup="false"`, `android:fullBackupContent="false"`, and `data_extraction_rules.xml` excluding `sharedpref` from cloud backup and device transfer. Tapping Quiet Nod transmits only a story UUID and a non-reversible salted SHA-256 hash solely to deduplicate public aggregate counts, with no user or device identity linked.
- **Is all user data encrypted in transit?** -> **Yes** (HTTPS/TLS enforced across all public reads and RPCs).

---

## 5. GitHub Secrets Setup for Headless CI/CD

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
2. Tag and push (`git tag v1.0.0 && git push origin v1.0.0`) or manually run **Release Android** / **Release iOS** from the GitHub **Actions** tab (`workflow_dispatch`).
