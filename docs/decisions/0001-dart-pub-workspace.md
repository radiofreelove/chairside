# One Dart workspace for everything that is not Swift

- Status: accepted
- Date: 2026-12-23

## Context

The same facts are needed in five places: the pipeline, the website, the design twin, the iOS app, and the documents. Word limits, colors, topics, texts, and the rules for signatures have to be equal in all of them. Copies drift apart.

## Decision

All code except the iOS app lives in one Dart 3.14 pub workspace with four members and one [`pubspec.lock`](../../pubspec.lock):

| Member | What it is |
| --- | --- |
| [`packages/chairside_core`](../../packages/chairside_core) | The shared facts: format, signature check, rules, budget math, reader logic, colors, texts |
| [`packages/chairside_engine`](../../packages/chairside_engine) | The daily pipeline, the deployer, and the tools |
| [`apps/chairside_site`](../../apps/chairside_site) | The website, built with Jaspr |
| [`apps/chairside_flutter`](../../apps/chairside_flutter) | The design twin and test harness |

`chairside_core` is pure Dart. It reads no files, opens no connections, and depends on none of the others.

What Swift, CSS, and Flutter need is generated from the core and committed. CI compares every generated file byte by byte.

## Consequences

- A limit changes in one place, and every part follows or fails its tests.
- One lock file means one set of versions to review.
- The Flutter SDK is needed even to run the pipeline, because the design twin is part of the workspace. It adds about a minute to each run on GitHub.
- The engine runs with `dart run`. It could be compiled to a native program, but compiling takes longer than it saves for one command a day.

## Alternatives considered

- **Separate repositories.** Each part would need releases and version numbers of the shared part. That is a lot of ceremony for one maintainer.
- **TypeScript for the pipeline and the website.** It works well, but it brings Node.js, a large tree of packages, and a second language for the rules.
- **Swift everywhere.** The reader logic would then need no copy in the app. The website generator and the tests of every screen on Linux would have to be built from scratch.
