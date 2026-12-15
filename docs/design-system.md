# Design system

This page is the complete visual and verbal specification for Chairside. In Phase 2 it becomes code in `packages/chairside_model` (palettes, tokens, copy), with tests that enforce the numbers below. Until then, this page is the source of truth.

## Principles

- **Warm and quiet.** Paper and lamplight, not a clinic. No pure white, no hospital blue, no alarm red.
- **Readable when tired.** Hyperlegible type, generous size, short lines, nothing that moves unless asked.
- **Reachable with one thumb.** Controls live at the bottom, within reach of either hand. The top of the screen is for reading.
- **Finite.** An edition ends, and the design says so kindly.

## App palettes

There are four palettes. Warm Dark is the default. Readers choose Warm Dark or Warm Paper in Comfort settings; when iOS Increase Contrast is on, the matching high-contrast palette is used automatically.

### Tokens

| Token | Used for |
| --- | --- |
| `canvas` | Screen background |
| `card` | Story cards and sheets |
| `well` | Inset areas inside cards: study notes, the question field |
| `border` | Hairlines and card edges (decorative) |
| `controlBorder` | Outlines of buttons, toggles and fields (must meet non-text contrast) |
| `primaryText` | Headlines and body text |
| `secondaryText` | Dates, sources, captions |
| `sage` | Positive and confirming accents: saved state, quiet nod |
| `amber` | Attention accents: safety notices, correction notes |
| `presence` | The masthead's quiet presence line and focus rings |

### Warm Dark and its high-contrast pair

| Token | Warm Dark | Warm Dark High Contrast |
| --- | --- | --- |
| `canvas` | `#1A1715` | `#1A1715` |
| `card` | `#24201D` | `#24201D` |
| `well` | `#2E2925` | `#2E2925` |
| `border` | `#3A332E` | `#7D7369` |
| `controlBorder` | `#857B71` | `#A69C91` |
| `primaryText` | `#EDE6DC` | `#F7F2EA` |
| `secondaryText` | `#B8AFA3` | `#D4CBC0` |
| `sage` | `#8FB996` | `#A6D4AD` |
| `amber` | `#DFA86A` | `#F0BD7E` |
| `presence` | `#A3BFA8` | `#B5D4BA` |

### Warm Paper and its high-contrast pair

| Token | Warm Paper | Warm Paper High Contrast |
| --- | --- | --- |
| `canvas` | `#EFE8DC` | `#EFE8DC` |
| `card` | `#F8F3EB` | `#F8F3EB` |
| `well` | `#E6DEC9` | `#E6DEC9` |
| `border` | `#D5CBB8` | `#82776B` |
| `controlBorder` | `#786E62` | `#595046` |
| `primaryText` | `#231F1C` | `#171412` |
| `secondaryText` | `#574E46` | `#403932` |
| `sage` | `#2D5A3C` | `#1C472A` |
| `amber` | `#8A4F17` | `#66370A` |
| `presence` | `#3E6B4E` | `#244C32` |

### Palette rules

1. No color is `#FFFFFF`.
2. Blue ceiling: for every color, with channels on a 0 to 1 scale, `blue <= max(red, green) + 0.08`.
3. `primaryText` has a contrast ratio of at least 7.0:1 against `canvas`, `card` and `well`.
4. `secondaryText` has at least 6.5:1 against `canvas`.
5. `controlBorder` has at least 3.0:1 against `canvas`, `card` and `well` (WCAG 2.2 success criterion 1.4.11, non-text contrast).
6. Accent colors used for text (`sage`, `amber`, `presence`) have at least 4.5:1 against every surface they appear on.

### Measured values

Computed on 15 December 2026 with the WCAG 2.x relative luminance formula. The lowest value across the required surfaces is shown. Phase 2 turns these into tests.

| Palette | Primary text (min) | Secondary on canvas | Control border (min) |
| --- | --- | --- | --- |
| Warm Dark | 11.61 | 8.24 | 3.47 |
| Warm Paper | 12.19 | 6.68 | 3.72 |
| Warm Dark High Contrast | 12.91 | 11.13 | 5.33 |
| Warm Paper High Contrast | 13.67 | 9.33 | 5.88 |

The lowest accent contrast is 4.58:1 (`presence` on Warm Paper `well`). No color in any palette has a blue channel above the larger of its red and green channels, so every color is well inside the 0.08 ceiling.

## Typography

All three families are bundled (see [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md)). No font is fetched at runtime.

