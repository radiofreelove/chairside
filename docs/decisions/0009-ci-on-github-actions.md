# 0009: CI on GitHub Actions, iOS builds on macOS runners

- Status: accepted
- Date: 2026-12-15

## Context

The project has no dedicated Mac. iPhone builds need macOS and Xcode 26. Everything should cost nothing or close to it.

## Decision

- Run formatting, analysis, tests and repository checks on GitHub Actions Ubuntu runners for every push and pull request.
- Run the pipeline, sweep and publish jobs on GitHub Actions on a schedule or on request.
- Build, sign and upload the iOS app on GitHub-hosted macOS runners using an App Store Connect API key (Phase 5). Xcode Cloud, which includes 25 compute hours a month with the Developer Program, is the fallback.
- Pin every action by commit SHA and keep workflow permissions read-only by default.

## Consequences

- While the repository is private, Actions minutes come from the Free plan's 2,000 a month, and macOS minutes cost more than Linux minutes (rate unverified); standard runners are free for public repositories. The owner decides on visibility.
- Signing material lives only in GitHub secrets.

## Alternatives considered

- Xcode Cloud for everything: free hours, but it cannot run the Dart pipeline or the website build.
- A paid CI service: unnecessary cost.
