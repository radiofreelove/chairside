# Development

## Toolchain

| Tool | Version | Notes |
| --- | --- | --- |
| Flutter | 3.50.3 (stable) | Includes Dart 3.14.3. Pinned in CI |
| Dart | 3.14.3 | SDK constraint `^3.14.0` in every pubspec |
| Xcode | 26.x | Phase 5 and later, for iOS builds; required for App Store uploads |
| Supabase CLI | Latest | Phase 3 and later, for local database tests |

Phase 0 needs only Flutter (or the Dart SDK alone). No Mac is needed until Phase 5, and even then CI builds on GitHub's macOS runners.

Turn off tool analytics once per machine if you prefer: `flutter config --no-analytics` and `dart --disable-analytics`.

## First run

```sh
git clone https://github.com/radiofreelove/chairside.git
cd chairside
dart pub get
```

The root `pubspec.yaml` is a [pub workspace](https://dart.dev/tools/pub/workspaces): one `dart pub get` at the root resolves every package together, and there is one `pubspec.lock`.

## Everyday commands

Run from the repository root unless noted.

| Task | Command |
| --- | --- |
| Get packages | `dart pub get` |
| Format | `dart format .` |
| Check formatting | `dart format --output=none --set-exit-if-changed .` |
| Analyze | `dart analyze --fatal-infos` |
| Test the Gemini package | `cd packages/chairside_gemini && dart test` |
| Test the shared model | `cd packages/chairside_model && dart test` (the signature tests need `openssl`, which CI has) |
| Test the editorial rules | `cd packages/chairside_rules && dart test` (add `-p chrome` to run them compiled to JavaScript, as the Editor does) |
| Try the rules on one sentence | `dart run packages/chairside_rules/bin/check.dart --source source.txt "Your sentence."` (`--example` runs the wiki's worked examples, `--help` lists the options) |
| Test the Editor | `cd apps/editor && flutter test` (`dart test` cannot run Flutter tests) |
| Run the Editor locally | see [apps/editor/README.md](../apps/editor/README.md#running-it-locally) |
| Build the Editor as the deploy does | `cd apps/editor && flutter build web --release --no-web-resources-cdn --csp --no-source-maps --web-content-hash --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...`, then `cp ../../edge/editor/_headers build/web/ && bash tool/check_build.sh build/web` |
| Remake the signed golden edition | `cd packages/chairside_model && dart run tool/make_signed_golden.dart` (needs `openssl`; makes a throwaway key and deletes it) |
| Test the pipeline | `cd tools/pipeline && dart test` (all network calls are faked; nothing is fetched) |
| Test the repository checks | `cd tools/repo_check && dart test` |
| Test the website | `cd site && dart test` |
| Test the desk database | `bash supabase/tool/test.sh` (needs PostgreSQL 15 or later server binaries; CI has them) |
| Test the pipeline's desk code against that database | `bash supabase/tool/test.sh -- bash -c 'cd tools/pipeline && dart test test/postgres_desk_test.dart'` |
| Test the publish job's and sweep's desk code | `bash supabase/tool/test.sh -- bash -c 'cd tools/pipeline && dart test test/postgres_publish_test.dart'` (on a fresh database) |
| Build the website | `dart run chairside_site:build` (output in `site/build/site`) |
| Website accessibility checks | `cd tools/site_a11y && npm ci && npm run check` (after a build; Node 20 or later) |
| Serve the build locally with production headers | `cd edge && npm ci && npx wrangler dev --config wrangler.jsonc --local` |
| Check a deployed copy | `bash site/tool/check_live.sh https://readchairside.com` (or the preview hostname) |
| Remake the web font subsets | `bash site/tool/make_web_fonts.sh` (needs `pip install 'fonttools[woff]==4.69.1'`) |
| Run the repository checks | `dart run tools/repo_check/bin/repo_check.dart` |
| List the repository checks | `dart run tools/repo_check/bin/repo_check.dart --list` |
| Gemini smoke test | `GEMINI_API_KEY=... dart run chairside_gemini:gemini_smoke` |

## Workspace members

| Package | Path | Purpose |
| --- | --- | --- |
| `chairside_gemini` | `packages/chairside_gemini` | Gemini REST client, cost estimates, spend guard, smoke test |
| `chairside_model` | `packages/chairside_model` | Edition format v1 with JSON Schemas and golden files, vocabularies, palettes, layout tokens, app copy |
| `chairside_rules` | `packages/chairside_rules` | Every editorial rule as code: prefilter, freshness, dedupe, limits, language, grounding, scoring, gate, edition assembly |
| `repo_check` | `tools/repo_check` | Repository checks run in CI |
| `chairside_site` | `site` | Website pages, build and tests |
| `chairside_editor` | `apps/editor` | The Editor: Flutter web desk, its tests and build checks |
| `chairside_fonts` | `assets/fonts` | The bundled fonts as a Flutter package, so web and app builds ship them |
| `chairside_pipeline` | `tools/pipeline` | The nightly pipeline, the publish job and the sweep |

Every package's `test` dependency is `^1.32.0`, not newer: `flutter_test` pins `test_api`, and a newer `test` needs a newer `test_api` than Flutter 3.50.3 allows. Raise it with the next Flutter upgrade.

Two small Node packages hold test and deploy tools only, pinned by lockfile: `tools/site_a11y` (axe-core and Playwright) and `edge` (Wrangler). Nothing from them ships to readers.

To add a package: create it under `packages/`, `apps/` or `tools/`, give its pubspec `resolution: workspace` and `publish_to: none`, add its path to the `workspace:` list in the root `pubspec.yaml`, add a test step to `.github/workflows/ci.yml`, and document it here and in [architecture.md](architecture.md).

## Analyzer and lints

`analysis_options.yaml` at the root applies to every package: the recommended lints, strict casts, strict inference and strict raw types, plus rules such as `avoid_dynamic_calls`, `unawaited_futures`, `close_sinks`, `avoid_print`, `prefer_single_quotes` and `require_trailing_commas`. CI treats infos as failures.

## Repository checks

`tools/repo_check` enforces rules a linter cannot:

| Check | Enforces |
| --- | --- |
| `required_files` | Core files such as README, AGENTS.md, LICENSE and the docs index exist |
| `fonts` | Every font file is listed in `assets/fonts/fonts.json` with a matching SHA-256 and an allowed license |
| `markdown_links` | Relative Markdown links resolve and stay inside the repository |
| `docs_index` | Every page under `docs/` is linked from `docs/README.md` |
| `house_style` | No en or em dashes, curly quotes or emoji; Chairside is described as itself |
| `secrets` | No API keys, tokens, private keys, signing files or `.env` files |
| `platform_scope` | No Android, desktop or Firebase project files |
| `tracking_sdks` | No analytics, crash, ads or Firebase packages; no AI client in the reader app |
| `wiki` | `wiki/` holds only well-named pages in one folder, with a home page, sidebar and footer, and every page is linked from the sidebar |
| `dependency_rules` | `chairside_model` has no dependencies, `chairside_rules` depends only on `chairside_model`, the fonts package only on Flutter, and neither the reader app nor the Editor on `chairside_gemini` |

In GitHub Actions, findings appear as annotations on the changed lines. Tests that need a forbidden string build it at runtime (for example by joining two string literals) so the test file itself passes.

## CI

| Workflow | Trigger | What it does |
| --- | --- | --- |
| `ci.yml` | Push to `main`, pull requests, manual | Format, analyze, test every package (the rules also in Chrome), run repository checks; test the Editor and build it with a placeholder desk; apply the desk migrations to a throwaway Postgres and run the database tests and the pipeline's and publish job's desk tests; build and check the website |
| `gemini-smoke.yml` | Manual only | One Gemini call to prove the key, billing and model work |
| `site-deploy.yml` | Manual only | Build, check and deploy readchairside.com (see [website.md](website.md)) |
| `nightly.yml` | 08:17 UTC daily, follow-ups at 11:47, 15:47 and 19:47 UTC, and manual | The pipeline (see [editorial-pipeline.md](editorial-pipeline.md#schedule)); skips cleanly until its secrets exist |
| `publish.yml` | 14:07, 17:07, 20:07 and 23:07 UTC, and manual | The publish job (see [editor-desk.md](editor-desk.md#publish-job)); skips cleanly until its secrets exist |
| `sweep.yml` | Mondays 09:23 UTC, and manual | The retraction sweep; skips cleanly until `DESK_DATABASE_URL` exists |
| `wiki-sync.yml` | Changes to `wiki/` on `main`, and manual | Export `wiki/` and push it to the GitHub wiki (see [The wiki](#the-wiki)); skips while the repository is private |
| `editor-deploy.yml` | Manual only | Test, build, check and deploy the Editor, then check that only Cloudflare Access answers (see [apps/editor/README.md](../apps/editor/README.md#building-and-deploying)) |

Planned: `ios-release.yml` (Phase 5). See [decision 0009](decisions/0009-ci-on-github-actions.md).

Actions are pinned by full commit SHA with the version in a comment. Dependabot proposes updates weekly. Workflows use `permissions: contents: read` unless a job needs more, and checkout does not persist credentials.

## The wiki

The GitHub wiki is written in [`wiki/`](../wiki/Home.md) and changed through pull requests like any other file, so the link check, the house style check and review all apply. Pages link each other and the rest of the repository with ordinary relative links (`[Costs](Costs.md)`, `[FAQ](../docs/faq.md)`), which work when browsing the folder on GitHub.

`tools/repo_check/bin/wiki_export.dart` checks the folder and writes the pages with those links made absolute, because GitHub's wiki documentation asks for full URLs in Markdown links: wiki pages become `https://github.com/radiofreelove/chairside/wiki/Page`, images their raw files, and other paths their pages on GitHub. Links inside code are left alone. To preview the output:

```sh
dart run tools/repo_check/bin/wiki_export.dart --out /tmp/wiki-pages
```

The "Wiki sync" workflow runs the export and pushes the result to the wiki's own git repository with the workflow's token, replacing whatever is there, so edits made in the wiki's web editor are overwritten by the next sync. Keep editing restricted to collaborators. The wiki's git repository exists only once the repository is public, Wikis is turned on and a first page has been created in the web interface (see [going-public.md](setup/going-public.md)). That the workflow token can push to the wiki is reported by users of community wiki actions, not stated in GitHub's documentation (unverified until the first run).

## Secrets for local work

Export keys in your shell for the session; never write them to a file in the repository. `.gitignore` excludes `.env` files and signing material, and `repo_check` catches key-shaped strings if one slips through.

## Testing conventions

- Tests never touch the real network. Use `package:http/testing.dart` `MockClient` for HTTP and temporary directories for files.
- Rules get at least one passing and one failing case each.
- Command-line tools expose a `run(arguments, environment, ...)` function returning the exit code, so tests can call them directly.

## Branches and commits

- `main` is always releasable and CI-green.
- Work on short-lived branches and open pull requests using the template.
- Commit subjects are short and imperative; bodies explain why. House style applies.