| Role | Family | Size (pt, at 1.0) | Weight |
| --- | --- | --- | --- |
| Masthead "Chairside" | Source Serif 4 | 24 | 600 |
| Story headline | Source Serif 4 | 21 | 600 |
| Layer 1, why it matters | Atkinson Hyperlegible Next | 18 | 400 |
| Layer 2, study notes | Atkinson Hyperlegible Next | 17 | 400 |
| Labels and buttons | Atkinson Hyperlegible Next | 15 | 600 |
| Badges and dates | Atkinson Hyperlegible Mono | 13.5 | 400 |

Line height is 1.45 for body text and 1.25 for headlines (proposed; confirmed in Phase 2). Paragraph measure is limited by the 680 pt content width.

### Text scaling

The effective text scale is iOS Dynamic Type multiplied by the in-app comfort scale (1.0, 1.2 or 1.4), clamped to the range 0.85 to 3.1. Above 1.5, every row of buttons stacks vertically so labels never truncate.

## Layout and ergonomics

| Token | Value |
| --- | --- |
| Content max width | 680 pt, centered (iPad and landscape) |
| Quiet zone | Top 25 percent of the screen: masthead only, nothing tappable |
| Action pill height | At least 52 pt |
| Thumb bar height | 72 pt |
| Thumb bar target size | At least 56 by 56 pt |
| Thumb bar alignment | Left or right hand, chosen in Comfort settings |
| Spacing scale | 4, 8, 12, 16, 24, 32 pt (proposed; confirmed in Phase 2) |
| Corner radius | 12 pt for pills and fields, 18 pt for cards, 24 pt for sheets (proposed; confirmed in Phase 2) |
| Minimum supported screen | 320 by 568 pt, with text at 3.1 times |

## Motion

Motion is minimal: sheet presentation and a short fade between cards (proposed; confirmed in Phase 5). When iOS Reduce Motion is on, every animation duration is zero. Nothing auto-plays, scrolls itself or pulses.

## App copy

These strings are fixed. Changing them needs an edit here first.

| Where | Text |
| --- | --- |
| Masthead title | Chairside |
| Masthead presence line | Curated for quiet company in the chair |
| Masthead disclaimer | Curated oncology research summaries · Educational only, not medical advice |
| End card | You're all caught up for today. Rest easy. |
| Card action | Leave a quiet nod |
| Card action | Save for my oncologist |
| Card action | Listen |
| Card disclosure | Study notes |
| Card field | Question for my oncologist (up to 280 characters, private) |
| Thumb bar | Filter, Comfort, Visit prep, About, Next card (Back to top at the end) |
| Filter sheet | Diagnosis filter: All Cancer Advances, the 13 cancer tags, Saved |
| Visit sheet | Clinic Visit Prep, with Share visit list and Print visit list |
| About sheet | About, safety & editorial standards |

The app's home-screen name is "Chairside", with no medical words, so the app is discreet on a shared device.

## Website palette

The website uses a daylight palette of its own, built for large screens and print.

| Token | Value | Used for |
| --- | --- | --- |
| Daylight canvas | `#FAF7F2` | Page background |
| Ink | `#1A211C` | Body text |
| Pine | `#1F4E37` | Links and primary buttons |
| Marigold | `#D48B32` | Highlights and the two human-touch lines in diagrams |
| Terracotta | `#C45D38` | Display type only, never body text |
| Fig | `#6E3E53` | Secondary accents |
| Forest | `#172B21` | Full-width bands, with cream text |
| Panel | `#F2ECE2` | Cards and the comfort preview |
| Muted | `#465048` | Secondary text and choice outlines |
| Cream | `#F3EBDD` | Text on forest bands |
| Line | `#D9D0C1` | Dividers and card borders |

Measured contrast: ink on canvas is 15.37:1, muted on canvas 7.86:1, pine on canvas 8.92:1, fig on canvas 7.93:1, cream on forest 12.63:1 and marigold on forest 5.37:1. Marigold on canvas is only 2.61:1, so on light surfaces it is decoration (rules, dots, borders), never text. Terracotta on canvas is 3.95:1, enough for large display type only. `site/test/site_test.dart` tests these pairs, and also fails the build on any pure white or any color past the blue ceiling in the stylesheet.

Corner radii are 32, 24, 18 and 12 px. Content is at most 1180 px wide. Website fonts are Latin subsets of the same three families as WOFF2 files, served from the same origin and listed in `assets/fonts/fonts.json` with the bundled file each comes from.

## App icon

A newly drawn, opaque icon (no transparency, RGB only) in the Warm Dark palette. It shows no medical symbols. Drawing and approving it is part of Phase 5.
