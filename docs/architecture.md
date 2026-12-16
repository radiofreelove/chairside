# Architecture

Chairside has four runtime parts: a reader app that only reads, a static website that serves the app its edition, a private editorial desk, and a nightly pipeline. People touch the system in exactly two places: the editor deciding in the desk, and a reader's device fetching the edition.

## System context

```mermaid
flowchart LR
  subgraph public["Public internet"]
    sources["Public sources<br/>FDA, openFDA, EMA, MHRA, Health Canada<br/>PubMed, Europe PMC, journals<br/>ClinicalTrials.gov<br/>NCI, ESMO, MASCC"]
    site["readchairside.com<br/>Cloudflare static assets<br/>website + /edition/ Worker"]
  end
  subgraph back["Back office (no reader data)"]
    pipeline["Pipeline<br/>Dart CLI, GitHub Actions"]
    gemini["Gemini API<br/>batch, JSON schema"]
    desk[("Desk<br/>Supabase Postgres, RLS")]
    editorapp["The Editor<br/>Flutter web, desk.readchairside.com<br/>Cloudflare Access + TOTP"]
    publish["Publish job<br/>re-check, sign, deploy"]
  end
  reader["Chairside app<br/>iPhone and iPad"]

  sources -- "HTTPS fetch" --> pipeline
  pipeline -- "public text only" --> gemini
  gemini -- "drafts, scores" --> pipeline
  pipeline -- "drafts, flags, ledger" --> desk
  editorapp <-- "review, approve" --> desk
  desk -- "approved stories" --> publish
  publish -- "signed edition" --> site
  site -- "one anonymous GET" --> reader
```

## Components

| Component | Technology | Phase | Responsibility |
| --- | --- | --- | --- |
| Reader app (`apps/reader`) | Flutter, `cupertino_ui`, Swift bridge | 5 | Fetch and verify the edition, show it, keep everything else on the device |
| Website (`site`) | Jaspr static generation | 1 | Public pages with zero JavaScript |
| Edge configuration (`edge`) | Cloudflare Workers static assets, headers | 1, 4 | Three static-assets Workers with their headers: `chairside-site` (the website), `chairside-edition` (only `/edition/*`, deployed by the publish job) and `chairside-editor` (the Editor, behind Cloudflare Access); `www` redirect |
| Fonts (`assets/fonts`, package `chairside_fonts`) | Font files with checksums | 0, 4 | The bundled fonts, as a Flutter package so the Editor and the app ship them |
| Shared model (`packages/chairside_model`) | Dart | 2 | Edition format, enums, palettes, layout tokens, copy |
| Shared rules (`packages/chairside_rules`) | Dart | 2 | Prefilter, validator, scorer, gate, edition assembly rules |
| Gemini client (`packages/chairside_gemini`) | Dart, REST | 0 | Calls, cost estimates, spend guard |
| Pipeline (`tools/pipeline`) | Dart CLI on GitHub Actions | 3 | Ingest, filter, integrity, triage, draft, check, fact-check, sweep |
| Desk database (`supabase`) | Supabase Postgres | 3 | Candidates, drafts, decisions, editions, audit log, cost ledger |
| The Editor (`apps/editor`) | Flutter web, `material_ui`, `supabase` | 4 | Review beside the source with live checks, edit, approve, reject, correct, retract, build and queue editions, rate drafts, watch health and spend |
| Publish job (`tools/pipeline`, `publish` command) | Dart CLI on GitHub Actions | 4 | Claim the queued edition, re-run every rule, re-check the sources, sign, deploy, read back and verify |
| Retraction sweep (`tools/pipeline`, `sweep` command) | Dart CLI on GitHub Actions | 4 | Weekly: ask Crossref and ClinicalTrials.gov about every story published in the last year and flag changes for the editor |
| Repository checks (`tools/repo_check`) | Dart | 0 | Fonts, links, docs index, the wiki, house style, secrets, platform scope, banned SDKs, dependency rules; the wiki export |

## Data flow for one edition

```mermaid
sequenceDiagram
  autonumber
  participant GH as GitHub Actions
  participant SRC as Public sources
  participant GEM as Gemini API
  participant DB as Desk (Supabase)
  participant ED as Editor
  participant CF as Cloudflare
  participant APP as Reader app

  GH->>SRC: Fetch feeds and APIs (HTTPS only)
  GH->>GH: Prefilter, dedupe, integrity checks
  GH->>DB: Insert candidates
  GH->>GEM: Triage batch (Flash-Lite)
  GH->>GEM: Draft batch (Flash)
  GH->>GH: Code checks and scoring
  GH->>GEM: Fact-check batch (Flash-Lite)
  GH->>DB: Drafts, scores, flags, ledger rows
  ED->>DB: Review, edit (re-checked live), approve
  ED->>DB: Queue the edition (stories in reading order)
  GH->>DB: Publish job claims the queued edition
  GH->>GH: Re-run every check, enforce edition rules
  GH->>SRC: Re-check each source (Crossref, ClinicalTrials.gov)
  GH->>GH: Sign with Ed25519
  GH->>CF: Deploy edition/v1/latest.json (Worker chairside-edition)
  GH->>CF: Read it back and verify it
  GH->>DB: Mark the edition and stories published
  APP->>CF: GET /edition/v1/latest.json
  APP->>APP: Verify signature, cache, filter on device
```

