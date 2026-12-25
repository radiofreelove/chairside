# Build iOS test products once and split pull request simulators from main

- Status: accepted
- Date: 2026-12-25

## Context

In the 30 runs of [`ios-ci-release.yml`](../../.github/workflows/ios-ci-release.yml) observed through 2026-12-24, only 1 of 19 completed non-cancelled runs passed. Each run requested five `macos-26` runners (`parity` plus four `screens` matrix jobs) and compiled the Xcode targets four separate times.

In the one passing run (`51563780751`, checked 2026-12-24), the four `screens` jobs spent 26 minutes and 6 seconds in identical `build-for-testing` steps (364s, 559s, 253s, and 390s) before starting the UI suites. Other runs (`51731988934`, `51660573733`, `51657384730`, and `51618508728`, checked 2026-12-24) failed when GitHub cancelled a queued `macos-26` job after waiting 15 minutes for a hosted runner, including `51618508728` failing on the fourth matrix job after 2 hours and 24 minutes of passing work.

As documented in [ADR-0015](0015-targeted-ios-accessibility-audit-matrix.md), the Linux Flutter design twin checks all seven screen sizes and seven text sizes on every pull request in two minutes, and `ChairsideCoreParityTests` checks contrast math, Dynamic Type room, and VoiceOver reading order in `parity`.

## Decision

Compile the `Chairside` scheme once in `parity` with `xcodebuild build-for-testing` into `ios/DerivedData`, which builds `Chairside`, `ChairsideCoreParityTests`, and `ChairsideUITests` together as configured in [`ios/project.yml`](../../ios/project.yml). Both `parity` and `release` generate the Xcode project through the local [`generate-xcode-project`](../../.github/actions/generate-xcode-project/action.yml) composite action, which installs a pinned, SHA-256-verified XcodeGen release via [`ios/install_xcodegen.sh`](../../ios/install_xcodegen.sh). Run `ChairsideCoreParityTests` with `xcodebuild test-without-building` using the generated `.xctestrun` file, keep `xcodebuild archive` and `ios/check_release.sh` unchanged, and pack `ios/DerivedData/Build/Products` into a single tar archive (`ios-test-products.tar`) uploaded with 1-day retention so execute bits and bundle symlinks stay intact.

Compute the `screens` device matrix from a `parity` job output. On `pull_request` and `claude/**` pushes, run one simulator (`iPhone SE (3rd generation)` at `320x568` with `audit: "yes"`), reducing pull request `macos-26` runner acquisitions from five to two. On `push` to `main` and `workflow_dispatch`, emit all four devices (`iPhone SE (3rd generation)`, `iPad Pro 13-inch (M5)`, `iPhone 17`, and `iPhone 17 Pro Max`) with `max-parallel: 2` and `fail-fast: false`.

In `screens`, download and unpack `ios-test-products.tar` instead of installing `xcodegen` or compiling again, and run both the standard and careful UI passes with `xcodebuild test-without-building -xctestrun`. Keep `release` gated on `[generated, parity, screens]` so TestFlight builds on `main` still require all four devices and all three App Store screenshot sizes to pass.

## Consequences

- Pull request runs request two `macos-26` runners instead of five, reducing runner queue starvation and wait timeouts while still verifying parity tests, release binary inspection, UI journeys, and the full boundary accessibility audit on the smallest phone.
- Downstream `screens` jobs perform zero `xcodegen` installs and zero `xcodebuild build-for-testing` compilations on both pull requests and `main`.
- Every push to `main` and every manual `workflow_dispatch` release still verifies all four simulators and produces all three App Store screenshot sets before `release` can upload to TestFlight.
- Regressions specific to the 13-inch iPad or the larger iPhones are caught on Linux by the Flutter design twin during pull requests and on real iOS simulators on `main` and before any TestFlight release.

## Alternatives considered

- **Keep all four simulators on every pull request.** Even with a single build handoff, requesting five hosted `macos-26` runners per pull request leaves branches exposed to 15-minute runner queue cancellations.
- **Upload `ios/DerivedData/Build/Products` directly without `tar`.** GitHub Actions artifact zipping can strip Unix execute permissions and flatten bundle symlinks, breaking `ChairsideUITests-Runner.app` during `test-without-building`.
- **Add automatic retries or build caching.** Retries mask infrastructure or test failures and violate the workflow guardrails; a single-build tar handoff removes redundant compilation deterministically without cache invalidation risk.
