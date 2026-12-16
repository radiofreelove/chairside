# Owner setup checklist

These steps create accounts, keys and settings that only the owner can create, because they involve identity, billing or legal agreements. Maintainers never do them on the owner's behalf. Each item says which phase needs it first.

Keep every key out of chat, email and the repository. Paste keys only into the GitHub repository's secret settings (Settings, then Secrets and variables, then Actions).

## Phase 0: needed now

### GitHub repository

- [ ] Decide visibility. The repository was created private. GitHub's Free plan includes 2,000 Actions minutes a month for private repositories, and standard runners are free for public repositories (github.com/pricing, opened 15 December 2026). macOS minutes for private repositories cost more than Linux minutes (rate unverified). Drafts and reader data never live in git, so making it public exposes only code and docs. Making it public is the owner's call (Settings, then General, then Danger Zone).
- [ ] Confirm the license. The code is MIT licensed; change it before going public if you prefer to keep rights reserved.

### Google Cloud and Gemini

Items in this section are set in Google's consoles and cannot be checked from the repository; the ticks record what the owner confirmed. On 15 December 2026, before Phase 3 started, the owner confirmed a $38 spend cap in the Google Cloud console, the $40 Gemini API spend cap and the budget alerts.

- [ ] Create a Google Cloud project used for nothing but Chairside (suggested name: `chairside`).
- [ ] Link it to a billing account and enable the Generative Language API.
- [x] In Google AI Studio, set the project's monthly spend cap to **$40**. Owner confirmed on 15 December 2026.
- [x] In Cloud Billing, create a budget for the project with email alerts at **$10, $20 and $30**. Owner confirmed the budget alerts on 15 December 2026, along with a $38 spend cap in the Google Cloud console.
- [x] Create an API key and restrict it to the Generative Language API. The key works (smoke test below); its restriction is set in Google Cloud and cannot be checked from the repository.
- [x] Add it to GitHub as the repository secret **`GEMINI_API_KEY`**.
- [x] Run the "Gemini smoke test" workflow from the Actions tab and confirm the call appears in AI Studio's usage view. This closes the Phase 0 gate (see [roadmap](../roadmap.md#phase-0-groundwork)). Done on 15 December 2026 (run 49457094423).
- [ ] If your Google AI Ultra plan includes monthly Google Cloud or Gemini API credits, check whether they can be applied to this project's billing account, and claim them if so. Keep the spend cap and alerts as they are either way.

## Phase 1: website

