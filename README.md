# Chairside

Chairside is a calm daily edition of cancer research news for people sitting in the infusion chair, and for the people sitting beside them. Each edition holds at most six short, plain-language stories. Every story links its primary source, every number is checked against that source by code, and a human editor approves every word before it is published. The edition ends on purpose: "You're all caught up for today. Rest easy."

- Website: [readchairside.com](https://readchairside.com)
- App: Chairside for iPhone and iPad, United States App Store
- Editorial contact: editorial@readchairside.com

Chairside is educational news. It is not medical advice, and it always points readers back to their care team.

## What makes it different

- **Data Not Collected.** The app makes one anonymous request for a signed, static edition file. It sends no identifiers, has no accounts, and contains no analytics, advertising or crash-reporting code. Saved stories, notes and settings never leave the device.
- **A finite edition.** Six stories at most, then a resting card. No infinite feed, no streaks, no notifications.
- **Code checks, a person decides.** An overnight pipeline gathers public research and regulatory news. Gemini drafts summaries from public text only, deterministic code checks every claim, and the editor approves, edits or rejects each story in a private desk.
- **Built for the chair.** Warm palettes with no pure white or hospital blue, bundled hyperlegible fonts, large targets within thumb reach, text that scales to 3.1 times without clipping, and full VoiceOver support.
- **Costs a few dollars a month.** Hosting, database and CI run on free tiers. Gemini spend is capped in code at $30 a month, well under a $40 Google-side cap.

## Status

| Phase | What it delivers | Status |
| --- | --- | --- |
| 0. Groundwork | This repository, CI, fonts, Gemini client and spend guard, documentation | Done |
| 1. Website | readchairside.com as a zero-JavaScript static site | Live at readchairside.com since 15 December 2026 |
| 2. Shared core | Edition format, editorial rules, palettes and tokens as Dart packages | Done |
| 3. Desk and pipeline (shadow mode) | Supabase desk and nightly pipeline; drafts only, nothing publishes | In progress |
| 4. The Editor and publishing | Private review desk, signed editions, weekly retraction sweep | Not started |
| 5. iPhone and iPad app | The reader app on `cupertino_ui` | Not started |
| 6. App Store submission | Listing, screenshots, review notes, phased release | Not started |
| 7. Operate | Daily editions and routine maintenance | Not started |

Each phase ends at a gate the owner can check. The details are in [docs/roadmap.md](docs/roadmap.md).

## How it fits together

```mermaid
flowchart LR
  sources["Public sources<br/>regulators, literature,<br/>trial registry, institutes"] --> pipeline["Pipeline<br/>Dart CLI on GitHub Actions"]
  pipeline <--> gemini["Gemini API<br/>public text only,<br/>spend guard"]
  pipeline --> desk[("Editorial desk<br/>Supabase Postgres")]
  editor["The Editor<br/>private Flutter web"] <--> desk
  desk --> publish["Publish job<br/>re-check, sign, deploy"]
  publish --> site["readchairside.com<br/>Cloudflare static files"]
  site --> app["Chairside app<br/>iPhone and iPad"]
```

The reader app never talks to the database, to Gemini or to any account system. It fetches `https://readchairside.com/edition/v1/latest.json`, verifies the signature on the device, and does all filtering and saving locally. See [docs/architecture.md](docs/architecture.md).

## Repository layout

```text
chairside/
  AGENTS.md                 Rules for every contributor, human or automated
  README.md                 This file
  analysis_options.yaml     Shared lint and analyzer settings
  pubspec.yaml              Dart pub workspace root
  assets/fonts/             Bundled fonts with checksums and licenses
  config/                   Gemini model roles, prices and spend limits; the reviewed source list
  docs/                     Product, design, editorial and operations docs
  packages/
    chairside_gemini/       Gemini REST client, cost estimates, spend guard
    chairside_model/        Edition format v1, enums, palettes, tokens, app copy
    chairside_rules/        Every editorial rule, scoring, the gate, edition assembly
  tools/
    pipeline/               The nightly pipeline: sources, screening, Gemini batches, the desk writer
    repo_check/             Repository checks run in CI
    site_a11y/              Accessibility checks for the built website
  site/                     readchairside.com: Jaspr pages, styles, web fonts, tests
  edge/                     Cloudflare Worker config and response headers
  supabase/                 Desk database migrations and tests
  .github/                  CI workflows, templates, Dependabot
```

`apps/editor` holds the Editor, the private review desk (see [docs/editor-desk.md](docs/editor-desk.md)). Phase 5 adds `apps/reader`, the iPhone and iPad app. The full layout is in [docs/architecture.md](docs/architecture.md#repository-layout).

## Getting started

You need Flutter 3.50.3, which includes Dart 3.14.3, OpenSSL for the edition signature tests, PostgreSQL 15 or later for the desk database tests, and Node 20 or later for the website's accessibility checks. No Mac is needed before Phase 5.

```sh
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
(cd packages/chairside_gemini && dart test)
(cd packages/chairside_model && dart test)
(cd packages/chairside_rules && dart test)
(cd tools/pipeline && dart test)
(cd tools/repo_check && dart test)
(cd site && dart test)
bash supabase/tool/test.sh -- bash -c 'cd tools/pipeline && dart test test/postgres_desk_test.dart'
dart run tools/repo_check/bin/repo_check.dart
```

The database line applies the desk migrations to a throwaway local Postgres, runs the database tests, and then runs the pipeline's desk code against it as the pipeline's own role. `bash supabase/tool/test.sh` alone runs only the database tests.

To build the website into `site/build/site` and run its accessibility checks:

```sh
dart run chairside_site:build
(cd tools/site_a11y && npm ci && npm run check)
```

To check that a Gemini API key, billing and the configured model work, with one call that costs a fraction of a cent:

```sh
GEMINI_API_KEY=... dart run chairside_gemini:gemini_smoke
```

Never paste a key into a file in this repository. In CI the key comes from the `GEMINI_API_KEY` repository secret. See [docs/development.md](docs/development.md) for the full workflow and [docs/gemini-and-budget.md](docs/gemini-and-budget.md) for the spend rules.

## Documentation

Start with [docs/README.md](docs/README.md), which indexes everything. The most important pages:

- [Product overview](docs/overview.md)
- [Architecture](docs/architecture.md)
- [Roadmap and phase gates](docs/roadmap.md)
- [Editorial rules](docs/editorial-rules.md)
- [Design system](docs/design-system.md)
- [Privacy and security](docs/privacy-and-security.md)
- [Gemini and the budget](docs/gemini-and-budget.md)
- [Owner setup checklist](docs/setup/accounts.md)

## Contributing

Read [AGENTS.md](AGENTS.md) and [CONTRIBUTING.md](CONTRIBUTING.md) first. Every change keeps CI green, keeps the documentation current, and keeps the privacy, clinical and accessibility rules intact.

## Security

Report vulnerabilities as described in [SECURITY.md](SECURITY.md). Please do not open a public issue for a security problem.

## License

The code is released under the [MIT License](LICENSE). Bundled fonts keep their own licenses, listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The Chairside name and app icon are not covered by the code license.
