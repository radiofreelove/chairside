# Chairside

![Chairside: daily cancer research news with every number checked by code](docs/assets/github-social-preview.png)

A calm daily edition of cancer research news for people in the infusion chair, and the people beside them. At most six plain-language stories a day. Every number is checked against its primary source by code, a person approves every story, and the app collects nothing.

[Website](https://readchairside.com) · [Editorial standards](https://readchairside.com/editorial-standards) · [Corrections](https://readchairside.com/corrections) · [Privacy](https://readchairside.com/privacy) · [Documentation](docs/README.md) · [FAQ](docs/faq.md)

Chairside is educational news. It is not medical advice, and it always points readers back to their care team.

> **Where things stand (16 December 2026).** The website is live. The nightly pipeline runs in shadow mode, writing drafts that nobody outside the desk sees. The review desk and the signed publishing path are built and waiting for their first real edition. The iPhone and iPad app is next, and it goes to App Review only after seven editions have been published end to end. The [roadmap](docs/roadmap.md) has the details and the evidence for each gate.

## Why it exists

People in cancer treatment spend long, tired hours in a chair with a phone in one hand. The news they find there tends to be either hype ("miracle cure") or dread, sits in infinite feeds built to keep them scrolling, and is often paid for by tracking what they read. Chairside is the opposite on each count: a short edition that ends, written plainly, checked against the source, with nothing about the reader ever leaving their device.

## What a reader gets

- **A finite edition.** Six stories at most, then a resting card: "You're all caught up for today. Rest easy." No infinite feed, no streaks, no notifications.
- **Two layers per story.** A headline and a few lines on why it matters, then study notes for anyone who wants to know how the study was done and what the numbers mean.
- **The source, always.** Every story links its primary source: the regulator's notice, the journal article or the trial record.
- **Something to bring to the visit.** Save a story for the oncologist, write a question beside it, and print or share the list.
- **Built for the chair.** Controls within one thumb's reach on either side, text that scales to 3.1 times without clipping, warm palettes with no pure white or hospital blue, bundled hyperlegible fonts and full VoiceOver support.
- **Nothing tracked.** No accounts, analytics, advertising or crash reporting. The App Store privacy label will read Data Not Collected.

You can try a working preview of the app, built in CSS with zero JavaScript, on the [home page](https://readchairside.com).

## How a story is made

```mermaid
flowchart LR
  sources["Public sources<br/>FDA, EMA, MHRA, PubMed,<br/>Europe PMC, ClinicalTrials.gov, NCI"] --> code1["Code<br/>filter, dedupe,<br/>retraction and trial checks"]
  code1 --> gemini["Gemini<br/>triage and draft<br/>from public text only"]
  gemini --> code2["Code<br/>every number, unit, endpoint,<br/>comparison and survival claim<br/>checked against the source"]
  code2 --> editor["A person<br/>reads each draft beside<br/>its source; approves,<br/>edits or rejects"]
  editor --> publish["Code<br/>re-check everything,<br/>sign with Ed25519"]
  publish --> app["One static file,<br/>the same for every reader"]
```

1. Each night a Dart pipeline on GitHub Actions reads a reviewed list of public sources (16 reviewed, 12 enabled today, all in [`config/sources.json`](config/sources.json)).
2. Code drops animal-only and cell-line studies, press releases, errata, commentary, roundups and stale items, merges duplicates by DOI, NCT and PMID, and keeps the most authoritative version of each study.
3. Code asks Crossref about retractions and ClinicalTrials.gov about each trial's status. A retracted paper is dropped; a terminated, withdrawn or suspended trial is held back.
4. Gemini triages and drafts from the public source text alone, which is escaped and wrapped as untrusted data. The model fills fixed JSON fields; it cannot choose URLs, sources or actions.
5. Deterministic code checks the draft against the source, sentence by sentence (see the next section), and scores it. The model can lower a story's score but never raise it.
6. A second, cheaper model call lists the source passage behind each claim, and code confirms each quoted passage really is in the source.
7. The editor reads every draft beside its source in a private desk and approves, edits or rejects it. Nothing is published without that decision.
8. The publish job runs every check again, signs the edition with Ed25519 and deploys one static JSON file. The app verifies the signature before it shows anything.

The full method is in [docs/editorial-pipeline.md](docs/editorial-pipeline.md), and the reader-facing version is the [editorial standards](https://readchairside.com/editorial-standards) page.

## What the code refuses

Every rule below blocks a story until it is fixed. The [rules explained](wiki/Rules-explained.md) page runs worked examples through them. Each has passing and failing test cases, and a test fails if any rule lacks either. They all live in [`packages/chairside_rules`](packages/chairside_rules) and are described in plain words in [docs/editorial-rules.md](docs/editorial-rules.md).

| The draft... | Example the code refuses |
| --- | --- |
| uses a number the source does not have | "cut the risk by 40 percent" when the source never says 40 |
| moves a number to another endpoint | "overall survival was 11.2 months" when 11.2 months was progression-free survival |
| claims a survival benefit the source does not support | "people lived longer" from a non-significant, immature or subgroup result |
| gives a relative risk with no absolute measure | "a 28 percent lower risk of death" with no median survival or rates beside it |
| compares groups the source did not compare | "osimertinib versus gefitinib" when the trial compared osimertinib with placebo |
| reverses a superiority claim | "better than" where the source says the opposite |
| sounds more hopeful than a small gain allows | a progression-free gain under 3 months with a hazard ratio of 0.78 or higher has its hope score capped below the gate |
| uses hype or battle words | cure, miracle, breakthrough (clinical terms such as breakthrough pain are allowed), fighting, warrior, and seven more |
| breaks the form | exclamation marks, curly quotes, en or em dashes, or a headline over 24 words |

## Things you can check yourself

You do not have to take any of this on trust.

- **Verify an edition's signature** with OpenSSL and the public key in [`config/edition_keys.json`](config/edition_keys.json). The steps are in [docs/verify-an-edition.md](docs/verify-an-edition.md). The first public edition is not out yet; until it is, you can run the same steps on the signed sample edition in the tests.
- **Try the rules on your own sentence.** With Flutter or Dart installed, `dart run packages/chairside_rules/bin/check.dart --example` runs the worked examples below, and `--source source.txt "Your sentence."` checks any sentence against any source text. No API key, account or network is needed.
- **Read the rules and their tests** in [`packages/chairside_rules`](packages/chairside_rules), and run them with `dart test`.
- **Read every prompt** the pipeline sends, in [`tools/pipeline/prompts`](tools/pipeline/prompts), and the [spend limits](config/gemini_models.json) it enforces.
- **Check that the website runs no code in your browser.** `curl -sI https://readchairside.com` shows a Content Security Policy with `script-src 'none'`, and the tests in [`site/test`](site/test) fail if any page ever contains a script element.
- **Check the app's single request** once it ships. It fetches `https://readchairside.com/edition/v1/latest.json`, the same URL with no parameters for every reader. The repository check in [`tools/repo_check`](tools/repo_check) fails the build if an analytics, advertising or crash-reporting SDK is added.
- **Read the corrections log** at [readchairside.com/corrections](https://readchairside.com/corrections). Every correction and retraction is listed there with its date.

## Honest limits

- **One person edits it.** Chairside is run by one independent editor, who is not a doctor, nurse or pharmacist. The method is built around that fact: code checks what code can check, sources are linked so readers can check the rest, and every story points back to the care team.
- **AI writes the first drafts.** Gemini drafts every story from public text, and a person approves, edits or rejects each one. Readers are told this on the [editorial standards](https://readchairside.com/editorial-standards) page. See [docs/ai-use.md](docs/ai-use.md).
- **AI helped write the code.** Much of this repository was written with an AI coding assistant, as the commit history shows. Every change goes through the same CI, tests and checks, and the tests are here to read.
- **Code checks are not understanding.** The grounding checks catch numbers, endpoints and comparisons that do not match the source. They cannot tell whether a study was well designed, or whether a summary that matches the source still leaves out something important. That is the editor's job, and the reason every story links its source.
- **Narrow reach for now.** English only, and the app will be in the United States App Store only, for iPhone and iPad.
- **The app is not built yet.** The reader app (Phase 5) is specified in [docs/reader-app.md](docs/reader-app.md) and the design rules it must meet are already code in [`packages/chairside_model`](packages/chairside_model).

## What it costs to run

| Item | Cost | Notes |
| --- | --- | --- |
| Gemini API | About $4 to $13 a month, projected | Capped in code: scheduled jobs pause at $25 and everything stops at $30. Google enforces a $40 project cap on top. See [docs/costs.md](docs/costs.md). |
| Cloudflare Workers (website, edition, desk) | $0 | Static files on the free plan |
| Supabase (the private desk database) | $0 | Free plan |
| GitHub Actions | $0 | Standard runners are free for public repositories |
| Apple Developer Program | $99 a year | Needed to publish the app |

There is no advertising, sponsorship or paid tier. The editor pays these costs.

## Status

| Phase | What it delivers | Status |
| --- | --- | --- |
| 0. Groundwork | This repository, CI, fonts, Gemini client and spend guard, documentation | Done |
| 1. Website | readchairside.com as a zero-JavaScript static site | Done; live since 15 December 2026 |
| 2. Shared core | Edition format, editorial rules, palettes and tokens as Dart packages | Done |
| 3. Desk and pipeline | Supabase desk and nightly pipeline in shadow mode | Running; the gate needs 14 nightly runs |
| 4. The Editor and publishing | Private review desk, signed editions, weekly retraction sweep | Built; the gate needs 7 published editions |
| 5. iPhone and iPad app | The reader app on `cupertino_ui` | Not started |
| 6. App Store submission | Listing, screenshots, review notes, phased release | Listing drafted and checked; not submitted |
| 7. Operate | Daily editions and routine maintenance | Not started |

Each phase ends at a gate the owner can check without reading code. The gates and their evidence are in [docs/roadmap.md](docs/roadmap.md).

## How it fits together

```mermaid
flowchart LR
  sources["Public sources"] --> pipeline["Pipeline<br/>Dart CLI on GitHub Actions"]
  pipeline <--> gemini["Gemini API<br/>public text only,<br/>spend guard"]
  pipeline --> desk[("Editorial desk<br/>Supabase Postgres")]
  editor["The Editor<br/>private Flutter web,<br/>behind Cloudflare Access"] <--> desk
  desk --> publish["Publish job<br/>re-check, sign, deploy"]
  publish --> edition["readchairside.com/edition<br/>static signed file"]
  edition --> app["Chairside app<br/>iPhone and iPad"]
```

The reader app never talks to the database, to Gemini or to any account system. It fetches one signed file, verifies it on the device, and does all filtering and saving locally. See [docs/architecture.md](docs/architecture.md) and the [decision records](docs/README.md#decisions).

## Repository layout

```text
chairside/
  AGENTS.md                 Rules for every contributor, human or automated
  README.md                 This file
  analysis_options.yaml     Shared lint and analyzer settings
  pubspec.yaml              Dart pub workspace root
  apps/editor/              The Editor: the private review desk (Flutter web)
  assets/fonts/             Bundled fonts with checksums and licenses
  config/                   Gemini roles and limits, sources, signing keys, the App Store listing
  docs/                     Product, design, editorial and operations docs
  packages/
    chairside_gemini/       Gemini REST client, cost estimates, spend guard
    chairside_model/        Edition format v1, Ed25519 verification, palettes, tokens, app copy
    chairside_rules/        Every editorial rule, scoring, the gate, edition assembly
  tools/
    pipeline/               The nightly pipeline, the publish job and the retraction sweep
    repo_check/             Repository checks run in CI, and the wiki export
    site_a11y/              Accessibility checks and image rendering for the website
  site/                     readchairside.com: Jaspr pages, styles, web fonts, tests
  edge/                     Cloudflare Worker configs and response headers
  supabase/                 Desk database migrations and tests
  wiki/                     Source of the GitHub wiki
  .github/                  CI and deploy workflows, templates, Dependabot
```

Phase 5 adds `apps/reader`, the iPhone and iPad app. The full layout is in [docs/architecture.md](docs/architecture.md#repository-layout).

## Run it locally

You need Flutter 3.50.3 (which includes Dart 3.14.3), OpenSSL for the signature tests, PostgreSQL 15 or later for the desk database tests, and Node 20 or later for the website's accessibility checks. No Mac is needed before Phase 5, and no API key is needed to run the tests.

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
(cd apps/editor && flutter test)
bash supabase/tool/test.sh -- bash -c 'cd tools/pipeline && dart test test/postgres_desk_test.dart'
bash supabase/tool/test.sh -- bash -c 'cd tools/pipeline && dart test test/postgres_publish_test.dart'
dart run tools/repo_check/bin/repo_check.dart
```

To try the editorial rules on a sentence of your own, run `dart run packages/chairside_rules/bin/check.dart --help`.

The two database lines apply the desk migrations to throwaway local Postgres instances, run the database tests, and then exercise the pipeline's, publish job's and sweep's desk code under their own database roles. `bash supabase/tool/test.sh` alone runs only the database tests.

To build the website into `site/build/site` and run its accessibility checks:

```sh
dart run chairside_site:build
(cd tools/site_a11y && npm ci && npm run check)
```

To check that a Gemini API key, billing and the configured model work, with one call that costs a fraction of a cent:

```sh
GEMINI_API_KEY=... dart run chairside_gemini:gemini_smoke
```

Never paste a key into a file in this repository. See [docs/development.md](docs/development.md) for the full workflow, and the wiki page on [running it yourself](wiki/Run-it-yourself.md) if you want to adapt Chairside to another field.

## Documentation

Start with the [documentation index](docs/README.md), which groups every page by reader. A few to begin with:

- [FAQ](docs/faq.md): the hard questions, answered plainly.
- [Architecture](docs/architecture.md) and the [decision records](docs/README.md#decisions): what runs where, and why.
- [Editorial rules](docs/editorial-rules.md): every rule the code enforces.
- [Privacy and security](docs/privacy-and-security.md): the privacy model, trust boundaries and threat model.
- [AI use](docs/ai-use.md) and [costs](docs/costs.md): what the model does and does not do, and what it all costs.

The [wiki](wiki/Home.md) is a shorter tour of the same material.

## Contributing

Read [AGENTS.md](AGENTS.md) and [CONTRIBUTING.md](CONTRIBUTING.md) first. Every change keeps CI green, keeps the documentation current, and keeps the privacy, clinical and accessibility rules intact. Participation is covered by the [code of conduct](CODE_OF_CONDUCT.md). [SUPPORT.md](SUPPORT.md) says where questions go, and the [changelog](CHANGELOG.md) lists what has changed.

## Security

Report vulnerabilities as described in [SECURITY.md](SECURITY.md). Please do not open a public issue for a security problem.

## License

The code is released under the [MIT License](LICENSE). Bundled fonts keep their own licenses, listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The Chairside name and app icon are not covered by the code license.
