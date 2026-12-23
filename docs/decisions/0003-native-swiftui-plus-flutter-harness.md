# A native iOS app, and a Flutter twin to test the design

- Status: accepted
- Date: 2026-12-23

## Context

The app has to work with VoiceOver, very large text, and every other setting that people in treatment rely on. It has to be small, and it must hold no third-party code that could phone home.

The people and agents who build it mostly work on Linux, where Xcode does not run.

## Decision

The app in the App Store is native: Swift 6 and SwiftUI, with Apple's own frameworks only. It checks signatures with CryptoKit and reads aloud with AVFoundation. There is not a single Swift package from outside.

A Flutter app, [`apps/chairside_flutter`](../../apps/chairside_flutter), shows the same design on Linux. It runs the Dart reader logic directly. It is a harness for tests and pictures and is never shipped.

Three things keep the two together:

1. [`ChairsideContract.swift`](../../ios/Chairside/Generated/ChairsideContract.swift) is generated from the Dart core: colors, sizes, texts, limits, patterns, and icons.
2. The files in [`test_vectors/`](../../test_vectors) hold inputs and expected answers. Dart writes them, and [Swift has to give the same answers](../../ios/Chairside/Tests/ChairsideCoreParityTests.swift).
3. [ADR-0006](0006-modern-2027-design-system.md) describes every screen once for both.

## Consequences

- VoiceOver, text sizes, haptics, sharing, and printing behave as people expect on an iPhone.
- Most design problems show up on Linux within a minute, long before a Mac is needed.
- The screens are written twice. The rules behind them are not, but the reader logic has a Swift copy that the vectors hold to the Dart one.
- Only a Mac can compile the app. CI uses GitHub's `macos-26` machines, and they can be short in supply.

## Alternatives considered

- **Ship the Flutter app.** One set of screens would be less work. It would add its own engine to the download, and it would draw its own text and controls instead of using Apple's.
- **Compile the Dart core into the iOS app.** Dart has no small static library for this, so the app would have to carry a Dart runtime to check one signature.
- **SwiftUI alone.** Every design change would then need a Mac before anyone could see it.
