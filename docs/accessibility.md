# Accessibility

Chairside's readers may be exhausted, nauseated, using one hand, wearing reading glasses they forgot, or reading aloud to someone else. Accessibility is the product, not a feature. The target is WCAG 2.2 level AA throughout, with level AAA contrast for text.

## Requirements

### Vision

- Text contrast: primary text at least 7:1 on every surface; secondary text at least 6.5:1 on canvas; accent text at least 4.5:1. See [design-system.md](design-system.md#palette-rules).
- Non-text contrast: control outlines at least 3:1 (WCAG 2.2 success criterion 1.4.11).
- iOS Increase Contrast switches to the high-contrast palettes automatically.
- Color is never the only signal: saved and nodded states also change the label and icon.
- Text scales to 3.1 times (Dynamic Type up to AX5, times the comfort scale) with no clipping, truncation or overlap on a 320 by 568 pt screen. Above 1.5 times, button rows stack.

### Motor

- Nothing tappable in the top 25 percent of the screen.
- Action pills at least 52 pt tall; thumb bar targets at least 56 by 56 pt; at least 8 pt between targets.
- Thumb bar on the left or right, chosen by the reader.
- No gestures are required: every swipe has a button equivalent.
- Works with Switch Control, Voice Control and Full Keyboard Access on iPad.

### Cognition and fatigue

- At most six stories, then a clear end.
- Plain language, short sentences, word and sentence limits enforced by code (see [editorial-rules.md](editorial-rules.md)).
- Layer 1 stands on its own; Layer 2 is optional.
- No timers, no auto-advance, no streaks, no badges counting anything.

### Motion

- Reduce Motion sets every animation duration to zero.
- Nothing flashes, pulses, parallaxes or auto-scrolls.

### Screen readers

- Every screen has a heading structure VoiceOver can navigate by.
- Buttons expose their state: "Save for my oncologist, button, selected" when saved; toggles and disclosure buttons expose toggle and expanded states.
- Card actions stay separate elements (not merged into the card), so each can be reached directly.
- The masthead reads once, as a header, and does not trap focus.
- Links to sources announce that they open the browser.
- Read-aloud ("Listen") never conflicts with VoiceOver: it pauses when VoiceOver speaks.

## How it is tested

| What | How | Phase |
| --- | --- | --- |
| Palette contrast and blue ceiling | Unit tests over every token pair | 2 |
| Overflow at every scale | Widget tests rendering every screen and sheet at 320 by 568, 375 by 667, 430 by 932, and iPad sizes, at scales 0.85, 1.0, 1.5, 2.0 and 3.1, in all four palettes, failing on any overflow error | 5 |
| Tap targets | Widget tests measuring every interactive element against 52 pt and 56 pt minimums, and the top-quarter quiet zone | 5 |
| Semantics | Widget tests with semantics enabled checking labels, header flags, button and toggle traits, and the text contrast guideline | 5 |
| Reduce Motion | Widget tests with animations disabled asserting zero-duration transitions | 5 |
| Real VoiceOver | Owner walkthrough on TestFlight with a written script | 5 |
| Website | axe-core (WCAG 2.0 to 2.2 A and AA rules plus best practices) on every page at 1280 and 320 px wide, and again at each step of a click-through of the home page's app preview (comfort settings, card actions, each sheet, filters, the end card), with no horizontal overflow (`tools/site_a11y`); plus `site` tests for one `h1` per page, no skipped heading levels, landmarks, the skip link, labels and language | 1 |

## Reporting a barrier

Anyone who meets a barrier can email editorial@readchairside.com. Accessibility bugs are treated as release blockers.
