# 0007: The app uses the `cupertino_ui` package

- Status: accepted
- Date: 2026-12-15

## Context

Flutter 3.50 moved the Cupertino widgets out of the Flutter SDK into the `cupertino_ui` package published by the Flutter team (version 1.1.8 when checked on pub.dev, 15 December 2026). The copies in the SDK are deprecated, with a `dart fix --apply --code=migrate_design_widgets` migration.

## Decision

Build the reader app on `cupertino_ui` from the start, imported as `package:cupertino_ui/cupertino_ui.dart`, with a custom theme per palette, the platform's high-contrast and reduce-motion signals, a clamped text scaler and explicit semantics.

## Consequences

- No migration later from the deprecated SDK widgets.
- The package moves faster than the SDK; versions are pinned and upgraded quarterly.
- Liquid Glass effects are not in a released `cupertino_ui` yet (Flutter issue 170310 was open when checked). Chairside's opaque warm surfaces do not need them, and App Review does not require them.

## Alternatives considered

- The deprecated SDK Cupertino library: works today, removed later.
- A fully native SwiftUI app: excellent platform fit, but rules and models would have to be written twice, in Swift and Dart.
