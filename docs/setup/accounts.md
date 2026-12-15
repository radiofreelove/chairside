# Owner setup checklist

These steps create accounts, keys and settings that only the owner can create, because they involve identity, billing or legal agreements. Maintainers never do them on the owner's behalf. Each item says which phase needs it first.

Keep every key out of chat, email and the repository. Paste keys only into the GitHub repository's secret settings (Settings, then Secrets and variables, then Actions).

## Phase 0: needed now

### GitHub repository

- [ ] Decide visibility. The repository was created private. GitHub's Free plan includes 2,000 Actions minutes a month for private repositories, and standard runners are free for public repositories (github.com/pricing, opened 15 December 2026). macOS minutes for private repositories cost more than Linux minutes (rate unverified). Drafts and reader data never live in git, so making it public exposes only code and docs. Making it public is the owner's call (Settings, then General, then Danger Zone).
- [ ] Confirm the license. The code is MIT licensed; change it before going public if you prefer to keep rights reserved.

### Google Cloud and Gemini

- [ ] Create a Google Cloud project used for nothing but Chairside (suggested name: `chairside`).
- [ ] Link it to a billing account and enable the Generative Language API.
- [ ] In Google AI Studio, set the project's monthly spend cap to **$40**.
- [ ] In Cloud Billing, create a budget for the project with email alerts at **$10, $20 and $30**.
- [ ] Create an API key and restrict it to the Generative Language API.
- [ ] Add it to GitHub as the repository secret **`GEMINI_API_KEY`**.
- [ ] Run the "Gemini smoke test" workflow from the Actions tab and confirm the call appears in AI Studio's usage view. This closes the Phase 0 gate (see [roadmap](../roadmap.md#phase-0-groundwork)).
- [ ] If your Google AI Ultra plan includes monthly Google Cloud or Gemini API credits, check whether they can be applied to this project's billing account, and claim them if so. Keep the spend cap and alerts as they are either way.

## Phase 1: website

- [x] First preview deploy. Done on 15 December 2026 from a maintainer session with a three-hour token of the scope below, at the owner's request; see [website.md](../website.md#deploy-history).
- [ ] Optional, for one-click deploys from GitHub: create an account-owned Cloudflare API token (Manage Account, Account API Tokens) named `chairside-site-deploy`, with exactly two permissions: **Account, Workers Scripts, Edit** and **Zone, Workers Routes, Edit** limited to the readchairside.com zone. Give it an expiry date about a year out and note the date in your calendar. Add it as the repository secret **`CLOUDFLARE_API_TOKEN`** (Settings, Secrets and variables, Actions). Only the owner can do this step, because maintainer sessions cannot write repository secrets. The account ID is not secret and is already in `edge/wrangler.jsonc`. Without the secret, deploys are done from a maintainer session as described in [website.md](../website.md#deploying).
- [x] Approve the look of the site at its preview address. Approved on 15 December 2026, after the working app preview was added.
- [x] Approve pointing readchairside.com at the new site. Approved and done on 15 December 2026.

## Phase 3: desk and pipeline

- [ ] Create a new Supabase project on the free plan (suggested name: `chairside-desk`, region in the United States). The free plan allows two active projects.
- [ ] Add the project URL and the pipeline role's credentials as repository secrets (exact names are set in Phase 3).
- [ ] Rate the sample of drafts the pipeline produces during shadow mode.

## Phase 4: the Editor

- [ ] Set up Cloudflare Access (Zero Trust free plan) for the Editor's hostname, allowing only your email address.
- [ ] Create your editor account in the desk and enroll a TOTP authenticator app.
- [ ] Generate the edition signing key with the maintainers' script, add the private key as the repository secret **`EDITION_SIGNING_KEY`**, and keep an offline backup.

## Phase 5 and 6: the app

- [ ] Enroll in the Apple Developer Program ($99 a year) if not already enrolled. Decide between an individual account (your legal name is shown as the seller) and an organization account (needs a D-U-N-S number).
- [ ] Register the bundle ID **`com.readchairside.app`** in the Apple Developer portal.
- [ ] Create the App Store Connect app record. The name "Chairside" may already be taken; pick a fallback if so.
- [ ] Set availability to the **United States only**.
- [ ] Create an App Store Connect API key (role: App Manager) and add its issuer ID, key ID and private key as repository secrets (exact names are set in Phase 5).
- [ ] Install TestFlight and complete the VoiceOver walkthrough.
- [ ] Answer the age rating questionnaire and submit for review.

## Things only the owner approves, at any phase

- Any cost, subscription or change to a spend limit.
- Any change to DNS or to what readchairside.com serves.
- Any App Store submission or release.
- Making the repository public or changing the license.
