# Owner setup checklist

These steps create accounts, keys and settings that only the owner can create, because they involve identity, billing or legal agreements. Maintainers never do them on the owner's behalf. Each item says which phase needs it first.

Keep every key out of chat, email and the repository. Paste keys only into the GitHub repository's secret settings (Settings, then Secrets and variables, then Actions).

## Phase 0: needed now

### GitHub repository

- [x] Decide visibility. The repository was created private and switched to public by the owner on 16 December 2026 (see [going-public.md](going-public.md)). GitHub's Free plan includes 2,000 Actions minutes a month for private repositories, and standard runners are free for public repositories (github.com/pricing, opened 15 December 2026). macOS minutes for private repositories cost more than Linux minutes (rate unverified). Drafts and reader data never live in git, so making it public exposes only code and docs.
- [x] Confirm the license. The code is MIT licensed, confirmed before going public on 16 December 2026.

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
- [x] Delete the account's older Supabase project named "chairside" (ref `jvhkaxmloscwvgztwbsp`, created 8 December 2026). Deleted by the owner on 16 December 2026; the Supabase connector no longer lists it. Chairside does not use it. On 15 December 2026, with the owner's yes, a maintainer deleted its tables, views, functions, types and sign-in records and paused it, which also took its four Edge Functions offline. Removing the project itself can only be done in the dashboard: open the project, then Project Settings, General, Delete project. Delete any repository or Cloudflare secrets that still hold its URL or keys as well; a check on 15 December 2026 found none in this account's Cloudflare Workers.
- [x] Approve applying the migrations in `supabase/migrations` to it. Applied in filename order on 15 December 2026. Checked afterwards: row-level security is on for all ten tables, `anon` has no table grants and can run no function, and `chairside_pipeline` exists without login, without `bypassrls` and with only the grants in the security migration.
- [x] Turn on the pipeline's login. Done on 16 December 2026 (UTC) by a maintainer, at the owner's request: a 48-character random password (letters and digits) was made on the maintainer's machine, and only its SCRAM-SHA-256 verifier, a one-way hash, was sent to the database (`alter role chairside_pipeline with login password 'SCRAM-SHA-256$...'`). The plain password went straight into the secret below and the local copy was destroyed, so the secret is the only place it exists. To change it, repeat the same steps: a new password, `alter role`, then the secret.
- [x] Add the repository secret **`DESK_DATABASE_URL`**. Done on 16 December 2026 (UTC): the session pooler connection string, `postgresql://chairside_pipeline.zmvfdosejhmtddmuvuks:<password>@aws-2-us-east-1.pooler.supabase.com:5432/postgres?sslmode=require`. This project's pooler is cluster `aws-2`; `aws-0` and `aws-1` answer "tenant/user not found". Port 5432 is reachable from GitHub's IPv4-only runners. The pipeline refuses a remote connection without TLS.
- [x] Check the connection at no cost. Done on 16 December 2026 (UTC): "Nightly pipeline" in `intake-only` mode ([run 49694125217](https://github.com/radiofreelove/chairside/actions/runs/49694125217)) read 9 of the 12 enabled sources and stored 117 items, 63 of them waiting for triage. The three FDA sources answered HTTP 401 on that runner; the same requests answered 200 from another runner and from a maintainer's machine a few minutes later, so FDA refuses some GitHub runner addresses some of the time. Each source's health is in the desk's `sources` table. From the next 08:17 UTC run on, the schedule sends batches, at about $4 to $8 a month in shadow mode and at most about $12.30 (see [gemini-and-budget.md](../gemini-and-budget.md#projected-spend)).
- [ ] Rate the sample of drafts the pipeline produces during shadow mode.

## Phase 4: the Editor

Do these in order. Each step says whether a maintainer can do it with your yes or only you can. Nothing here should cost money: Cloudflare Access has a free Zero Trust plan for small teams (the 50-user figure is unverified), and the Workers serve static files only. If Cloudflare asks for a payment method or a paid plan at any step, stop and decide before going on.

### The desk

- [x] Approve applying `supabase/migrations/20261215120000_editor_and_publishing.sql` to `chairside-desk`. Applied on 16 December 2026 (UTC) with your yes; see [supabase/README.md](../../supabase/README.md#applying-to-the-hosted-project).
- [x] Approve applying `supabase/migrations/20261216140000_audit_fixes.sql` to `chairside-desk`. Applied on 16 December 2026 (UTC) as hosted migration `20261216170906` `audit_fixes` with your yes; see [supabase/README.md](../../supabase/README.md#applying-to-the-hosted-project).
- [x] Turn off sign-ups (only you): Authentication, Sign In / Providers, "Allow new users to sign up" **off**. Done by the owner on 16 December 2026. The Editor asks for sign-in links with `shouldCreateUser: false`, so nobody can make an account by asking.
- [x] Set the Site URL (only you): Authentication, URL Configuration, **Site URL** = `https://desk.readchairside.com`, then save. Done by the owner on 16 December 2026. Sign-in links return to that address; without it Supabase sends them to its default, which does not work. The Editor uses Supabase's standard Magic Link email unchanged, because new free-plan projects cannot edit email templates without a custom SMTP service (see [decision 0014](../decisions/0014-desk-sign-in-link.md)).
- [x] Authentication, Multi-Factor: TOTP (authenticator app) is on by default in Supabase projects. Leave it on. Confirmed working on 16 December 2026 by the owner's first sign-in.
- Email delivery: Supabase's built-in mail service sends only to addresses that are members of the project's organization, and only a few messages an hour (Supabase's custom SMTP guide, read 16 December 2026). Sign in with your Supabase account's own address.
- [x] Create your editor account (only you) and add it to the editor list. Done on 16 December 2026: the owner created a user for their own email address with "Auto Confirm User" on, and a maintainer added it to `public.editors` (active). For another editor later: Authentication, Users, Add user, Create new user, with no password, then in the SQL editor:

  ```sql
  insert into public.editors (user_id, email)
  select id, email from auth.users where email = 'you@example.org';
  ```

  The first time an editor signs in, the Editor shows a QR code for their authenticator app.

### The Editor

- [x] Add two repository **variables**. Done on 16 December 2026 (UTC) by a maintainer: **`EDITOR_SUPABASE_URL`** = `https://zmvfdosejhmtddmuvuks.supabase.co` and **`EDITOR_SUPABASE_PUBLISHABLE_KEY`** = the desk's publishable key (it starts `sb_publishable_`). Neither is secret; never use a key that starts `sb_secret_`.
- [x] Run the **Editor deploy** workflow. Done on 16 December 2026 (UTC), [run 49694195708](https://github.com/radiofreelove/chairside/actions/runs/49694195708), before the Worker had any address.
- [x] Set up Cloudflare Access. Done on 16 December 2026 (UTC) by a maintainer, at the owner's request, on the account's existing Zero Trust organization (`shy-salad-0cba.cloudflareaccess.com`): a self-hosted application "Chairside desk" for **`desk.readchairside.com`**, with the one-time PIN login method only, a 24-hour session, hidden from the App Launcher, and one reusable Allow policy, "Chairside desk: owner only", that includes only the owner's email address. To add or change an editor's address, edit that policy (Zero Trust, Access, Policies).
- [x] Only once the Access application exists, attach the hostname. Done on 16 December 2026 (UTC) by a maintainer, right after the Access application: `desk.readchairside.com` is a custom domain of `chairside-editor`. A request without an Access session is sent to the Access sign-in page (checked with `apps/editor/tool/check_access.sh`, and for a deep path such as `/main.dart.js`).
- [x] Run **Editor deploy** again. Done on 16 December 2026 (UTC), [run 49694880058](https://github.com/radiofreelove/chairside/actions/runs/49694880058): its last step confirmed that only the Access sign-in page answers. Redeployed after PR #2 on 16 December 2026 (UTC), [run 49855374884](https://github.com/radiofreelove/chairside/actions/runs/49855374884) (Worker version `c330a2c4-1829-4cea-8014-3823b602354d`), with the same Access check passing.
- [x] Sign in to the Editor (only you, after the Site URL step above). Done on 16 December 2026: the owner signed in, set up the authenticator, and a maintainer checked the desk holds one verified TOTP factor and a two-factor (`aal2`) session for the editor. To sign in: go to `https://desk.readchairside.com` and enter the Access code sent to your email address. Enter the same address and choose "Send link". Open the desk's email in the same browser on the same device and tap its link; the Editor opens in a new tab. Scan the QR code with your authenticator app and enter the code it shows.

### Publishing

- [x] Make the edition signing key. Done on 16 December 2026 (UTC) by a maintainer, at the owner's request, with `tools/pipeline/tool/make_edition_key.sh` outside any git checkout: key ID **`2026-12`**, public key `zp8r7wjaS+141q+GaOkhepl4BCts8mK4PY5OLPNAWG8=`. The private key went straight into the secret below and the local file was destroyed, so **there is no offline copy**: the secret is the only one, and GitHub never shows it again. If it is lost or exposed, make a new key and follow [operations.md](../operations.md#rotating-the-signing-key). Before the app ships this costs nothing; once it ships, a replacement key needs an app update. If you want a backup you hold yourself, make your own key before Phase 6 and rotate to it.
- [x] Add the private key's whole PEM text as the repository secret **`EDITION_SIGNING_KEY`**. Done on 16 December 2026 (UTC).
- [x] Add the public key to `config/edition_keys.json` and `trustedEditionKeys` in `packages/chairside_model/lib/src/verify.dart`. Done in the same change as this entry; the publish job refuses to sign with a key the app does not trust.
- [x] Turn on the publish job's login. Done on 16 December 2026 (UTC) the same way as the pipeline's: a different 48-character random password, only its SCRAM verifier sent to the database, the plain password only in the secret below.
- [x] Add the repository secret **`PUBLISH_DATABASE_URL`**. Done on 16 December 2026 (UTC): the same pooler string as `DESK_DATABASE_URL` with the user `chairside_publisher.zmvfdosejhmtddmuvuks` and its own password. The login was tested over TLS before the secret was saved.
- [x] Approve the edition Worker and its route. Done on 16 December 2026 (UTC) with your yes: an empty `chairside-edition` Worker (static assets only, no files yet, workers.dev and preview addresses off) and the route **`readchairside.com/edition/*`** on it. Until the first edition is published, `/edition/` addresses answer an empty 404. The deploy token cannot add routes; if the route is ever removed, every publish fails at the read-back step with the reason shown in the Editor, and readers are unaffected.
- [ ] Queue the first edition in the Editor and run **Publish edition** from the Actions tab (or wait for the next run at 14:07, 17:07, 20:07 or 23:07 UTC). The Edition screen shows the result.
- [ ] Publish 7 editions end to end. This is the Phase 4 gate (see the [roadmap](../roadmap.md#phase-4-the-editor-and-publishing)).

The retraction sweep needs nothing new: it uses `DESK_DATABASE_URL`, which exists since 16 December 2026, so it first runs on Monday 21 December 2026 at 09:23 UTC and every Monday after. Until a story is published it has nothing to look at.

## Phase 5 and 6: the app

- [ ] Enroll in the Apple Developer Program ($99 a year) if not already enrolled. Decide between an individual account (your legal name is shown as the seller) and an organization account (needs a D-U-N-S number).
- [ ] Register the bundle ID **`com.readchairside.app`** in the Apple Developer portal.
- [ ] Create the App Store Connect app record. The name "Chairside" may already be taken; pick a fallback if so.
- [ ] Set availability to the **United States only**.
- [ ] Create an App Store Connect API key (role: App Manager) and add its issuer ID, key ID and private key as repository secrets (exact names are set in Phase 5).
- [ ] Before the first release, make the next edition signing key and add its public key to `config/edition_keys.json` and `trustedEditionKeys`, so the app ships trusting two keys and a lost or exposed key can be replaced without an app update (see [operations.md](../operations.md#rotating-the-signing-key)). Only `2026-12` is trusted today, and its private half exists only in the `EDITION_SIGNING_KEY` secret. Keep a copy of the next key you hold yourself.
- [ ] Install TestFlight and complete the VoiceOver walkthrough.
- [ ] Answer the age rating questionnaire and submit for review.

## Things only the owner approves, at any phase

- Any cost, subscription or change to a spend limit.
- Any change to DNS or to what readchairside.com serves.
- Any App Store submission or release.
- Making the repository public or changing the license.
