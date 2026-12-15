# 0001: One Dart pub workspace for everything

- Status: accepted
- Date: 2026-12-15

## Context

Chairside has an iPhone and iPad app, a private web desk, a nightly pipeline, a static website and shared rules. The rules (tags, limits, banned words, scoring, the edition format) must be identical everywhere they run: in the pipeline when drafting, in the desk while the editor types, in the publish job, and in the app when it reads an edition.

## Decision

Everything lives in one repository as a Dart pub workspace. Shared logic sits in `packages/` and is imported by the apps and tools. One `dart pub get` resolves the whole tree with a single lock file, and one `analysis_options.yaml` applies everywhere.

## Consequences

- A rule is written once and tested once.
- Dependency upgrades happen together; a package that needs a different version of a shared dependency must be resolved, not forked.
- CI runs every package's tests on every change, which stays fast while the repository is small.

## Alternatives considered

- Separate repositories per component: rules would drift between copies.
- Separate languages per component (for example a scripting language for the pipeline): two implementations of every rule.
