# AGENTS.md

Rules for every contributor to this repository, human or automated. Read this file before changing anything. When a rule here conflicts with convenience, the rule wins. When a change needs a rule to bend, stop and ask the owner instead.

## 1. What Chairside is

Chairside publishes a daily edition of at most six plain-language cancer research stories for patients and caregivers, as a website (`https://readchairside.com`) and an iPhone and iPad app (bundle ID `com.readchairside.app`, United States App Store only). The editorial contact is `editorial@readchairside.com`. These three identifiers are canonical; do not introduce other domains, bundle IDs or addresses.

Write about Chairside as itself. Documentation, code comments, commit messages and user-facing copy describe what Chairside is and does, with no comparisons to earlier versions, other codebases or other technology stacks.

## 2. Architecture boundaries

- **One Dart pub workspace.** Every Dart package, app and tool is a member of the root `pubspec.yaml` workspace and shares `analysis_options.yaml`.
- **iPhone and iPad only.** No Android, Windows, Linux, macOS or Fuchsia folders, no Gradle or Kotlin files, and no Firebase configuration. `tools/repo_check` enforces this.
- **Reader app (`apps/reader`, Phase 5).** Flutter on the `cupertino_ui` package. Dependencies are limited to Flutter-team packages (`cupertino_ui`, `http`, `cupertino_http`, `shared_preferences`, `path_provider`) plus in-repo packages. Speech, sharing, printing and signature verification go through a small Swift bridge in the app using Apple frameworks only. Adding any other dependency needs an architecture decision record.
- **Website (`site`, Phase 1).** Jaspr static generation. Public pages ship zero JavaScript and a `script-src 'none'` content security policy.
- **Editorial desk (`supabase`, `apps/editor`, Phases 3 and 4).** Supabase Postgres with row-level security and no anonymous access. The Editor is Flutter web behind Cloudflare Access plus an email sign-in link and TOTP.
- **Pipeline (`tools/pipeline`, Phase 3).** A Dart command-line program run by GitHub Actions. It is the only component that calls Gemini.
- **Shared core (`packages/chairside_model`, `packages/chairside_rules`, Phase 2).** The single source of truth for the edition format, enums, editorial rules, palettes and layout tokens. Nothing else may redefine them.

## 3. Privacy invariants

1. The reader app makes exactly one kind of network request: an anonymous, cookieless `GET https://readchairside.com/edition/v1/latest.json` with no query string, no custom headers and no identifiers. It never sends filter choices, saved stories, notes, nods, device data or anything else.
2. All filtering, saving, notes and settings stay on the device. The edition cache lives in the app's Caches directory, which iCloud Backup excludes.
3. No analytics, crash reporting, advertising, attribution, push messaging, remote configuration or Firebase code anywhere. `tools/repo_check` rejects known packages; review must reject the rest.
4. The App Store privacy label is "Data Not Collected". Any change that would make that label untrue is out of scope.
5. Release builds fail closed: if the edition cannot be fetched or its signature does not verify, the app shows the last verified edition with its date, or an honest offline state. Sample or fixture data never ships in a release build.
6. Reader data never reaches any AI service. The reader app does not depend on `chairside_gemini` or any AI client.

## 4. Clinical and editorial invariants

The full specification is [docs/editorial-rules.md](docs/editorial-rules.md). In summary:

1. A human editor approves every story. Nothing publishes automatically.
2. Every story has an `https` primary source URL taken verbatim from the source record.
3. Code checks run before review, while the editor types, and again at publish: the 13 cancer tags and other fixed enums, the 12 banned hype stems with their clinical exceptions, no exclamation marks, en or em dashes or curly quotes, field word and sentence limits, numeric and endpoint grounding, comparator checks, survival-claim verification, the surrogate-endpoint hope cap, and the scoring gate.
4. Model scores never raise a code score: each subscore is `min(code, model)`.
5. An edition holds at most 6 stories, with 2 slots held for supportive care as defined in the rules.
6. Only public-domain, open-access and abstract text is sent to a model. Stored source text that is not public domain is purged 14 days after the editorial decision.
7. Terminated and withdrawn trials are quarantined. Retractions found by the weekly sweep go to the editor to confirm; they are never silently ignored.

## 5. Design and accessibility invariants

