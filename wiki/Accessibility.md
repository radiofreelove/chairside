# Accessibility

Chairside is read by people who may be tired, nauseated, anxious, holding a phone in one hand with an IV line in the other arm, or reading for someone else. Accessibility is a requirement here, and most of it is tested by code.

## The app (built in Phase 5, to these requirements)

- **Contrast.** Primary text at least 7:1 on every surface, secondary text at least 6.5:1, control outlines at least 3:1. iOS Increase Contrast switches to the high-contrast palettes. Four warm palettes, none with pure white or hospital blue; the palette tests run over every pair.
- **Text size.** Text scales to 3.1 times (the largest Dynamic Type size times the app's own comfort scale) with no clipping on a 320 by 568 point screen. Above 1.5 times, button rows stack.
- **One hand.** Nothing tappable in the top quarter of the screen. Action buttons at least 52 points tall, thumb bar targets at least 56 by 56. The thumb bar sits on the left or right, as the reader chooses. No gesture is required.
- **VoiceOver.** Headings to navigate by, buttons that announce their state ("selected"), card actions kept as separate elements, and links that say they open the browser. Read-aloud pauses when VoiceOver speaks.
- **Motion and fatigue.** Reduce Motion sets every animation to zero. No timers, auto-advance, streaks or badges. At most six stories, then a clear end.
- **Fonts.** Bundled Source Serif 4, Atkinson Hyperlegible Next and Atkinson Hyperlegible Mono, with no font downloads.

Automated widget tests will render every screen at several sizes, scales and palettes and fail on any overflow, small target or missing label; the owner then walks through the app with VoiceOver on a TestFlight build before release.

## The website

readchairside.com aims for WCAG 2.2 AA. It runs no JavaScript, and its interactive app preview uses ordinary form controls, so it works with a keyboard and a screen reader. Every page is checked with axe-core at desktop and phone widths, including each step of the preview, and site tests check headings, landmarks, the skip link and labels.

## Report a barrier

Write to editorial@readchairside.com with what you were trying to do, what happened, and the device and assistive technology you use. See the [accessibility page](https://readchairside.com/accessibility).

More: [accessibility.md](../docs/accessibility.md) and [design-system.md](../docs/design-system.md).
