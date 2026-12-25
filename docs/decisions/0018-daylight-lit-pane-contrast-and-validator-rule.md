# Recalibrate daylight lit panes and enforce non-text contrast

- Status: accepted
- Date: 2026-12-25

## Context

In [ADR-0006](0006-modern-2027-design-system.md), the `light` token filled both the lit panes of the progress rail and the filled bars of the comparison chart. In the two daylight palettes (`#F6E3B6` in `daylight` and `#FFE29A` in `daylight_high_contrast`), `light` did not reach the 3.0 to 1 floor of WCAG 2.2 SC 1.4.11 Non-text Contrast against `canvas` and `inset`. `token_validator.dart` had no rule checking `light`, so the contrast gap passed automated validation.

## Decision

Keep [ADR-0006](0006-modern-2027-design-system.md) intact as a historical record and record this change here:

- Change `light` in `config/design_tokens.json` to warm ochre in both daylight palettes: `#865D1B` in `daylight` and `#714D12` in `daylight_high_contrast`. Evening palettes keep `#EBCB92` and `#FFDC98`.
- Add `TokenRule.lightContrast` in `token_validator.dart` to enforce a minimum contrast ratio of 3.0 to 1 in standard palettes and 6.0 to 1 in high-contrast palettes for `light` against both `canvas` and `inset`.
- Regenerate CSS, Dart, Swift, and shared contrast vectors with `dart run chairside_engine codegen`, and update the daylight reference pictures of the Flutter design twin.

## Consequences

- `light` now reaches 4.08 to 1 in `daylight`, 8.45 to 1 in `evening`, 6.09 to 1 in `daylight_high_contrast`, and 12.23 to 1 in `evening_high_contrast`.
- The token validator now enforces seventeen design rules instead of sixteen, and `design_test.dart` covers both passing palettes and a failing `lightContrast` fixture.
- Lit panes appear warm ochre by day and remain straw in the evening.

## Alternatives considered

- **Add a dark outline around pale straw panes.** Turned down because it adds visual clutter at small sizes and still leaves comparison bar fills faint in daylight.
- **Edit ADR-0006 directly.** Turned down because decision records stay unchanged once accepted and later changes are recorded in a new ADR.