## Trust boundaries

| Boundary | Credential | Control |
| --- | --- | --- |
| Sources to pipeline | None | HTTPS on port 443 only; every resolved address must be public, checked on every redirect hop and pinned for the connection; size, time and retry limits; per-host pacing |
| Pipeline to Gemini | API key in a GitHub secret | Public text only; spend guard before every call; output limits |
| Pipeline to desk | Dedicated database role, `chairside_pipeline` | Insert and update on draft tables only; the sweep may only raise a retraction flag |
| Editor to desk | Cloudflare Access email code, then Supabase email sign-in link plus TOTP | Access in front of the Editor's hostname; row-level security requires the second factor (`aal2`) and the editor list for every read and write; changes only through desk functions |
| Publish job to desk | Dedicated database role, `chairside_publisher` | Reads the desk; can only mark a queued edition published or failed |
| Publish to Cloudflare | Scoped API token and signing key | Every check re-run before signing; the key must be one the app trusts; the live file is read back and verified before the desk calls it published |
| App to edition | None | Signature verified on the device; no identifiers sent |

The privacy and threat model is in [privacy-and-security.md](privacy-and-security.md).

## Why the edition is a static file

A static, signed file means the app needs no server of its own, no keys, and no way to identify a reader. It survives back-office outages (readers keep the last edition, clearly dated), it costs nothing to serve, and its integrity does not depend on the hosting provider because the app verifies the signature. See [decision 0002](decisions/0002-static-signed-edition.md) and [edition-format.md](edition-format.md).

## Repository layout

Current and planned layout. Folders marked with a phase do not exist yet.

```text
chairside/
  AGENTS.md, README.md, SECURITY.md, CONTRIBUTING.md, LICENSE
  CHANGELOG.md, CODE_OF_CONDUCT.md, SUPPORT.md, THIRD_PARTY_NOTICES.md
  pubspec.yaml               Dart pub workspace root
  analysis_options.yaml      Shared analyzer and lint settings
  assets/fonts/              Bundled fonts (package chairside_fonts), fonts.json manifest with checksums
  config/
    edition_keys.json        Public keys the app trusts for signed editions
    app_store_listing.json   The staged App Store listing, checked by the site tests
    gemini_models.json       Model roles, prices, spend limits
    sources.json             Reviewed sources, their terms, authority, license tier and queries
  docs/                      This documentation
  packages/
    chairside_gemini/        Gemini REST client, pricing, spend guard
    chairside_model/         edition format v1 (schemas, golden files), enums, palettes, tokens, copy
    chairside_rules/         prefilter, validator, grounding, scorer, gate, edition assembly
  apps/
    reader/                  (Phase 5) Flutter iPhone and iPad app
      ios/                   Swift bridge: speech, share, print
    editor/                  Flutter web desk (the Editor), its tests and build checks
  tools/
    repo_check/              Repository checks run in CI, and the wiki export
    site_a11y/               axe-core accessibility checks for the built site, and the brand image renderer (Node)
    pipeline/                safe fetch, source adapters, screening, integrity checks, Gemini batches (triage, draft, fact check), the desk writer, the nightly run, the publish job and the sweep
  site/                      Jaspr static site: pages, styles, web fonts, build, tests
  edge/                      Worker configs and _headers for the website, edition/ and editor/; pinned deploy tool
  supabase/                  desk migrations, row-level security, database tests
  wiki/                      Source of the GitHub wiki, published by the wiki-sync workflow
  .github/workflows/         ci, gemini-smoke, site-deploy, nightly, publish, sweep, editor-deploy, wiki-sync; later ios-release
```

## Dependency rules

- `apps/reader` may depend on `chairside_model` and `chairside_rules` (for display rules and edition parsing) but never on `chairside_gemini` or any other network client beyond `http` and `cupertino_http`.
- `chairside_model` depends on nothing outside the Dart SDK.
- `chairside_rules` depends only on `chairside_model`.
- `tools/pipeline` may depend on everything in `packages/`.
- `apps/editor` depends on `chairside_model` and `chairside_rules` so the editor sees the same checks the publish job runs, and never on `chairside_gemini`: it reads spend from the desk and never calls a model.
- `chairside_fonts` depends only on Flutter.

The `dependency_rules` check in `tools/repo_check` reads the pubspecs on every push and fails if `chairside_model` has any dependency, if `chairside_rules` depends on anything but `chairside_model`, if the fonts package depends on anything but Flutter, or if the reader app (once it exists) or the Editor depends on `chairside_gemini`. The `tracking_sdks` check also keeps AI clients out of the reader app. The reader app's other network clients, and the rules for `tools/pipeline`, are enforced in review.
