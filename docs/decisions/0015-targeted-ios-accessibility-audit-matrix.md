# Run Apple's accessibility audit at the form-factor and text-size boundaries

- Status: accepted
- Date: 2026-12-24

## Context

On 2026-12-24, a full run of [`ios-ci-release.yml`](../../.github/workflows/ios-ci-release.yml) (`51563780751`) took 4 hours and 6 minutes. Every one of the four simulators ran 11 full 11-screen passes of Apple's `performAccessibilityAudit()`: five text sizes and two evening passes in `standard`, followed by four more passes in `careful` with Reduce Motion and Increase Contrast. Each device took 55 to 91 minutes, while all ten `ReaderJourneyTests` and all five `StoreScreenshotTests` together took 5 to 10 minutes per device.

The Linux Flutter design twin in [`apps/chairside_flutter`](../../apps/chairside_flutter/README.md) already checks all seven text sizes across seven screen sizes in two minutes on every pull request, and [`ChairsideCoreParityTests`](../../ios/project.yml) checks contrast math, Dynamic Type room, and VoiceOver reading order in under a minute.

## Decision

Keep `ReaderJourneyTests` on all four simulators and `StoreScreenshotTests` on all three App Store sizes (`iPhone 17`, `iPhone 17 Pro Max`, and `iPad Pro 13-inch`).

Run `AccessibilityAuditTests` on the two geometric extremes, the smallest phone (`iPhone SE` at `320x568`) and the tablet (`iPad Pro 13-inch`), at the two text-size boundaries (`1.0x` standard and `3.1x` largest) in both day and evening palettes, plus standard text in both high-contrast palettes with Reduce Motion and Reduce Transparency enabled.

## Consequences

- Every screen is still audited by Apple's `performAccessibilityAudit()` on both iOS and iPadOS across all four palettes (`day`, `evening`, `dayHighContrast`, `eveningHighContrast`), Reduce Motion, Reduce Transparency, and the `1.0x` and `3.1x` text-size extremes.
- Removing the three intermediate iOS OCR font passes and skipping duplicate phone OCR runs on `iPhone 17` and `iPhone 17 Pro Max` cuts simulator time per audited device to roughly 20 minutes and per non-audited phone to roughly 10 minutes, preventing macOS runner queue drops.
- Intermediate text sizes on iOS rely on the Linux design twin and `ChairsideCoreParityTests` rather than four separate XPC OCR passes per simulator.

## Alternatives considered

- **Keep 11 OCR passes on all four simulators.** Four-hour runs starve GitHub's hosted `macos-26` queue and cause queued devices to be cancelled after waiting 15 to 30 minutes.
- **Drop `iPhone 17` or `iPhone 17 Pro Max` from the matrix.** Both are still needed for App Store screenshots and full reader-journey UI tests.