- [x] First preview deploy. Done on 15 December 2026 from a maintainer session with a three-hour token (Workers Scripts Write, plus the zone's Workers Routes Write, which turned out not to be needed), at the owner's request; that token has since been deleted; see [website.md](../website.md#deploy-history).
- [x] One-click deploys from GitHub. Done on 15 December 2026: the owner created an account-owned Cloudflare API token named `chairside-site-deploy` (Manage Account, Account API Tokens) and added it as the repository secret **`CLOUDFLARE_API_TOKEN`** (Settings, Secrets and variables, Actions). It now has exactly one permission, **Account, Workers Scripts, Edit** (Workers Scripts Write in the API), on this account, and expires on **15 December 2027**; put that date in your calendar. Do not add Workers Editor: it cannot start the asset upload a deploy needs, and Workers Scripts Write already covers what it allows. No zone permission is needed, because the site's hostnames are custom domains, which are managed at the account level; the dashboard did not offer a separate "Zone, Workers Routes, Edit" either. Only the owner can set the secret, because maintainer sessions cannot write repository secrets. To replace the token, create one with the same single permission and update the secret, then run the "Website deploy" workflow to confirm it.
- [x] Approve the look of the site at its preview address. Approved on 15 December 2026, after the working app preview was added.
- [x] Approve pointing readchairside.com at the new site. Approved and done on 15 December 2026.

## Phase 3: desk and pipeline

- [x] Approve the desk's Supabase project. Approved and created on 15 December 2026: `chairside-desk`, project ref `zmvfdosejhmtddmuvuks`, region us-east-1, free plan, Postgres 17. The project ref is not a secret; the keys and the database password are, and none of them is kept in this repository.
- [ ] Delete the account's older Supabase project named "chairside" (ref `jvhkaxmloscwvgztwbsp`, created 8 December 2026). Chairside does not use it. On 15 December 2026, with the owner's yes, a maintainer deleted its tables, views, functions, types and sign-in records and paused it, which also took its four Edge Functions offline. Removing the project itself can only be done in the dashboard: open the project, then Project Settings, General, Delete project. Delete any repository or Cloudflare secrets that still hold its URL or keys as well; a check on 15 December 2026 found none in this account's Cloudflare Workers.
- [x] Approve applying the migrations in `supabase/migrations` to it. Applied in filename order on 15 December 2026. Checked afterwards: row-level security is on for all ten tables, `anon` has no table grants and can run no function, and `chairside_pipeline` exists without login, without `bypassrls` and with only the grants in the security migration.
- [ ] Turn on the pipeline's login. In the project's SQL editor, run `alter role chairside_pipeline with login password '...';` with a long random password from your password manager: at least 32 characters, letters and digits only, so it needs no escaping inside a connection string. Never send it in a chat or put it in a file in this repository.
- [ ] Add the repository secret **`DESK_DATABASE_URL`**: the project's session pooler connection string (Connect, Session pooler; port 5432, which GitHub's IPv4-only runners can reach) with the user changed to `chairside_pipeline.<project ref>` and that password, ending in `?sslmode=require`. The pipeline refuses a remote connection without TLS. The nightly workflow does nothing until this secret exists.
- [ ] Check the connection at no cost: in the Actions tab, run "Nightly pipeline" by hand with the mode `intake-only`. It reads the sources and stores candidates but sends nothing to Gemini. From the next 08:17 UTC run on, the schedule sends batches, at about $4 to $8 a month in shadow mode and at most about $12.30 (see [gemini-and-budget.md](../gemini-and-budget.md#projected-spend)).
- [ ] Rate the sample of drafts the pipeline produces during shadow mode.

## Phase 4: the Editor

Do these in order. Each step says whether a maintainer can do it with your yes or only you can. Nothing here should cost money: Cloudflare Access has a free Zero Trust plan for small teams (the 50-user figure is unverified), and the Workers serve static files only. If Cloudflare asks for a payment method or a paid plan at any step, stop and decide before going on.

### The desk

- [x] Approve applying `supabase/migrations/20261215120000_editor_and_publishing.sql` to `chairside-desk`. Applied on 16 December 2026 (UTC) with your yes; see [supabase/README.md](../../supabase/README.md#applying-to-the-hosted-project).
- [ ] Supabase Auth settings, in the desk project's dashboard (only you):
  - Authentication, Sign In / Providers: turn **off** "Allow new users to sign up". The Editor asks for codes with `shouldCreateUser: false`, so nobody can make an account by asking.
  - Authentication, Emails, Templates, **Magic Link**: put the code in the email, for example `<p>Your Chairside Editor code: {{ .Token }}</p>`, and remove the link. The Editor signs in with the code (Supabase's passwordless email guide, read 16 December 2026). Leave the code length at 6 digits; the Editor's screen says 6.
  - Authentication, Multi-Factor: make sure TOTP (authenticator app) is enabled.
  - Email delivery: Supabase's built-in mail service sends only to addresses that are members of the project's organization, and only a few messages an hour (Supabase's custom SMTP guide, read 16 December 2026). Sign in with your Supabase account's own address, or add a custom SMTP service later if codes are slow to arrive.
- [ ] Create your editor account (only you): Authentication, Users, Add user, Create new user, with your email address and "Auto Confirm User" on. No password is needed. Then, in the SQL editor:

  ```sql
  insert into public.editors (user_id, email)
  select id, email from auth.users where email = 'you@example.org';
  ```

  The first time you sign in to the Editor it shows a QR code for your authenticator app.

### The Editor

- [ ] Add two repository **variables** (Settings, Secrets and variables, Actions, Variables tab; only you): **`EDITOR_SUPABASE_URL`** = `https://zmvfdosejhmtddmuvuks.supabase.co` and **`EDITOR_SUPABASE_PUBLISHABLE_KEY`** = the desk's publishable key (Project Settings, API Keys; it starts `sb_publishable_`). Neither is secret; never use a key that starts `sb_secret_`.
- [ ] Run the **Editor deploy** workflow from the Actions tab. It tests and builds the Editor and uploads it to the Worker `chairside-editor`. Nobody can reach it yet: it has no address.
- [ ] Set up Cloudflare Access (only you, in the Cloudflare dashboard, Zero Trust): on the Free plan, add a self-hosted application for **`desk.readchairside.com`** with one Allow policy that includes only your email address, and the one-time PIN login method. A session length of 24 hours is a reasonable default.
- [ ] Only once the Access application exists, attach the hostname: Workers & Pages, `chairside-editor`, Settings, Domains & Routes, Add, Custom domain, `desk.readchairside.com`. A maintainer can do this with your yes, or you can.
- [ ] Run **Editor deploy** again. Its last step checks that `desk.readchairside.com` answers only with the Access sign-in page and fails if the Editor answers without it.
- [ ] Sign in to the Editor: Access code, then the desk's email code, then set up the authenticator.

### Publishing

- [ ] Make the edition signing key (only you): on a computer you trust, outside any git checkout, run `bash tools/pipeline/tool/make_edition_key.sh ~/chairside-keys` from a copy of the script. It needs OpenSSL 3 and prints the key ID and the public key. Keep the `.pem` file in your password manager or an encrypted backup; it is the only copy.
- [ ] Add the private key's whole PEM text as the repository secret **`EDITION_SIGNING_KEY`** (only you).
- [ ] Send the key ID and the **public** key to the maintainers (the public key is safe to share). They add it to `config/edition_keys.json` and `trustedEditionKeys` in `packages/chairside_model/lib/src/verify.dart` in a reviewed commit; the publish job refuses to sign with a key the app does not trust.
- [ ] Turn on the publish job's login (only you). In the desk's SQL editor: `alter role chairside_publisher with login password '...';` with a new long random password (letters and digits, at least 32 characters), different from the pipeline's.
- [ ] Add the repository secret **`PUBLISH_DATABASE_URL`**: the same session pooler connection string as `DESK_DATABASE_URL`, with the user `chairside_publisher.zmvfdosejhmtddmuvuks` and that password, ending in `?sslmode=require`.
- [x] Approve the edition Worker and its route. Done on 16 December 2026 (UTC) with your yes: an empty `chairside-edition` Worker (static assets only, no files yet, workers.dev and preview addresses off) and the route **`readchairside.com/edition/*`** on it. Until the first edition is published, `/edition/` addresses answer an empty 404. The deploy token cannot add routes; if the route is ever removed, every publish fails at the read-back step with the reason shown in the Editor, and readers are unaffected.
- [ ] Queue the first edition in the Editor and run **Publish edition** from the Actions tab (or wait for the next run at 14:07, 17:07, 20:07 or 23:07 UTC). The Edition screen shows the result.
- [ ] Publish 7 editions end to end. This is the Phase 4 gate (see the [roadmap](../roadmap.md#phase-4-the-editor-and-publishing)).

The retraction sweep needs nothing new: it uses `DESK_DATABASE_URL` and runs on Mondays at 09:23 UTC once that secret exists.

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
