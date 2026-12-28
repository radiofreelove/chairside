# Accessibility

- Text scales smoothly across `0.85x..3.1x` (display titles capped at `52 dp` so long words never clip on `320 x 568` screens).
- Touch targets enforce `>= 52 dp` pills, `>= 56 x 56 dp` dock tabs, `>= 48 x 48 dp` utility buttons, and `>= 8 dp` gaps.
- `StatusPill` pairs color + geometric glyph + text label (WCAG 1.4.1).
- `BreathHorizonSurface` renders a static step bar when `Reduce Motion` is enabled.
- Native audio and `AVSpeechSynthesizer` yield immediately when VoiceOver activates.
