# Architecture

Chairside has four runtime parts: a reader app that only reads, a static website that serves the app its edition, a private editorial desk, and a nightly pipeline. People touch the system in exactly two places: the editor deciding in the desk, and a reader's device fetching the edition.

## System context

```mermaid
flowchart LR
  subgraph public["Public internet"]
    sources["Public sources<br/>FDA, openFDA, EMA, MHRA, Health Canada<br/>PubMed, Europe PMC, journals<br/>ClinicalTrials.gov<br/>NCI, ESMO, MASCC"]
    site["readchairside.com<br/>Cloudflare static assets<br/>site + /edition/v1/latest.json"]
  end
  subgraph back["Back office (no reader data)"]
    pipeline["Pipeline<br/>Dart CLI, GitHub Actions"]
    gemini["Gemini API<br/>batch, JSON schema"]
    desk[("Desk<br/>Supabase Postgres, RLS")]
    editorapp["The Editor<br/>Flutter web<br/>Cloudflare Access + TOTP"]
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
| Website (`site`) | Jaspr static generation | 1 | Public pages with zero JavaScript; also serves the edition file |
| Edge configuration (`edge`) | Cloudflare Workers static assets, headers | 1 | Hosting, security headers, caching, `www` redirect |
| Shared model (`packages/chairside_model`) | Dart | 2 | Edition format, enums, palettes, layout tokens, copy |
| Shared rules (`packages/chairside_rules`) | Dart | 2 | Prefilter, validator, scorer, gate, edition assembly rules |
| Gemini client (`packages/chairside_gemini`) | Dart, REST | 0 | Calls, cost estimates, spend guard |
| Pipeline (`tools/pipeline`) | Dart CLI on GitHub Actions | 3 | Ingest, filter, integrity, triage, draft, check, fact-check, sweep |
| Desk database (`supabase`) | Supabase Postgres | 3 | Candidates, drafts, decisions, editions, audit log, cost ledger |
| The Editor (`apps/editor`) | Flutter web | 4 | Review, edit, approve, reject, retract, build editions |
| Publish job (`tools/pipeline publish`) | Dart CLI on GitHub Actions | 4 | Re-check, assemble, sign and deploy the edition |
| Repository checks (`tools/repo_check`) | Dart | 0 | Fonts, links, docs index, house style, secrets, platform scope, banned SDKs, dependency rules |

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
  ED->>GH: Request publish
  GH->>DB: Read approved stories
  GH->>GH: Re-run every check, enforce edition rules, sign
  GH->>CF: Deploy edition/v1/latest.json
  APP->>CF: GET /edition/v1/latest.json
  APP->>APP: Verify signature, cache, filter on device
```

## Trust boundaries

| Boundary | Credential | Control |
| --- | --- | --- |
| Sources to pipeline | None | HTTPS on port 443 only; every resolved address must be public, checked on every redirect hop and pinned for the connection; size, time and retry limits; per-host pacing |
| Pipeline to Gemini | API key in a GitHub secret | Public text only; spend guard before every call; output limits |
| Pipeline to desk | Dedicated database role | Insert and update on draft tables only |
| Editor to desk | Email code plus TOTP | Cloudflare Access in front; row-level security requires the second factor for writes |
| Publish to Cloudflare | Scoped API token and signing key | Every check re-run before signing |
| App to edition | None | Signature verified on the device; no identifiers sent |

The privacy and threat model is in [privacy-and-security.md](privacy-and-security.md).

## Why the edition is a static file

A static, signed file means the app needs no server of its own, no keys, and no way to identify a reader. It survives back-office outages (readers keep the last edition, clearly dated), it costs nothing to serve, and its integrity does not depend on the hosting provider because the app verifies the signature. See [decision 0002](decisions/0002-static-signed-edition.md) and [edition-format.md](edition-format.md).

## Repository layout

Current and planned layout. Folders marked with a phase do not exist yet.

```text
chairside/
  AGENTS.md, README.md, SECURITY.md, CONTRIBUTING.md, LICENSE
  THIRD_PARTY_NOTICES.md
  pubspec.yaml               Dart pub workspace root
  analysis_options.yaml      Shared analyzer and lint settings
  assets/fonts/              Bundled fonts, fonts.json manifest with checksums
  config/
    gemini_models.json       Model roles, prices, spend limits
    sources.json             Reviewed sources, their terms, authority, license tier and queries
  docs/                      This documentation
  packages/
    chairside_gemini/        Gemini REST client, pricing, spend guard
    chairside_model/         edition format v1 (schemas, golden files), enums, palettes, tokens, copy
    chairside_rules/         prefilter, validator, grounding, scorer, gate, edition assembly
  apps/
    reader/                  (Phase 5) Flutter iPhone and iPad app
      ios/                   Swift bridge: speech, share, print, signature check
    editor/                  (Phase 4) Flutter web desk
  tools/
    repo_check/              Repository checks run in CI
    site_a11y/               axe-core accessibility checks for the built site (Node, CI only)
    pipeline/                safe fetch, source adapters, screening, integrity checks, Gemini batches (triage, draft, fact check), the desk writer and the nightly run; later publish, sweep
  site/                      Jaspr static site: pages, styles, web fonts, build, tests
  edge/                      Cloudflare Worker config, _headers, pinned deploy tool
  supabase/                  desk migrations, row-level security, database tests
  .github/workflows/         ci, gemini-smoke, site-deploy, nightly; later publish, sweep, ios-release
```

## Dependency rules

- `apps/reader` may depend on `chairside_model` and `chairside_rules` (for display rules and edition parsing) but never on `chairside_gemini` or any other network client beyond `http` and `cupertino_http`.
- `chairside_model` depends on nothing outside the Dart SDK.
- `chairside_rules` depends only on `chairside_model`.
- `tools/pipeline` may depend on everything in `packages/`.
- `apps/editor` may depend on `chairside_model` and `chairside_rules` so the editor sees the same checks the publish job runs.

The `dependency_rules` check in `tools/repo_check` reads the pubspecs on every push and fails if `chairside_model` has any dependency, if `chairside_rules` depends on anything but `chairside_model`, or if the reader app (once it exists) depends on `chairside_gemini`. The `tracking_sdks` check also keeps AI clients out of the reader app. The reader app's other network clients, and the rules for `tools/pipeline` and `apps/editor`, are enforced in review.
