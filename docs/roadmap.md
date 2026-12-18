# Roadmap

Chairside is delivered in eight phases. Each ends at a gate that the owner can check without reading code. A phase is done only when its gate evidence is recorded here.

The website comes first because it is public and depends on nothing else. The app and the pipeline both build on the shared packages from Phase 2. The app does not go to App Review until seven editions have been published end to end.

## Summary

| Phase | Name | Who | Status |
| --- | --- | --- | --- |
| 0 | Groundwork | Owner and maintainers | Done |
| 1 | Website | Maintainers; owner signs off | Done |
| 2 | Shared core | Maintainers | Done |
| 3 | Desk and pipeline in shadow mode | Maintainers; owner rates drafts | In progress |
| 4 | The Editor and publishing | Maintainers; owner uses it | Built; waiting for owner setup |
| 5 | iPhone and iPad app | Maintainers; owner tests | Not started |
| 6 | App Store submission | Maintainers prepare; owner submits | Listing drafted and checked; not submitted |
| 7 | Operate | Owner and maintainers | Not started |

## Phase 0: Groundwork

**Delivers:** this repository as a Dart pub workspace; shared analyzer settings; CI for formatting, analysis, tests and repository checks; the bundled fonts with checksums and licenses; the Gemini REST client with cost estimates and the spend guard; a manual Gemini smoke-test workflow; and this documentation.

**Owner actions:** the accounts and keys in [setup/accounts.md](setup/accounts.md), at least the Google Cloud project, its $40 spend cap and budget alerts, and the `GEMINI_API_KEY` repository secret.

**Gate:**

