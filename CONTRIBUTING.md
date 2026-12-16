# Contributing to Chairside

Thank you for helping. Chairside is read by people in a hard season of life, so the bar for accuracy, privacy and accessibility is high, and the rules in [AGENTS.md](AGENTS.md) apply to every change.

## Before you start

1. Read [AGENTS.md](AGENTS.md).
2. Read the docs page for the area you are changing. [docs/README.md](docs/README.md) lists them all.
3. Install Flutter 3.50.3 (it includes Dart 3.14.3). See [docs/development.md](docs/development.md).

## Making a change

1. Branch from `main`.
2. Make the change with tests. A rule change needs both a passing and a failing test case. A bug fix starts with a failing test.
3. Update the documentation in the same change. If you make a significant design choice, add an architecture decision record under `docs/decisions/` using [the template](docs/decisions/0000-template.md) and link it from [docs/README.md](docs/README.md).
4. Run the checks:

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

   For a website change, also build the site and run the accessibility checks (needs Node 20 or later):

   ```sh
   dart run chairside_site:build
   (cd tools/site_a11y && npm ci && npm run check)
   ```

5. Open a pull request using the template. CI must be green before review.

## Documentation and the wiki

The docs in [`docs/`](docs/README.md) are the reference, and every page must be linked from the index. The GitHub wiki is written in [`wiki/`](wiki/Home.md) as a shorter tour and published by a workflow, so edit it here, not in the wiki's web editor. Both are checked for broken links and house style in CI.

## Commit messages

Use a short imperative subject line (for example "Add spend guard tests"), a blank line, then a body that explains why. Follow the house style: straight quotes, no en or em dashes, no emoji.

## What we will not accept

- Analytics, crash reporting, advertising, attribution or any other code that sends reader data anywhere.
- Android, desktop or Firebase project files.
- Fonts fetched at runtime, or font files not listed in `assets/fonts/fonts.json`.
- Secrets, signing material, drafts or unpublished stories in git.
- Copy that gives medical advice, promises outcomes, or uses the banned hype words in [docs/editorial-rules.md](docs/editorial-rules.md).

## Reporting problems

- Bugs and tasks: open an issue using a template.
- A sentence the editorial checks get wrong: open a rule gap issue with the sentence and its source text.
- Security problems: follow [SECURITY.md](SECURITY.md), not a public issue.
- A factual error in a published story: email editorial@readchairside.com.
- Anything else: see [SUPPORT.md](SUPPORT.md). Everyone taking part follows the [code of conduct](CODE_OF_CONDUCT.md).
