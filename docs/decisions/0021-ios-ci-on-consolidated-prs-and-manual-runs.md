# Run macOS iOS checks on consolidated pull requests and manual runs only

- Status: accepted
- Date: 2026-12-26

## Context

After [ADR-0019](0019-ios-single-build-and-split-pr-matrix.md) cut pull request runs from five `macos-26` runners to two, pushes to `main` and waves of raw `stitch/*` pull requests still triggered repeated hosted macOS runner queue drops.

- On `main`, runs `51763338170` (`0d72e2d`), `51851337830` (`c49e458`), and `51906442824` (`14781b2`, checked 2026-12-26) failed after GitHub cancelled a queued `macos-26` job with zero executed steps and the annotation `"The job was not acquired by Runner of type hosted even after multiple attempts"` after waiting 15 minutes. In run `51906442824`, the exact same code had already passed `CI` and `iOS` on pull request `#150` (`804c095`).
- On raw `stitch/*` pull requests, runs `51855707405`, `51855745938`, `51856087775`, `51856993190`, and `51857424837` (checked 2026-12-26) hit the same 15-minute `macos-26` queue drop before the pull requests were consolidated.
- Workflow YAML files are already linted and verified on Linux by `ci.yml` via `actionlint` and `workflows_test.dart`, so editing `ios-ci-release.yml` alone does not need a `macos-26` run.

Each false failure sent a "Run failed: iOS" notification even though no release build is ready yet and no Swift code had failed.

## Decision

1. Remove the `push` trigger from [`ios-ci-release.yml`](../../.github/workflows/ios-ci-release.yml) so merges to `main` and branch pushes never start a duplicate `macos-26` run.
2. Remove `.github/workflows/ios-ci-release.yml` from `pull_request.paths`, keeping `ios/**`, `test_vectors/**`, and `.github/actions/generate-xcode-project/**`.
3. Guard `generated`, `parity`, and `screens` with `if: "!startsWith(github.head_ref, 'stitch/')"` so raw `stitch/*` pull requests skip the iOS jobs immediately without acquiring `macos-26` runners.
4. Keep the four-device simulator matrix and App Store screenshots on manual `workflow_dispatch` runs (checked with `EVENT_NAME = "workflow_dispatch"`), and keep the `release` job gated on `[generated, parity, screens]` on `main` when a build number is supplied.

## Consequences

- Merging a consolidated pull request that already passed `iOS` no longer triggers a second five-Mac run on `main` or sends false queue-timeout failure emails.
- Waves of raw `stitch/*` pull requests no longer compete for hosted `macos-26` runners before consolidation, while Linux `CI` and the Flutter design twin still check every pull request.
- Workflow-only pull requests touching `ios-ci-release.yml` run Linux `CI` (`actionlint` and `workflows_test.dart`) without queuing Macs.
- Before any TestFlight upload, a manual `workflow_dispatch` run on `main` still tests all four simulators and builds all three App Store screenshot sizes.

## Alternatives considered

- **Make `ios-ci-release.yml` manual only.** That would skip real Swift compilation and `iPhone SE (3rd generation)` verification on consolidated pull requests that change `ios/**` or `test_vectors/**`.
- **Keep `main` push runs and trim pull request runs to unit tests only.** Merging would still queue five Macs and send the same false failure emails on `main` whenever GitHub drops a hosted runner.
- **Ignore GitHub failure emails.** That would hide genuine failures in `CI`, `Website`, `Wiki`, and consolidated `iOS` pull requests.