The full specification is [docs/design-system.md](docs/design-system.md) and [docs/accessibility.md](docs/accessibility.md).

1. Four warm palettes (Warm Dark, Warm Paper and their high-contrast pairs). No `#FFFFFF`. No hospital blue: in every color, blue never exceeds the larger of red and green by more than 0.08 (on a 0 to 1 scale).
2. Contrast: primary text at least 7:1 on canvas, card and well; secondary text at least 6.5:1 on canvas; control borders at least 3:1 on all three surfaces, in all four palettes.
3. Fonts are bundled from `assets/fonts` and listed with checksums in `assets/fonts/fonts.json`. No font is ever fetched at runtime.
4. Nothing tappable in the top 25 percent of the screen. Action pills at least 52 pt tall. Thumb bar 72 pt tall with targets of at least 56 pt, switchable between left and right hands. Content no wider than 680 pt.
5. Text scales to 3.1 times (iOS Dynamic Type times the in-app comfort scale of 1.0, 1.2 or 1.4) with zero clipping or overflow on a 320 by 568 pt screen.
6. Full VoiceOver semantics, Reduce Motion respected everywhere, Increase Contrast switches to the high-contrast palettes.
7. A reading session ends after at most 6 stories on the resting card: "You're all caught up for today. Rest easy."

## 6. Gemini and money

1. All Gemini calls go through `packages/chairside_gemini`, and every call is checked by `SpendGuard` first: scheduled work pauses at $25 for the month, every call stops at $30, and the Google-side project cap is $40.
2. Model IDs and prices live only in `config/gemini_models.json`. Prices there were verified on Google's pricing page on 15 December 2026 (`"verified": true`); recheck them whenever a model changes.
3. API keys come from environment variables or GitHub secrets. They never appear in code, config, logs, URLs or test fixtures. The client sends the key in the `x-goog-api-key` header and redacts it from errors.
4. Never create paid resources, start subscriptions, raise a spend cap or change billing. Those are owner decisions.

## 7. Documentation duty

Documentation is part of every change, not a follow-up.

- Update the relevant page in `docs/` in the same change as the code. If no page fits, add one and link it from [docs/README.md](docs/README.md) (CI fails otherwise).
- Record significant choices as an architecture decision record in `docs/decisions/`, using [the template](docs/decisions/0000-template.md).
- Keep [docs/roadmap.md](docs/roadmap.md) current: phase status and gate evidence.
- Mark anything taken from a secondary source as unverified until it has been checked against the primary source.

## 8. House style

Applies to documentation, code comments, commit messages and user-facing copy:

- Plain, literal sentences in active voice. Sentence-case headings.
- Straight quotes only. No en or em dashes: use a comma, colon, parentheses or a new sentence. No emoji.
- Write numbers as plain text.
- `tools/repo_check` enforces the character rules; reviewers enforce the rest.

## 9. Code rules

- Dart: `dart format` clean, `dart analyze --fatal-infos` clean under the shared `analysis_options.yaml` (strict casts, inference and raw types). No `print` in library code; command-line tools write to `stdout` and `stderr` explicitly.
- No `dynamic` calls, no ignored futures, close what you open.
- Money is integer micro-dollars, never floating-point dollars.
- Every rule gets passing and failing tests. Bug fixes start with a failing test.
- Tests never call real network services. Use `package:http/testing.dart` and temporary directories.
- Never commit secrets, signing material, drafts, unpublished stories or reader data. Drafts live in the desk database, never in git.
- Pin GitHub Actions by full commit SHA with the version in a comment.

## 10. Verification before every push

Run these from the repository root and make sure all pass:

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

When you change the website (`site/` or `edge/`), also build it and run the accessibility checks (Node 20 or later):

```sh
dart run chairside_site:build
(cd tools/site_a11y && npm ci && npm run check)
```

When a new package with tests is added, add its test step to this list, to [CONTRIBUTING.md](CONTRIBUTING.md) and to `.github/workflows/ci.yml` in the same change.

## 11. Actions that need the owner

Ask before any of these, and show exactly what will happen and what it costs:

- Anything that costs money, changes billing or raises a limit.
- Creating, deleting or reconfiguring cloud resources (Cloudflare, Supabase, Google Cloud, Apple).
- Changing DNS, the live website or the published edition.
- Submitting to App Review or releasing a build.
- Making the repository public or changing its license.