- [x] CI is green on `main` ([run 49456127965](https://github.com/radiofreelove/chairside/actions/runs/49456127965), 15 December 2026).
- [x] The "Gemini smoke test" workflow succeeds, its job summary shows the call's tokens and estimated cost, and the same call appears in Google AI Studio's usage view ([run 49457094423](https://github.com/radiofreelove/chairside/actions/runs/49457094423), 15 December 2026; the owner confirmed the result).

**Evidence:** CI run linked above. The smoke-test run asked for `gemini-flash-lite-latest`, which resolved to `gemini-3.5-flash-lite`; it used 16 input tokens, 5 output tokens and no thinking tokens, for an estimated cost of $0.000018.

## Phase 1: Website

**Delivers:** readchairside.com as a Jaspr static site with the daylight design: home, privacy, editorial standards, support and a 404 page. Zero JavaScript and strict security headers. Deployed to a preview address first; the domain is pointed at it only with the owner's approval, and `www` redirects to the apex.

**Gate:**

- [x] CI proves there is no `<script>` tag on any page and that every page sends the security headers ([run 49460331435](https://github.com/radiofreelove/chairside/actions/runs/49460331435), 15 December 2026). The live headers are checked again by the deploy workflow once the preview is up.
- [x] Automated accessibility checks pass on every page (same run: axe-core found no violations on any of the five pages at 1280 and 320 px wide, or with the comfort preview changed).
- [x] The owner signs off on the look at the preview address. On 15 December 2026 the owner approved everything except the home page's phone preview and asked for a working app preview in its place; after it was built and deployed, the owner approved putting the site live.
- [x] The owner approves the domain switch (15 December 2026).

**Status:** done. The site, its tests, the accessibility checks and the deploy workflow are built, and CI is green (60 site tests; axe-core clean, including a click-through of the app preview). Headers were also checked locally against `wrangler dev`. The preview is live at https://preview.readchairside.com (deployed 15 December 2026; live header checks passed; search engines are told not to index it). On 15 December 2026, with the owner's approval, readchairside.com moved to the new site, and the live checks passed on both hostnames. Deploys now run from the "Website deploy" workflow with a single-permission token. Phase 1 is done. How the site is built and served: [website.md](website.md) and [decision 0010](decisions/0010-workers-static-assets-hosting.md).

## Phase 2: Shared core

**Delivers:** `chairside_model` (edition format v1, enums, palettes, layout tokens, copy) and `chairside_rules` (prefilter, validator, scorer, gate, edition assembly rules), with contrast and blue-ceiling tests for all four palettes.

**Gate:**

- [x] Every rule in [editorial-rules.md](editorial-rules.md) has passing and failing test cases. `packages/chairside_rules/test/rule_coverage_test.dart` holds both for each of the 34 rule IDs and fails if a rule lacks either; 337 tests in all.
- [x] Every palette passes the contrast and blue-ceiling tests. `packages/chairside_model/test/palettes_test.dart` recomputes the measured values in [design-system.md](design-system.md#measured-values) and checks every palette rule, and made-up palettes that break each rule are rejected.
- [x] The edition format is frozen as v1 with a JSON Schema and golden files: `packages/chairside_model/schema/` and `test/goldens/`, frozen 15 December 2026 (see [edition-format.md](edition-format.md)). 163 model tests, including a signed golden verified with OpenSSL.

**Status:** done. Both packages, their tests and the `dependency_rules` repository check are built, and CI is green with them ([run 49565327813](https://github.com/radiofreelove/chairside/actions/runs/49565327813), 15 December 2026). Judgment calls made while turning the rules into code (for example that a phase 2 trial reaches the evidence minimum only when randomized, and that a surrogate headline without numbers is capped) are written into [editorial-rules.md](editorial-rules.md), so the owner can review and change them there.

## Phase 3: Desk and pipeline in shadow mode

**Delivers:** the Supabase schema with row-level security, transition functions and database tests; the nightly pipeline with source adapters, integrity checks, Gemini batches and the cost ledger. Drafts land in the desk; nothing publishes. Prices in `config/gemini_models.json` are checked against Google's pricing page and marked verified.

**Status:** running in shadow mode. The desk is connected: `chairside_pipeline` has a login and the `DESK_DATABASE_URL` secret exists (16 December 2026), and the first hand run in `intake-only` mode stored 117 items from 9 of the 12 enabled sources ([run 49694125217](https://github.com/radiofreelove/chairside/actions/runs/49694125217)); the three FDA sources were refused with HTTP 401 on that runner but answered from another runner minutes later, so `SafeFetcher` now falls back across checked public address families and their health is tracked in `sources`. Done: the desk schema, row-level security, transition functions and database tests (with `supabase/migrations/20261216140000_audit_fixes.sql` applied to `chairside-desk` as hosted migration `20261216170906` `audit_fixes`); the reviewed source list (16 sources, 12 enabled) and intake; the Gemini batch layer, prompts, triage, drafting with every code check, the fact check and the ledger; the desk writer and the nightly workflow (full run plus three follow-ups a day that self-heal missed full runs via `--intake-if-stale-hours 18`). The first scheduled full run ([run 49758835836](https://github.com/radiofreelove/chairside/actions/runs/49758835836), 16 December 2026) ran live Gemini batches and surfaced three production bugs (OpenAPI `responseSchema` formatting, stage validation on non-news decisions, and unphased randomized trials), all fixed alongside the pre-Phase-5 audit. After PR #2 merged into `main` (`3eb28d9`), `Website deploy` ([run 49855369646](https://github.com/radiofreelove/chairside/actions/runs/49855369646), Worker version `65d77563-52fb-48fa-a73d-e3ede3f43b0e`), `Editor deploy` ([run 49855374884](https://github.com/radiofreelove/chairside/actions/runs/49855374884), Worker version `c330a2c4-1829-4cea-8014-3823b602354d`) and a manual `follow-up` `Nightly pipeline` check ([run 49855381111](https://github.com/radiofreelove/chairside/actions/runs/49855381111), pipeline run 3, succeeded at $0 after UTC day caps were met in run 2) all completed cleanly. Run 3 sent nothing to Gemini, so the `responseSchema` change is not yet confirmed live, and on 16 December the desk held no drafts: run 2's 12 draft answers all lacked `self_scores` and each cost its candidate an attempt while the run reported success. A batch in which no answer can be read now fails the run with the reason and costs no attempt ([decision 0015](decisions/0015-unreadable-batch-fails-the-run.md)).

**Gate:**

- [ ] 14 consecutive nightly runs complete.
- [ ] The owner rates a sample of drafts and the ratings are recorded.
- [ ] Spend stays inside the ledger limits and matches Cloud Billing within a few cents.

## Phase 4: The Editor and publishing

**Delivers:** the Flutter web desk behind Cloudflare Access with an email sign-in link and TOTP: queue, side-by-side source and draft, live checks, approve, reject, retract, and an edition builder. The publish job re-checks, signs and deploys. Story credits that meet each source's terms (naming NCI, EMA, MHRA and the Open Government Licence, and the date a ClinicalTrials.gov record was read). The weekly retraction sweep.

**Status:** built, and CI is green ([run 49682739421](https://github.com/radiofreelove/chairside/actions/runs/49682739421), 16 December 2026). Done: the Phase 4 desk migration and its database tests (applied to the hosted desk on 16 December 2026 with the owner's yes); the publish job (claim, every rule again, a source re-check, signing with a trusted key only, deploy to its own Worker, read-back and verification) and the separate edition Worker ([decision 0012](decisions/0012-edition-on-its-own-worker.md)); story credits; the weekly retraction sweep; and the Editor with sign-in, the queue, side-by-side review with live checks and source highlights, decisions, corrections, retractions, ratings, the edition builder and the Health screen, with 94 tests and a deploy workflow that checks only Cloudflare Access answers ([decision 0013](decisions/0013-editor-on-flutter-web-behind-access.md)). Set up on 16 December 2026: the empty edition Worker and its route `readchairside.com/edition/*` (with the owner's yes); then, at the owner's request, the Editor's variables and deploy, the Cloudflare Access application "Chairside desk" and the custom domain `desk.readchairside.com` behind it ([run 49694880058](https://github.com/radiofreelove/chairside/actions/runs/49694880058) confirmed that only Access answers), the first signing key `2026-12` (trusted in `verify.dart` and `config/edition_keys.json`), and the publisher's login and `PUBLISH_DATABASE_URL`. The owner turned sign-ups off and created the editor account, which is on the editor list. Supabase does not let new free-plan projects edit email templates, so the Editor now signs in with the standard email sign-in link, then TOTP ([decision 0014](decisions/0014-desk-sign-in-link.md)). The owner set the Site URL and signed in to the Editor with both factors on 16 December 2026, so the desk is ready for review once drafts arrive. After PR #2 merged on 16 December 2026, migration `20261216140000_audit_fixes.sql` was applied to `chairside-desk` (`20261216170906` `audit_fixes`) and `Editor deploy` ([run 49855374884](https://github.com/radiofreelove/chairside/actions/runs/49855374884), Worker version `c330a2c4-1829-4cea-8014-3823b602354d`) redeployed the updated Editor behind Cloudflare Access. Publishing also needs Phase 3's pipeline running, so there are drafts to approve.

**Gate:**

- [ ] The owner publishes 7 editions end to end.
- [x] A tampered edition is rejected by the app's verification code in tests: `packages/chairside_model/test/verify_test.dart` ("rejects a tampered payload, wherever the change is", and a changed story with the same shape) and `test/envelope_test.dart`, run on the Dart VM and in Chrome in CI; the publish job's read-back uses the same `readSignedEdition`.

## Phase 5: iPhone and iPad app

**Delivers:** every screen on `cupertino_ui`, on-device storage, the offline edition, signature verification, on-device read-aloud, share and print, the privacy manifest, and no analytics or third-party SDKs.

**Gate:**

- [ ] Automated tests show zero overflow across 4 palettes, text up to 3.1 times, and a 320 by 568 pt screen, on iPhone and iPad sizes.
- [ ] The owner passes a VoiceOver walkthrough on a TestFlight build.

## Phase 6: App Store submission

**Delivers:** listing text, screenshots captured automatically from the app, review notes explaining the editorial method, the privacy label, age rating answers and export compliance. See [app-store.md](app-store.md).

**Status:** the listing (name, subtitle, keywords, promotional text, description, screenshot captions, review notes and the Accessibility Nutrition Labels to evaluate) is drafted in `config/app_store_listing.json` and held to Apple's limits and the house language rules by tests (16 December 2026). Nothing is submitted, and no App Store Connect record exists yet.

**Gate:**

- [ ] The app is approved.
- [ ] The owner starts a phased release.

## Phase 7: Operate

**Delivers:** daily editions, the weekly retraction sweep, a monthly cost and dependency check, and a quarterly Flutter upgrade. See [operations.md](operations.md).

**Gate:** each routine runs on schedule for 30 days, and every change to live infrastructure happens only with the owner's yes.

## Change log

| Date | Change |
| --- | --- |
| 2026-12-18 | Refined the website home page and working app preview (hero key facts, subgrid-aligned ergonomics cards with display figures, hairline card borders, plain-text Clinic Visit Prep preview, full-width primary Save action pill, and centered resting card with a direct Clinic Visit Prep trigger when stories are saved) and recorded the matching Phase 5 surface, card hierarchy, resting-card, and sheet ergonomics details in `docs/design-system.md` and `docs/reader-app.md`. Merged as PR #7 (`6e27cdc`) and deployed via `Website deploy` ([run 50327160295](https://github.com/radiofreelove/chairside/actions/runs/50327160295), Worker version `a8b82fee-9fe8-4d2f-b7a0-6ec9305f0b1b`) with live checks passing on both `readchairside.com` and `preview.readchairside.com`. |
| 2026-12-17 | Audited the Editor after the review screen loaded grey in production: moved `DeskScope` above `MaterialApp` so pushed review routes resolve it, dismissed pushed routes on session expiry, guarded `DeskLoader` reloads, wrapped network errors in `SupabaseDesk` and `runDeskChange` with `try`/`finally` unlock guards, recomputed live checks before saving edits or corrections, wired narrow-viewport Source tab switching and initial scroll, fixed midnight UTC rollover and return-from-review reloads on `EditionScreen`, added startup session-check retry recovery, synced reloaded ratings, and showed stored findings for purged drafts. Pending merge and owner-approved `Editor deploy`. |
| 2026-12-17 | Hardened the unreadable-batch safeguard ([decision 0015](decisions/0015-unreadable-batch-fails-the-run.md)) to catch majority-unreadable batches while preserving readable answers, pause broken steps on same-day scheduled follow-ups (`--retry-unreadable` on manual dispatch), group errors by base message, keep `failed` status when an unreadable batch precedes a spend stop, and spell out nested JSON shapes in `draft.v1.md` and `fact_check.v1.md` within the existing cost cap. |
| 2026-12-16 | Investigated the empty Editor queue after pipeline run 2: the desk held 0 drafts, all 12 draft answers had failed with "self_scores must be an object" (complete answers, 548 to 686 output tokens each), and run 3 could not retry them because run 2 had used the day's request limits. A batch in which no answer can be read now fails the run with the most common error and costs no candidate an attempt, and reader errors name what came back ([decision 0015](decisions/0015-unreadable-batch-fails-the-run.md)). The desk was only read; nothing live was changed. |
| 2026-12-16 | Pre-Phase-5 audit across Phases 0 to 4 and fixes for the three bugs surfaced by the first scheduled nightly run (`49758835836`): converted `responseJsonSchema` to Gemini OpenAPI 3.0 `responseSchema` for Batch API acceptance, skipped stage checks on `is_patient_news: false` triage decisions, and allowed unphased randomized trials under `phase2_trial`/`phase3_trial`. Also hardened `chairside_model` reader storage helpers, `chairside_rules` grounding and number extraction, `chairside_gemini` key redaction and `BigInt` pricing, `repo_check` Phase 5 guardrails, Supabase RLS/transitions (`supabase/migrations/20261216140000_audit_fixes.sql`, applied to hosted `chairside-desk` as migration `20261216170906` `audit_fixes` with the owner's yes), Editor queue/rating/preview parity, cross-night multi-ID dedupe, `SafeFetcher` dual-stack public fallback, missed-cron `--intake-if-stale-hours 18`, and publish log scrubbing. Merged as PR #2 (`3eb28d9`); afterwards, ran `Website deploy` ([run 49855369646](https://github.com/radiofreelove/chairside/actions/runs/49855369646), Worker version `65d77563-52fb-48fa-a73d-e3ede3f43b0e`), `Editor deploy` ([run 49855374884](https://github.com/radiofreelove/chairside/actions/runs/49855374884), Worker version `c330a2c4-1829-4cea-8014-3823b602354d`) and a manual `follow-up` `Nightly pipeline` check ([run 49855381111](https://github.com/radiofreelove/chairside/actions/runs/49855381111), pipeline run 3, succeeded at $0). |
| 2026-12-16 | At the owner's request, the two commits made under the owner's name were re-authored with the account handle (now `4c71794` and `3739091`, same content and dates) and `main` was force-pushed; seven Actions runs that linked to commits carrying the owner's name were deleted. See [going-public.md](setup/going-public.md). |
| 2026-12-16 | Post-public setup completed after the owner made the repository public and created an initial wiki page: description, homepage and 14 topics set; secret scanning, push protection and private vulnerability reporting enabled (and added to `SECURITY.md`); the two 15 December pre-rewrite Actions runs (`49554886974` and `49554976034`) deleted; `Protect main` ruleset (ID 29668590) created; `Wiki sync` run 49733955717 published all 14 wiki pages via `GITHUB_TOKEN`; `sourceRepositoryUrl` enabled in `site/lib/src/launch.dart` and deployed to readchairside.com (run 49735362187, Worker version `45aecaf2-bd10-44ea-9f72-58ee1d1605a5`). |
| 2026-12-16 | Public launch preparation, at the owner's request. Website deployed (run 49722330270): About, Corrections and Accessibility pages, footer and credit line, social card, touch icon, microdata and keyword titles; launch switches off. README and docs rewritten for public readers, with a FAQ, AI use, costs, verifying an edition, a going-public checklist, community files and the wiki's source with its export and sync workflow. The publish job's Actions log lines now omit story text. The `rules` issue label created. Repository description and topics left for the owner, because the maintainer's GitHub access refuses repository settings. |
| 2026-12-16 | The owner deleted the account's older Supabase project; the desk project `chairside-desk` is now the only one. |
| 2026-12-16 | The owner set the Supabase Site URL and signed in to the Editor: link, then authenticator setup. The desk shows one verified TOTP factor and an `aal2` session for the editor. |
| 2026-12-16 | The owner turned off Supabase sign-ups and created the editor account; a maintainer added it to `public.editors`. The Magic Link email template cannot be edited on a new free-plan project, so the Editor signs in with Supabase's standard email sign-in link instead of a code, then TOTP. Decision 0014 recorded, and the wording in AGENTS.md section 2 updated with the owner's yes. |
| 2026-12-16 | At the owner's request: the pipeline's and the publisher's logins turned on (only SCRAM verifiers sent to the database) and `DESK_DATABASE_URL` and `PUBLISH_DATABASE_URL` saved; the first `intake-only` run (117 items stored); the Editor's two variables and its first deploy; the Cloudflare Access application "Chairside desk" (one-time PIN, owner's address only), then `desk.readchairside.com` attached to `chairside-editor` and checked to answer only through Access; the first edition signing key `2026-12` made, saved as `EDITION_SIGNING_KEY` with no other copy, and trusted in the code. No cost beyond the planned Gemini spend, which starts with the next scheduled run. |
| 2026-12-16 | Phase 4 built: the Editor (`apps/editor`), its deploy workflow and the `chairside-editor` Worker config; the publish job, the edition Worker config and the weekly sweep (built 15 December). The rules' assessment is now one shared function for the pipeline, the Editor and the publish job. Decisions 0012 and 0013 recorded. Nothing deployed and no cloud setting changed; the owner's steps are in the setup checklist. |
| 2026-12-16 | With the owner's yes: the Phase 4 migration applied to the hosted desk, and the empty `chairside-edition` Worker uploaded with the route `readchairside.com/edition/*`. The website was checked before and after and still serves every other path. |
| 2026-12-15 | Desk project `chairside-desk` created and the three desk migrations applied, with the owner's yes. The account's older Supabase project emptied (tables, functions, types, sign-in records) and paused, also with the owner's yes; deleting it is a dashboard step for the owner. |
| 2026-12-15 | Phase 3 started. Before it began, the owner confirmed the Google-side limits: the $40 Gemini API spend cap, a $38 spend cap in the Google Cloud console, and budget alerts. The website's app preview end card changed to match the app (deploy run 49570420975, approved by the owner). |
| 2026-12-15 | Phase 2 gate met (CI run 49565327813). Phase 2: `chairside_model` and `chairside_rules` built; edition format v1 frozen; editorial rules, design system and edition format pages updated to match the code. The Pages project `chairside-site`, its Access login and the "Chairside Editors Only" Access rule deleted with the owner's yes. |
| 2026-12-15 | One-click deploys from GitHub working, with the deploy token cut down to Workers Scripts Write and an expiry of 15 December 2027. The Worker and `/admin/` Access login left from before the switch removed with the owner's yes. Accessibility checks moved to Playwright 1.66.0. |
| 2026-12-15 | Phase 1 gate met. readchairside.com moved to the new site with the owner's approval; the earlier Worker is kept, with no hostname, for rollback. |
| 2026-12-15 | Home page: the static phone picture replaced by a working, script-free app preview with two real sample studies (see [website.md](website.md#app-preview)). |
| 2026-12-15 | Website preview deployed to preview.readchairside.com. |
| 2026-12-15 | Phase 0 gate met (smoke test run 49457094423). Phase 1 started: website, tests, accessibility checks and preview deploy workflow. |
| 2026-12-15 | Repository created; Phase 0 started. Owner decisions recorded: repository name `chairside`; iPhone and iPad; United States only; Gemini's medical-use clause accepted; Ultra plan credits to be checked against the project's billing account. |
