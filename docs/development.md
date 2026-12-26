# Development

Everything except the iOS app runs on Linux, macOS, and Windows with one installation. No key is needed for anything on this page unless it says so.

## Get started

Install [Flutter 3.50.4](https://docs.flutter.dev/get-started), which brings Dart 3.14. Then:

```sh
git clone https://github.com/radiofreelove/chairside.git
cd chairside
git config core.hooksPath .githooks
flutter pub get
dart run chairside_engine check-sentence --example
```

`git config core.hooksPath .githooks` turns on the local Git hooks in `.githooks/` once per clone. The last command checks invented sentences against an invented study and explains every refusal. It uses no network.

Flutter is needed even for the pipeline, because the design twin belongs to the same workspace.

## Commands

| Command | What it does |
| --- | --- |
| `dart test` | Tests the core, the engine, and the website, in about half a minute |
| `dart run chairside_engine codegen` | Writes everything that is [generated](design-token-pipeline.md) |
| `dart run chairside_engine check` | Runs [ten checks](#the-ten-checks) on the repository. Add names to run only some. |
| `dart run chairside_engine check-sentence --sentence "..." --source-text "..."` | Checks one sentence against a source |
| `dart run chairside_site` | Builds the website into `build/site` |
| `flutter test`, inside `apps/chairside_flutter` | Tests every screen of the [design twin](../apps/chairside_flutter/README.md) |
| `tool/api_docs.sh` | Builds the API documentation and fails on any warning |

These need keys, and they work on live services:

| Command | What it does |
| --- | --- |
| `dart run chairside_engine smoke` | One tiny call to each service, for less than half a cent |
| `dart run chairside_engine run --shadow` | A rehearsal that publishes nothing |
| `dart run chairside_engine run --live` | Publishes an edition |
| `dart run chairside_engine sweep` | Looks for retractions and takes stories down |
| `dart run chairside_engine override` | [Corrects or retracts](human-exceptions.md#correcting-or-retracting-a-story) a story |
| `dart run chairside_engine spend-report` | Adds up a month |
| `dart run chairside_engine review-packet --out FOLDER` | Writes rehearsed stories into one private file for the review. It refuses folders inside the repository. |
| `dart run chairside_engine deploy-site` | [Publishes the website](website.md#publishing) |

`dart run chairside_engine help COMMAND` lists every option. A command ends with 0 when all is well, 1 when something failed or a sentence was refused, and 64 when it was called the wrong way.

## Before you push

Run `git config core.hooksPath .githooks` once per clone to run `.githooks/pre-commit` (format and codegen checks) on every commit and `.githooks/pre-push` (analysis, tests, and repository checks) before every push. You can also run all five commands directly:

```sh
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
dart run chairside_engine codegen --check
dart run chairside_engine check
```

If you changed a screen, also run `flutter test` in `apps/chairside_flutter`. If you changed a public comment in Dart, run `tool/api_docs.sh`. If you changed a shell script, a Git hook, or a workflow, run `git ls-files -z '*.sh' '.githooks/*' | xargs -0 shellcheck --severity=style` and `actionlint`.

## How tests are written

- A bug gets a failing test first, then the fix.
- Every editorial rule has at least one sentence that passes and one that fails. [`rule_coverage_test.dart`](../packages/chairside_core/test/rule_coverage_test.dart) counts them.
- No test reaches the network. Fake services in [`test/support`](../packages/chairside_engine/test/support) answer like the real ones, and the database tests run real SQL on SQLite.
- Tests never call a model. The answers of models are written by hand, good ones and bad ones.

## The ten checks

`dart run chairside_engine check` looks at the repository as a whole:

| Check | It fails when |
| --- | --- |
| `docs_index_coverage` | a page in `docs/` is not linked from the [index](README.md) |
| `wiki_structure_and_sidebar` | a wiki page is missing from the sidebar or has a name that the wiki cannot use |
| `markdown_link_and_anchor_integrity` | a link leads to a file, a heading, or a line that does not exist |
| `wiki_examples_live_test` | an example in [Rules explained](../wiki/Rules-explained.md) does not get the answer that the page promises |
| `house_style_docs` | text breaks the [house style](../CONTRIBUTING.md#writing) |
| `design_token_and_swift_codegen_parity` | a generated file is not up to date |
| `config_and_doc_parity` | a document names an old rule, source, model, color, word, or limit, or a cap is above what the code allows |
| `zero_banned_vendors_and_secrets` | a tracker, a script on the website, a key, or a Gemini call with storage appears |
| `workflow_sha_pinning_and_permissions` | an action is not pinned to a commit, a workflow has more rights than it needs, or a workflow or composite action script interpolates untrusted values or `inputs.*` directly instead of through `env` |
| `fonts_and_notices_integrity` | a font or a package is not in the [notices](../THIRD_PARTY_NOTICES.md), or a file does not match its hash |

## Workflows

| Workflow | When | What |
| --- | --- | --- |
| [`ci.yml`](../.github/workflows/ci.yml) | Every push and pull request | Everything above, plus `shellcheck` on shell scripts and `.githooks/*` hooks and `actionlint` on all `.yml` and `.yaml` workflows, on Linux |
| [`ios-ci-release.yml`](../.github/workflows/ios-ci-release.yml) | Consolidated pull requests that change the app or the shared vectors, or by hand | Builds and uses the app on simulators |
| [`daily-edition.yml`](../.github/workflows/daily-edition.yml) | 10:17 UTC every day, or by hand with a mode | [The daily run](autonomous-pipeline.md) |
| [`spend-watchdog.yml`](../.github/workflows/spend-watchdog.yml) | 22:07 UTC every day | Looks at costs and schedules |
| [`retraction-sweep.yml`](../.github/workflows/retraction-sweep.yml) | Mondays at 09:23 UTC | Looks for retractions |
| [`editorial-override.yml`](../.github/workflows/editorial-override.yml) | By hand | Corrects or retracts a story |
| [`publish-corrections.yml`](../.github/workflows/publish-corrections.yml) | Called by the daily run, the sweep, and the override | Records the site SHA-256 manifest, attests build provenance, updates the corrections page, and offers a branch |
| [`site-deploy.yml`](../.github/workflows/site-deploy.yml) | By hand, or after a merge once it is switched on | Records the site SHA-256 manifest, attests build provenance, and publishes the website |
| [`wiki-sync.yml`](../.github/workflows/wiki-sync.yml) | Changes to `wiki/` on `main` | Copies the wiki to GitHub |

Workflows with secrets work only from `main`. The branch rules should ask for one check, **All checks**, which stands for every job of `ci.yml`. The iOS workflow runs only for some changes, so a rule that always asks for it would block all others.

The shared [`set-up-dart`](../.github/actions/set-up-dart/action.yml) action caches both the Flutter SDK and `~/.pub-cache` across runs through `subosito/flutter-action` built-in caching, keyed by the runner operating system, Flutter SDK version, and `pubspec.lock`.

The iOS workflow first builds the app and all test targets once in `parity` on one of GitHub's Macs, runs the parity tests and release inspection, and hands the packed test products to `screens`. On consolidated pull requests that change `ios/**`, `test_vectors/**`, or `.github/actions/generate-xcode-project/**`, `screens` runs on `iPhone SE (3rd generation)` (`320x568`) with the full accessibility audit, taking two Macs total. Raw `stitch/*` pull requests skip the macOS jobs until consolidated, and merges to `main` do not start a second macOS run. On manual `workflow_dispatch` runs, all four devices take turns on two Macs without recompiling and produce all three App Store screenshot sets before `release` can send a build to TestFlight. When no Mac is free for a quarter of an hour, GitHub cancels the job that waits, with the note "The job was not acquired by Runner" (seen on 2026-12-24). The code is not at fault then. Wait until the run has ended, and choose **Re-run failed jobs**. After a real failure, the step "Show every problem" lists all of them.

## Settings

Commands that need a service read these from the environment. On GitHub they come from the environments and variables of the repository.

| Name | Kind | Used for |
| --- | --- | --- |
| `CLOUDFLARE_ACCOUNT_ID` | Variable | Every call to Cloudflare |
| `CLOUDFLARE_D1_DATABASE_ID` | Variable | The database |
| `CLOUDFLARE_API_TOKEN` | Secret | Publishing, the database, the auditors |
| `GEMINI_API_KEY` | Secret | Gemini |
| `EDITION_SIGNING_KEY` | Secret | Signing editions |
| `AUTOPUBLISH_ENABLED` | Variable | Only `true` lets scheduled runs publish |
| `GEMINI_DAILY_HARD_CAP_MICRO_USD`, `GEMINI_MONTHLY_HARD_CAP_MICRO_USD`, `GEMINI_MONTHLY_WARN_MICRO_USD` | Variables | Lower the [spending caps](spending-caps.md) |
| `SITE_AUTODEPLOY_ENABLED` | Variable | Only `true` publishes the website after a merge |

Keep keys out of shell history and files. A leading space hides a command from history in many shells, and a password manager with a command line can hand over a key without writing it down.

## The wiki

The pages in [`wiki/`](../wiki) are the source of the [GitHub wiki](https://github.com/radiofreelove/chairside/wiki). Edit them in a pull request, never on GitHub. After a merge, `wiki-sync.yml` turns the links into full addresses and publishes them.

Examples in [Rules explained](../wiki/Rules-explained.md) are run by a check, so an example that stops being true fails the build.

## Adding things

**A rule.** Add it to `RuleId`, write one sentence that passes and one that fails, then the code. Describe it in [Editorial rules](editorial-rules.md) and, if readers should know, in the wiki.

**A source.** Add it to `config/sources.json` with its terms, its credit line, and the day you read them. Write a test with a saved answer of that source. Describe it in [Autonomous pipeline](autonomous-pipeline.md).

**A dependency.** First see whether 30 lines of your own would do. If not, add it to [the notices](../THIRD_PARTY_NOTICES.md) with its license. The iOS app takes none.
