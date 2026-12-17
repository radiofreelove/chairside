# Changelog

Notable changes to Chairside, newest first. Dates are UTC. The reader app is not released yet, so entries are grouped by day rather than by version; the app's versions will be listed here from its first TestFlight build. The phase gates and their evidence are in [docs/roadmap.md](docs/roadmap.md), and changes to live infrastructure are recorded in the roadmap's change log.

## 2026-12-17

### Fixed

- Fixed the Editor review screen loading as a blank grey view in release web builds: `DeskScope` now wraps `MaterialApp` so pushed `ReviewScreen` routes inherit it, and signing out or losing a session pops open review routes and stops stale reloads. Also fixed permanent button lockups on network errors in `SupabaseDesk`, `runDeskChange`, `ReviewBody` and `EditionBuilder`; synchronous rule re-checks before saving edits or corrections; switching to and scrolling the Source tab on narrow viewports; midnight UTC rollover, refresh on return from review and fuller rebuild keys in `EditionScreen`; retry and start-over recovery when startup session verification fails; rating state sync on reload; and displaying stored findings when a draft's source text has been purged.
- Tightened the unreadable-batch safeguard from [decision 0015](docs/decisions/0015-unreadable-batch-fails-the-run.md): a batch fault now catches majority-unreadable batches (at least 3 and half of the batch, while keeping any readable answers), groups failure counts by base error message across varying key orders, pauses that step on scheduled follow-up runs later the same UTC day (manual runs pass `--retry-unreadable`), fixes fact-check failure wording, keeps run status `failed` when an unreadable batch precedes a spend stop, avoids quoting unknown claim fields in `parseFactCheck`, and spells out nested JSON object shapes directly in `draft.v1.md` and `fact_check.v1.md`.

## 2026-12-16

### Added

- The Editor, the private review desk: sign-in with an email link and an authenticator code, the queue, side-by-side source and draft with live checks and source highlights, approve, edit, reject, corrections, retractions, ratings, the edition builder and a Health screen. It runs as its own Worker behind Cloudflare Access.
- The first edition signing key, `2026-12`, trusted in the code and in [`config/edition_keys.json`](config/edition_keys.json).
- Website pages for [About](https://readchairside.com/about), [Corrections](https://readchairside.com/corrections) and [Accessibility](https://readchairside.com/accessibility); a footer with every policy page and Apple's trademark credit line; a social card and touch icon; Organization microdata; and launch switches for the App Store link, banner and source link, with the source link turned on once the repository went public and the App Store switches off until release.
- The App Store listing, drafted in [`config/app_store_listing.json`](config/app_store_listing.json) with tests that hold it to Apple's limits and the house language rules. Not submitted.
- A `check` command that runs the editorial rules on any sentence and source text with no API key or network: `dart run packages/chairside_rules/bin/check.dart --example`. A test pins every example on the wiki's [Rules explained](wiki/Rules-explained.md) page.
- Public documentation: the [FAQ](docs/faq.md), [how AI is used](docs/ai-use.md), [what it costs](docs/costs.md), [how to verify an edition](docs/verify-an-edition.md), a [support guide](SUPPORT.md), a [code of conduct](CODE_OF_CONDUCT.md), a rule gap issue form, and the source of the GitHub wiki in [`wiki/`](wiki/Home.md).

### Changed

- The desk signs in with Supabase's standard email sign-in link, then TOTP ([decision 0014](docs/decisions/0014-desk-sign-in-link.md)).
- Website titles name what Chairside is, and the 404 page is kept out of search results.
- The README is rewritten for people meeting the project for the first time.

### Fixed

- A nightly batch in which no answer can be read (as with the 12 draft answers in the first scheduled run, none with the required `self_scores`) now fails the run with the reason, on the Health screen and in GitHub, instead of reporting success and costing every candidate an attempt. Stored reader errors now say what came back, such as a missing field or a list where an object belongs ([decision 0015](docs/decisions/0015-unreadable-batch-fails-the-run.md)).
- Three nightly pipeline blockers surfaced by the first scheduled live run: Batch API requests now convert JSON schemas to Gemini's OpenAPI `responseSchema` format, `is_patient_news: false` triage decisions skip stage checks, and unphased randomized trials may use `phase2_trial` or `phase3_trial`.
- Pre-Phase-5 audit hardening across Phases 0 to 4: reader storage error handling and `/support` comfort-scale copy (`chairside-site` redeployed), grounding and numeric edge cases in `chairside_rules`, key redaction and `BigInt` pricing in `chairside_gemini`, Phase 5 guardrails in `repo_check`, desk transitions/indexes/grants in `20261216140000_audit_fixes.sql` (applied to `chairside-desk`), Editor queue/rating/preview parity (`chairside-editor` redeployed), cross-night multi-ID dedupe, `SafeFetcher` dual-stack public fallback, missed-cron `--intake-if-stale-hours 18`, and publish failure log scrubbing.

## 2026-12-15

### Added

- The workspace, CI, bundled fonts, the Gemini client and its spend guard, the repository checks and the documentation (Phase 0).
- readchairside.com as a static site with zero JavaScript, including a working preview of the app built from HTML and CSS (Phase 1).
- The shared core: the edition format version 1 with JSON Schemas and golden files, every editorial rule with passing and failing tests, scoring, the gate and edition assembly (Phase 2).
- The desk database with row-level security and tested desk functions; the nightly pipeline with reviewed sources, safe fetching, screening, integrity checks, Gemini batches, the fact check and the cost ledger (Phase 3).
- Ed25519 signature checks in plain Dart, story credits in the edition format, the publish job with its own edition Worker, and the weekly retraction sweep (Phase 4).

### Changed

- Gemini models pinned to exact codes, with prices verified on Google's pricing page.
- Trial and review protocols are screened out before drafting.
- The website's app preview end card uses the same words as the app.
