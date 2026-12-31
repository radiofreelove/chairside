import 'package:chairside_core/chairside_core.dart';

/// Generates the external stylesheet (`/assets/styles.<sha12>.css`) from [tokens].
///
/// Compiles the print-journal and letterpress pocket-field-guide design system
/// with zero drop shadows, self-hosted variable fonts, all four adaptive
/// palettes, per-reset breathing durations, and zero inline styles so strict
/// CSP (`style-src 'self'`) and `script-src 'none'` pass cleanly.
String generateSiteStylesheet(
  DesignTokens tokens, {
  List<GroundedReset> resets = const [],
}) {
  final day = tokens.palettes['daylight']!;
  final eve = tokens.palettes['evening']!;
  final dayHc = tokens.palettes['daylight_high_contrast']!;
  final eveHc = tokens.palettes['evening_high_contrast']!;

  final pacerDurationRules = StringBuffer();
  final pacerKeyframes = StringBuffer();
  final pacerTickRules = StringBuffer();
  for (final reset in resets) {
    final p = reset.hapticPattern;
    final inhaleTotal = p.inhaleMs + p.topUpInhaleMs;
    final cycleMs = inhaleTotal + p.holdMs + p.exhaleMs + p.pauseMs;
    if (cycleMs > 0) {
      final double tickAPct;
      final double tickBPct;
      if (p.topUpInhaleMs > 0) {
        final peakPct = ((inhaleTotal / cycleMs) * 100.0).clamp(10.0, 90.0);
        final exhaleEndPct =
            (((inhaleTotal + p.holdMs + p.exhaleMs) / cycleMs) * 100.0).clamp(
              peakPct + 2.0,
              100.0,
            );
        final inhalePct = ((p.inhaleMs / cycleMs) * 100.0).clamp(
          5.0,
          peakPct - 1.5,
        );
        final shelfPct =
            (((p.inhaleMs + p.topUpInhaleMs * 0.22) / cycleMs) * 100.0).clamp(
              inhalePct + 0.5,
              peakPct - 0.5,
            );
        pacerKeyframes.writeln('''
@keyframes breath-${reset.id} {
  0%, 100% { transform: scaleX(0.28); }
  ${inhalePct.toStringAsFixed(1)}% { transform: scaleX(0.74); }
  ${shelfPct.toStringAsFixed(1)}% { transform: scaleX(0.74); }
  ${peakPct.toStringAsFixed(1)}% { transform: scaleX(0.95); }
  ${exhaleEndPct.toStringAsFixed(1)}% { transform: scaleX(0.28); }
}''');
        tickAPct = peakPct;
        tickBPct = exhaleEndPct;
      } else if (p.holdMs > 0) {
        final inhaleEndPct = ((p.inhaleMs / cycleMs) * 100.0).clamp(5.0, 85.0);
        final holdEndPct = (((p.inhaleMs + p.holdMs) / cycleMs) * 100.0).clamp(
          inhaleEndPct + 2.0,
          95.0,
        );
        final exhaleEndPct =
            (((p.inhaleMs + p.holdMs + p.exhaleMs) / cycleMs) * 100.0).clamp(
              holdEndPct + 2.0,
              100.0,
            );
        final exhaleStop = exhaleEndPct < 99.95
            ? '${exhaleEndPct.toStringAsFixed(1)}%, 100%'
            : '100%';
        pacerKeyframes.writeln('''
@keyframes breath-${reset.id} {
  0% { transform: scaleX(0.28); }
  ${inhaleEndPct.toStringAsFixed(1)}% { transform: scaleX(0.94); }
  ${holdEndPct.toStringAsFixed(1)}% { transform: scaleX(0.94); }
  $exhaleStop { transform: scaleX(0.28); }
}''');
        tickAPct = inhaleEndPct;
        tickBPct = holdEndPct;
      } else {
        final peakPct = ((inhaleTotal / cycleMs) * 100.0).clamp(10.0, 90.0);
        final exhaleEndPct = (((inhaleTotal + p.exhaleMs) / cycleMs) * 100.0)
            .clamp(peakPct + 2.0, 100.0);
        pacerKeyframes.writeln('''
@keyframes breath-${reset.id} {
  0%, 100% { transform: scaleX(0.28); }
  ${peakPct.toStringAsFixed(1)}% { transform: scaleX(0.94); }
  ${exhaleEndPct.toStringAsFixed(1)}% { transform: scaleX(0.28); }
}''');
        tickAPct = peakPct;
        tickBPct = exhaleEndPct;
      }
      pacerDurationRules.writeln(
        '  #reset-${reset.id} .pacer-fill { '
        'animation-name: breath-${reset.id}; '
        'animation-duration: ${_formatCycleSeconds(cycleMs)}s; }',
      );
      pacerTickRules.writeln(
        '#reset-${reset.id} .pacer-tick-a { left: ${tickAPct.toStringAsFixed(1)}%; }',
      );
      pacerTickRules.writeln(
        '#reset-${reset.id} .pacer-tick-b { left: ${tickBPct.toStringAsFixed(1)}%; }',
      );
    }
  }

  return '''
@font-face {
  font-family: "Newsreader";
  src: url("/fonts/Newsreader-Variable.woff2") format("woff2");
  font-weight: 200 800;
  font-style: normal;
  font-display: swap;
}

@font-face {
  font-family: "Plus Jakarta Sans";
  src: url("/fonts/PlusJakartaSans-Variable.woff2") format("woff2");
  font-weight: 200 800;
  font-style: normal;
  font-display: swap;
}

@font-face {
  font-family: "JetBrains Mono";
  src: url("/fonts/JetBrainsMono-Variable.woff2") format("woff2");
  font-weight: 100 800;
  font-style: normal;
  font-display: swap;
}

:root {
  color-scheme: light dark;
  --canvas: ${day.canvas};
  --card: ${day.card};
  --inset: ${day.inset};
  --dock: ${day.dock};
  --sheet: ${day.sheet};
  --ink: ${day.primaryText};
  --ink-secondary: ${day.secondaryText};
  --border: ${day.controlBorder};
  --border-subtle: color-mix(in srgb, ${day.controlBorder} 48%, transparent);
  --accent: ${day.accentPrimary};
  --accent-alt: ${day.accentSecondary};
  --cta-ink: ${day.primaryCtaText};
  --status-open: ${day.statusOpen};
  --status-waitlist: ${day.statusWaitlist};
  --status-paused: ${day.statusPaused};
  --status-verify: ${day.statusVerify};
  --font-display: "Newsreader", Georgia, serif;
  --font-body: "Plus Jakarta Sans", -apple-system, BlinkMacSystemFont, sans-serif;
  --font-mono: "JetBrains Mono", ui-monospace, SFMono-Regular, monospace;
  --radius-xs: 2px;
  --radius-sm: 4px;
  --radius-md: 6px;
  --radius-full: 9999px;
  --space-xs: 4px;
  --space-sm: 8px;
  --space-md: 16px;
  --space-lg: 24px;
  --space-xl: 32px;
  --space-section: 48px;
  --page-margin: 20px;
  --measure-max: 680px;
  --container-max: 1024px;
  accent-color: var(--accent);
}

@media (max-width: 380px) {
  :root {
    --page-margin: 12px;
  }
}

@media (prefers-color-scheme: dark) {
  :root {
    --canvas: ${eve.canvas};
    --card: ${eve.card};
    --inset: ${eve.inset};
    --dock: ${eve.dock};
    --sheet: ${eve.sheet};
    --ink: ${eve.primaryText};
    --ink-secondary: ${eve.secondaryText};
    --border: ${eve.controlBorder};
    --border-subtle: color-mix(in srgb, ${eve.controlBorder} 48%, transparent);
    --accent: ${eve.accentPrimary};
    --accent-alt: ${eve.accentSecondary};
    --cta-ink: ${eve.primaryCtaText};
    --status-open: ${eve.statusOpen};
    --status-waitlist: ${eve.statusWaitlist};
    --status-paused: ${eve.statusPaused};
    --status-verify: ${eve.statusVerify};
  }
}

@media (prefers-contrast: more) {
  :root {
    --canvas: ${dayHc.canvas};
    --card: ${dayHc.card};
    --inset: ${dayHc.inset};
    --dock: ${dayHc.dock};
    --sheet: ${dayHc.sheet};
    --ink: ${dayHc.primaryText};
    --ink-secondary: ${dayHc.secondaryText};
    --border: ${dayHc.controlBorder};
    --border-subtle: color-mix(in srgb, ${dayHc.controlBorder} 68%, transparent);
    --accent: ${dayHc.accentPrimary};
    --accent-alt: ${dayHc.accentSecondary};
    --cta-ink: ${dayHc.primaryCtaText};
    --status-open: ${dayHc.statusOpen};
    --status-waitlist: ${dayHc.statusWaitlist};
    --status-paused: ${dayHc.statusPaused};
    --status-verify: ${dayHc.statusVerify};
  }
}

@media (prefers-color-scheme: dark) and (prefers-contrast: more) {
  :root {
    --canvas: ${eveHc.canvas};
    --card: ${eveHc.card};
    --inset: ${eveHc.inset};
    --dock: ${eveHc.dock};
    --sheet: ${eveHc.sheet};
    --ink: ${eveHc.primaryText};
    --ink-secondary: ${eveHc.secondaryText};
    --border: ${eveHc.controlBorder};
    --border-subtle: color-mix(in srgb, ${eveHc.controlBorder} 68%, transparent);
    --accent: ${eveHc.accentPrimary};
    --accent-alt: ${eveHc.accentSecondary};
    --cta-ink: ${eveHc.primaryCtaText};
    --status-open: ${eveHc.statusOpen};
    --status-waitlist: ${eveHc.statusWaitlist};
    --status-paused: ${eveHc.statusPaused};
    --status-verify: ${eveHc.statusVerify};
  }
}

*,
*::before,
*::after {
  box-sizing: border-box;
}

[hidden] {
  display: none;
}

html {
  background-color: var(--canvas);
  color: var(--ink);
  scrollbar-color: var(--border) var(--dock);
  scroll-padding-top: 2rem;
}

[id],
h2[id],
article[id],
main[id],
section[id] {
  scroll-margin-top: 2rem;
}

main:focus {
  outline: none;
}

body {
  margin: 0;
  min-height: 100vh;
  display: flex;
  flex-direction: column;
  background-color: var(--canvas);
  color: var(--ink);
  font-family: var(--font-body);
  font-size: 1rem;
  line-height: 1.6;
  -webkit-font-smoothing: antialiased;
}

a {
  color: var(--accent);
}

.page-main > *,
.page-main-narrow > *,
.newspaper-grid > *,
.lifelines-grid > *,
.drop-grid > *,
.shield-grid > *,
.two-col-grid > *,
.recorder-notes-grid > *,
.colophon-grid > *,
.dispatch-card,
.paper-card,
.paper-card-inset,
.lifeline-card,
.recorder-card,
.recorder-deck,
.shield-card,
.bookplate-outer,
.bookplate-inner,
.missing-callout,
.pine-callout,
.retraction-callout,
.correction-callout,
.mechanism-box,
.catch-box,
.disclosure-box,
.evidence-box,
.takeaways-block,
.meta-row > * {
  min-width: 0;
}

h1,
h2,
h3,
h4,
p,
li,
dd,
dt,
blockquote,
code,
.stage-badge,
.status-stamp,
.lens-pill,
.filter-pill,
.pacer-pause-label,
.inline-link,
.colophon-link,
.disclosure-summary,
.mono-kicker,
.text-mono-sm,
.text-mono-md,
.font-mono,
.shield-script,
.btn-primary,
.btn-secondary,
.btn-pine,
.support-cta {
  overflow-wrap: anywhere;
  min-width: 0;
}

.stage-badge,
.status-stamp,
.lens-pill,
.filter-pill,
.pacer-pause-label {
  max-width: 100%;
}

a:focus-visible,
button:focus-visible,
summary:focus-visible,
input:focus-visible,
.recorder-audio:focus-visible {
  outline: 3px solid var(--accent);
  outline-offset: 2px;
}

.control-fieldset {
  border: 0;
  padding: 0;
  margin: 0;
  min-inline-size: 0;
}

.control-fieldset > legend {
  padding: 0;
  margin-bottom: var(--space-xs);
}

.sr-only {
  position: absolute;
  width: 1px;
  height: 1px;
  padding: 0;
  margin: -1px;
  overflow: hidden;
  clip-path: inset(50%);
  white-space: nowrap;
  border: 0;
}

.skip-link {
  position: absolute;
  left: -9999px;
  top: 0;
  z-index: 100;
  padding: 12px 16px;
  border-radius: var(--radius-sm);
  background: var(--accent);
  color: var(--cta-ink);
  font-weight: 600;
  text-decoration: none;
}

.skip-link:focus {
  left: 12px;
  top: 12px;
}

/* Typography scale */
.font-display,
.font-headline {
  font-family: var(--font-display);
}

.font-body {
  font-family: var(--font-body);
}

.font-mono {
  font-family: var(--font-mono);
  font-variant-numeric: tabular-nums;
}

.tabular-nums {
  font-variant-numeric: tabular-nums;
}

.italic {
  font-style: italic;
}

.text-display-lg {
  font-family: var(--font-display);
  font-size: 2rem;
  font-weight: 500;
  line-height: 1.15;
  letter-spacing: -0.015em;
  text-wrap: balance;
  margin: 0;
}

.text-display-md {
  font-family: var(--font-display);
  font-size: 1.75rem;
  font-weight: 500;
  line-height: 1.2;
  letter-spacing: -0.01em;
  text-wrap: balance;
  margin: 0;
}

.text-headline-lg {
  font-family: var(--font-display);
  font-size: 1.875rem;
  font-weight: 500;
  line-height: 1.2;
  letter-spacing: -0.01em;
  margin: 0;
}

.text-headline-md {
  font-family: var(--font-display);
  font-size: 1.5rem;
  font-weight: 500;
  line-height: 1.25;
  letter-spacing: -0.005em;
  margin: 0;
}

.text-headline-sm {
  font-family: var(--font-display);
  font-size: 1.25rem;
  font-weight: 600;
  line-height: 1.3;
  margin: 0;
}

.text-body-lg {
  font-family: var(--font-body);
  font-size: 1.125rem;
  font-weight: 400;
  line-height: 1.6;
  margin: 0;
}

.text-body-md {
  font-family: var(--font-body);
  font-size: 1rem;
  font-weight: 400;
  line-height: 1.6;
  margin: 0;
}

.text-body-sm {
  font-family: var(--font-body);
  font-size: 0.875rem;
  font-weight: 400;
  line-height: 1.55;
  margin: 0;
}

.text-label-lg {
  font-family: var(--font-body);
  font-size: 0.9375rem;
  font-weight: 600;
  line-height: 1.35;
}

.text-label-md {
  font-family: var(--font-body);
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.3;
}

.text-label-sm {
  font-family: var(--font-body);
  font-size: 0.75rem;
  font-weight: 600;
  line-height: 1.25;
  letter-spacing: 0.04em;
  text-transform: uppercase;
}

.text-mono-sm {
  font-family: var(--font-mono);
  font-size: 0.75rem;
  font-weight: 500;
  line-height: 1.4;
  font-variant-numeric: tabular-nums;
}

.text-mono-md {
  font-family: var(--font-mono);
  font-size: 0.875rem;
  font-weight: 500;
  line-height: 1.4;
  font-variant-numeric: tabular-nums;
}

.ink-primary { color: var(--ink); }
.ink-secondary { color: var(--ink-secondary); }
.ink-accent { color: var(--accent); }
.ink-pine { color: var(--accent-alt); }

.mono-kicker {
  font-family: var(--font-mono);
  font-size: 0.75rem;
  font-weight: 500;
  line-height: 1.4;
  letter-spacing: 0.06em;
  text-transform: uppercase;
  font-variant-numeric: tabular-nums;
  color: var(--ink-secondary);
  margin: 0;
}

.mono-kicker-pine {
  color: var(--accent-alt);
}

.prose-limit {
  max-width: 65ch;
}

/* Icons */
.icon-svg {
  width: 18px;
  height: 18px;
  flex-shrink: 0;
  display: inline-block;
  vertical-align: middle;
}

.icon-svg-sm {
  width: 16px;
  height: 16px;
  flex-shrink: 0;
  display: inline-block;
  vertical-align: middle;
}

.icon-svg-lg {
  width: 20px;
  height: 20px;
  flex-shrink: 0;
  display: inline-block;
  vertical-align: middle;
}

/* Shared Masthead */
.site-masthead {
  background-color: var(--dock);
  border-bottom: 1px solid var(--border);
}

.masthead-inner {
  max-width: var(--container-max);
  margin: 0 auto;
  padding: 10px var(--page-margin);
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.masthead-brand-row {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  justify-content: space-between;
  gap: 4px 10px;
  min-width: 0;
}

.masthead-brand {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  gap: 0 8px;
  min-width: 0;
  text-decoration: none;
  color: var(--ink);
}

.masthead-wordmark {
  font-family: var(--font-display);
  font-size: 1.5rem;
  font-weight: 500;
  line-height: 1.05;
  color: var(--ink);
}

.masthead-subline {
  font-family: var(--font-display);
  font-style: italic;
  font-size: 0.8125rem;
  line-height: 1.25;
  color: var(--ink-secondary);
}

.masthead-dateline {
  font-family: var(--font-mono);
  font-size: 0.72rem;
  font-weight: 500;
  font-variant-numeric: tabular-nums;
  color: var(--ink-secondary);
  overflow-wrap: anywhere;
}

.masthead-nav {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 6px;
  min-width: 0;
}

.nav-link {
  min-height: 44px;
  height: auto;
  padding: 6px 10px;
  border-radius: var(--radius-sm);
  border: 1px solid transparent;
  color: var(--ink);
  font-family: var(--font-body);
  font-size: 0.8125rem;
  font-weight: 600;
  text-decoration: none;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: var(--space-xs);
  min-width: 0;
  overflow-wrap: anywhere;
  text-align: center;
  transition: background-color 120ms ease-out, color 120ms ease-out, border-color 120ms ease-out;
}

.nav-link:hover {
  background-color: var(--inset);
}

.nav-link[aria-current="page"] {
  background-color: var(--card);
  border-color: var(--border);
  color: var(--accent);
}

.nav-support-pill {
  border-radius: var(--radius-full);
  border-color: var(--border);
  background-color: var(--card);
}

.nav-support-pill[aria-current="page"] {
  border-color: var(--accent);
  color: var(--accent);
}

.nav-support-icon {
  color: var(--accent-alt);
  width: 18px;
  height: 18px;
  flex-shrink: 0;
}

/* Main containers */
.page-main {
  flex: 1;
  width: 100%;
  max-width: var(--container-max);
  margin: 0 auto;
  padding: var(--space-xl) var(--page-margin);
  display: flex;
  flex-direction: column;
  gap: var(--space-xl);
}

.page-main-narrow {
  flex: 1;
  width: 100%;
  max-width: var(--measure-max);
  margin: 0 auto;
  padding: var(--space-section) var(--page-margin);
  display: flex;
  flex-direction: column;
  gap: var(--space-xl);
}

.stack-xs { display: flex; flex-direction: column; gap: var(--space-xs); }
.stack-sm { display: flex; flex-direction: column; gap: var(--space-sm); }
.stack-md { display: flex; flex-direction: column; gap: var(--space-md); }
.stack-lg { display: flex; flex-direction: column; gap: var(--space-lg); }
.stack-xl { display: flex; flex-direction: column; gap: var(--space-xl); }

.opener-section {
  max-width: var(--measure-max);
  border-bottom: 1px solid var(--border);
  padding-bottom: var(--space-lg);
  display: flex;
  flex-direction: column;
  gap: var(--space-md);
}

.section-ruled {
  border-top: 1px solid var(--border);
  padding-top: var(--space-xl);
  display: flex;
  flex-direction: column;
  gap: var(--space-md);
}

.section-header-row {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  justify-content: space-between;
  gap: var(--space-sm);
}

/* Pure-CSS Lens Radio Bar on Today */
.lens-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--space-sm);
}

.lens-pill,
.filter-pill {
  min-height: 52px;
  padding: var(--space-sm) var(--space-md);
  border-radius: var(--radius-full);
  border: 1px solid var(--border);
  background-color: var(--card);
  color: var(--ink);
  font-family: var(--font-body);
  font-size: 0.875rem;
  font-weight: 600;
  display: inline-flex;
  align-items: center;
  gap: var(--space-xs);
  cursor: pointer;
  transition: background-color 120ms ease-out, color 120ms ease-out, border-color 120ms ease-out;
}

.lens-pill:hover,
.filter-pill:hover {
  background-color: var(--inset);
}

.today-stage:has(#lens-both:checked) .lens-bar label[for="lens-both"],
.today-stage:has(#lens-treatment:checked) .lens-bar label[for="lens-treatment"],
.today-stage:has(#lens-beside:checked) .lens-bar label[for="lens-beside"] {
  background-color: var(--accent);
  color: var(--cta-ink);
  border-color: var(--accent);
}

.today-stage:has(#lens-treatment:checked) [data-lens-note="treatment"] {
  background-color: var(--inset);
  border-left: 3px solid var(--accent);
  padding: 6px 12px 6px 16px;
  border-radius: 0 var(--radius-xs) var(--radius-xs) 0;
}

.today-stage:has(#lens-beside:checked) [data-lens-note="beside"] {
  background-color: var(--inset);
  border-left: 3px solid var(--accent-alt);
  padding: 6px 12px 6px 16px;
  border-radius: 0 var(--radius-xs) var(--radius-xs) 0;
}

.today-stage:has(#lens-both:focus-visible) .lens-bar label[for="lens-both"],
.today-stage:has(#lens-treatment:focus-visible) .lens-bar label[for="lens-treatment"],
.today-stage:has(#lens-beside:focus-visible) .lens-bar label[for="lens-beside"] {
  outline: 3px solid var(--accent);
  outline-offset: 2px;
}

.retraction-callout {
  background-color: var(--inset);
  border-left: 3px solid var(--status-paused);
  border-radius: 0 var(--radius-sm) var(--radius-sm) 0;
  padding: var(--space-md);
  display: flex;
  flex-direction: column;
  gap: var(--space-xs);
}

.correction-callout {
  background-color: var(--inset);
  border-left: 3px solid var(--status-waitlist);
  border-radius: 0 var(--radius-sm) var(--radius-sm) 0;
  padding: var(--space-md);
  display: flex;
  flex-direction: column;
  gap: var(--space-xs);
}

/* Today 8 + 4 Newspaper Grid */
.newspaper-grid {
  display: grid;
  gap: var(--space-xl);
  align-items: start;
}

.dispatch-card {
  background-color: var(--card);
  border-top: 2px solid var(--ink);
  border-right: 1px solid var(--border);
  border-bottom: 1px solid var(--border);
  border-left: 1px solid var(--border);
  border-radius: var(--radius-xs);
  padding: var(--space-lg);
  display: flex;
  flex-direction: column;
  gap: var(--space-lg);
}

.meta-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: var(--space-sm);
}

.stage-badge {
  display: inline-flex;
  align-items: center;
  padding: 4px 10px;
  border-radius: var(--radius-full);
  border: 1px solid var(--accent-alt);
  color: var(--accent-alt);
  font-family: var(--font-body);
  font-size: 0.75rem;
  font-weight: 600;
  letter-spacing: 0.04em;
  text-transform: uppercase;
}

.evidence-box {
  background-color: var(--inset);
  border: 1px solid var(--border-subtle);
  border-radius: var(--radius-sm);
  padding: var(--space-md);
  display: flex;
  flex-direction: column;
  gap: var(--space-xs);
}

.evidence-segments {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: var(--space-xs);
}

.evidence-seg {
  height: 10px;
  border-radius: var(--radius-xs);
  background-color: var(--card);
  border: 1px solid var(--border);
}

.evidence-seg-filled {
  background-color: var(--accent-alt);
  border-color: var(--accent-alt);
}

.evidence-labels {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: var(--space-xs) var(--space-sm);
  font-family: var(--font-mono);
  font-size: 0.7rem;
  color: var(--ink-secondary);
}

.evidence-labels > span {
  min-width: 0;
  overflow-wrap: anywhere;
}

@media (min-width: 480px) {
  .evidence-labels {
    grid-template-columns: repeat(4, minmax(0, 1fr));
    gap: var(--space-xs);
  }
}

.evidence-label-active {
  color: var(--accent-alt);
  font-weight: 600;
}

.takeaways-block {
  border-top: 1px solid var(--border-subtle);
  border-bottom: 1px solid var(--border-subtle);
  padding: var(--space-md) 0;
  display: flex;
  flex-direction: column;
  gap: var(--space-sm);
}

.takeaways-list {
  margin: 0;
  padding-left: 1.25rem;
  display: flex;
  flex-direction: column;
  gap: var(--space-sm);
}

.takeaways-list li {
  padding: 2px 0;
}

.missing-callout {
  background-color: var(--inset);
  border-left: 3px solid var(--accent);
  border-radius: 0 var(--radius-sm) var(--radius-sm) 0;
  padding: var(--space-md);
  display: flex;
  flex-direction: column;
  gap: var(--space-xs);
}

.pine-callout {
  background-color: var(--inset);
  border-left: 3px solid var(--accent-alt);
  border-radius: 0 var(--radius-sm) var(--radius-sm) 0;
  padding: var(--space-lg);
  display: flex;
  flex-direction: column;
  gap: var(--space-xs);
}

.disclosure-box {
  border: 1px solid var(--border);
  border-radius: var(--radius-sm);
  background-color: var(--sheet);
}

.disclosure-summary {
  list-style: none;
  cursor: pointer;
  min-height: 52px;
  padding: var(--space-sm) var(--space-md);
  font-family: var(--font-body);
  font-size: 0.9375rem;
  font-weight: 600;
  color: var(--ink);
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--space-sm);
}

.disclosure-summary::-webkit-details-marker {
  display: none;
}

.detail-chevron {
  color: var(--accent);
  transition: transform 180ms ease-out;
}

details[open] .detail-chevron {
  transform: rotate(180deg);
}

.disclosure-body {
  padding: var(--space-sm) var(--space-md) var(--space-md);
  border-top: 1px solid var(--border-subtle);
  display: flex;
  flex-direction: column;
  gap: var(--space-sm);
}

.paper-card {
  background-color: var(--card);
  border: 1px solid var(--border);
  border-radius: var(--radius-sm);
  padding: var(--space-lg);
  display: flex;
  flex-direction: column;
  gap: var(--space-md);
}

.paper-card-inset {
  background-color: var(--inset);
  border: 1px solid var(--border);
  border-radius: var(--radius-sm);
  padding: var(--space-lg);
  display: flex;
  flex-direction: column;
  gap: var(--space-xs);
}

.drop-grid {
  display: grid;
  gap: var(--space-lg);
  background-color: var(--card);
  border: 1px solid var(--border);
  border-radius: var(--radius-sm);
  padding: var(--space-lg);
}

.resting-strip {
  background-color: var(--inset);
  border: 1px solid var(--border);
  border-radius: var(--radius-sm);
  padding: var(--space-md) var(--space-lg);
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  justify-content: space-between;
  gap: var(--space-sm);
}

/* Action buttons and links */
.btn-primary,
.btn-secondary,
.btn-pine,
.support-cta {
  min-height: 52px;
  padding: var(--space-sm) var(--space-md);
  border-radius: var(--radius-md);
  font-family: var(--font-body);
  font-size: 0.9375rem;
  font-weight: 600;
  text-decoration: none;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: var(--space-sm);
  transition: opacity 120ms ease-out, background-color 120ms ease-out, border-color 120ms ease-out;
}

.btn-primary {
  background-color: var(--accent);
  color: var(--cta-ink);
  border: 1px solid var(--accent);
}

.btn-pine {
  background-color: var(--accent-alt);
  color: var(--cta-ink);
  border: 1px solid var(--accent-alt);
}

.btn-secondary {
  background-color: var(--card);
  color: var(--ink);
  border: 1px solid var(--border);
}

.btn-inset {
  background-color: var(--inset);
  color: var(--ink);
  border: 1px solid var(--border);
}

.btn-primary:hover,
.btn-pine:hover,
.support-cta:hover {
  opacity: 0.92;
}

.btn-secondary:hover,
.btn-inset:hover {
  background-color: var(--inset);
}

.support-cta {
  min-height: 56px;
  padding: 12px 24px;
}

.inline-link {
  color: var(--accent);
  text-decoration: underline;
  text-underline-offset: 4px;
}

.inline-link:hover {
  opacity: 0.82;
}

/* Field Guide sticky filter bar & 2-col archivist cards */
.field-guide-stage {
  display: flex;
  flex-direction: column;
  gap: var(--space-xl);
}

.filter-sticky {
  background-color: var(--canvas);
  padding: var(--space-sm) 0;
  border-top: 1px solid var(--border);
  border-bottom: 1px solid var(--border);
}

.filter-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--space-sm);
}

.section-jump-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--space-sm);
}

.jump-pill {
  text-decoration: none;
}

.master-pause-pill {
  align-self: flex-start;
}

.filter-count-note {
  margin: var(--space-xs) 0 0;
}

.field-guide-stage:has(#cat-all:checked) .filter-bar label[for="cat-all"],
.field-guide-stage:has(#cat-house:checked) .filter-bar label[for="cat-house"],
.field-guide-stage:has(#cat-money:checked) .filter-bar label[for="cat-money"],
.field-guide-stage:has(#cat-work:checked) .filter-bar label[for="cat-work"],
.field-guide-stage:has(#cat-travel:checked) .filter-bar label[for="cat-travel"],
.field-guide-stage:has(#cat-resets:checked) .filter-bar label[for="cat-resets"],
.field-guide-stage:has(#cat-peer:checked) .filter-bar label[for="cat-peer"],
.field-guide-stage:has(#cat-kids:checked) .filter-bar label[for="cat-kids"] {
  background-color: var(--accent);
  color: var(--cta-ink);
  border-color: var(--accent);
}

.field-guide-stage:has(#cat-all:focus-visible) .filter-bar label[for="cat-all"],
.field-guide-stage:has(#cat-house:focus-visible) .filter-bar label[for="cat-house"],
.field-guide-stage:has(#cat-money:focus-visible) .filter-bar label[for="cat-money"],
.field-guide-stage:has(#cat-work:focus-visible) .filter-bar label[for="cat-work"],
.field-guide-stage:has(#cat-travel:focus-visible) .filter-bar label[for="cat-travel"],
.field-guide-stage:has(#cat-resets:focus-visible) .filter-bar label[for="cat-resets"],
.field-guide-stage:has(#cat-peer:focus-visible) .filter-bar label[for="cat-peer"],
.field-guide-stage:has(#cat-kids:focus-visible) .filter-bar label[for="cat-kids"] {
  outline: 3px solid var(--accent);
  outline-offset: 2px;
}

.lifelines-grid {
  display: grid;
  gap: var(--space-lg);
  align-items: stretch;
}

.lifeline-card {
  background-color: var(--card);
  border: 1px solid var(--border);
  border-radius: var(--radius-sm);
  padding: var(--space-lg);
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  gap: var(--space-md);
}

.lifeline-head {
  padding-bottom: var(--space-md);
  border-bottom: 1px solid var(--border);
  display: flex;
  flex-direction: column;
  gap: var(--space-xs);
}

.catch-box {
  background-color: var(--inset);
  border: 1px solid var(--border-subtle);
  border-radius: var(--radius-sm);
  padding: var(--space-md);
  display: flex;
  flex-direction: column;
  gap: var(--space-xs);
}

.status-stamp {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 4px 10px;
  border-radius: var(--radius-full);
  border: 1px solid currentColor;
  font-family: var(--font-body);
  font-size: 0.75rem;
  font-weight: 600;
  letter-spacing: 0.04em;
  text-transform: uppercase;
}

.status-open { color: var(--status-open); }
.status-waitlist_seasonal { color: var(--status-waitlist); }
.status-paused { color: var(--status-paused); }
.status-verify_on_site { color: var(--status-verify); }

.field-guide-stage:has(#cat-house:checked) .lifeline-card:not([data-category="house_and_meals"]),
.field-guide-stage:has(#cat-money:checked) .lifeline-card:not([data-category="money_and_bills"]),
.field-guide-stage:has(#cat-work:checked) .lifeline-card:not([data-category="work_and_legal"]),
.field-guide-stage:has(#cat-travel:checked) .lifeline-card:not([data-category="travel_and_flights"]),
.field-guide-stage:has(#cat-resets:checked) .lifeline-card:not([data-category="resets_and_retreats"]),
.field-guide-stage:has(#cat-peer:checked) .lifeline-card:not([data-category="peer_low_pressure"]),
.field-guide-stage:has(#cat-kids:checked) .lifeline-card:not([data-kids="true"]) {
  display: none;
}

/* Analog Field Recorder Resets */
.recorder-card {
  max-width: var(--measure-max);
  background-color: var(--card);
  border: 1px solid var(--border);
  border-radius: var(--radius-md);
  padding: var(--space-lg);
  display: flex;
  flex-direction: column;
  gap: var(--space-md);
}

.recorder-header {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: var(--space-sm);
  padding-bottom: var(--space-md);
  border-bottom: 1px solid var(--border);
}

.recorder-deck {
  background-color: var(--inset);
  border: 1px solid var(--border-subtle);
  border-radius: var(--radius-sm);
  padding: var(--space-md);
  display: flex;
  flex-direction: column;
  gap: var(--space-sm);
}

.recorder-audio {
  width: 100%;
  min-height: 44px;
}

.pacer-track {
  position: relative;
  height: 12px;
  width: 100%;
  border-radius: var(--radius-full);
  background-color: var(--card);
  border: 1px solid var(--border);
  overflow: hidden;
}

.pacer-fill {
  height: 100%;
  width: 100%;
  border-radius: var(--radius-full);
  background-color: var(--accent-alt);
  transform-origin: left center;
  transform: scaleX(0.5);
}

.pacer-ticks {
  position: absolute;
  inset: 0;
  pointer-events: none;
}

.pacer-tick {
  position: absolute;
  top: 0;
  bottom: 0;
  width: 2px;
  background-color: var(--ink);
  opacity: 0.28;
  transform: translateX(-1px);
}

$pacerTickRules
@keyframes breath-track {
  0%, 100% { transform: scaleX(0.28); }
  45% { transform: scaleX(0.92); }
}

$pacerKeyframes
@media (prefers-reduced-motion: no-preference) {
  .pacer-fill {
    animation: breath-track 8s cubic-bezier(0.42, 0, 0.58, 1) infinite;
  }
$pacerDurationRules}

.pause-text-off {
  display: inline;
}

.pause-text-on {
  display: none;
}

.pacer-pause-label {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  min-height: 48px;
  padding: 8px 14px;
  border-radius: var(--radius-full);
  border: 1px solid var(--border);
  background-color: var(--card);
  color: var(--ink);
  font-family: var(--font-mono);
  font-size: 0.75rem;
  font-weight: 500;
  cursor: pointer;
}

#pause-all-pacers:focus-visible + label[for="pause-all-pacers"] {
  outline: 3px solid var(--accent);
  outline-offset: 2px;
}

#pause-all-pacers:checked + label[for="pause-all-pacers"] {
  background-color: var(--accent);
  border-color: var(--accent);
  color: var(--cta-ink);
}

#pause-all-pacers:checked + label[for="pause-all-pacers"] .pause-text-off,
.pacer-pause-input:checked ~ .pacer-controls .pacer-pause-label .pause-text-off {
  display: none;
}

#pause-all-pacers:checked + label[for="pause-all-pacers"] .pause-text-on,
.pacer-pause-input:checked ~ .pacer-controls .pacer-pause-label .pause-text-on {
  display: inline;
}

#pause-all-pacers:checked ~ div .pacer-fill,
.field-guide-stage:has(#pause-all-pacers:checked) .pacer-fill {
  animation-play-state: paused;
}

#pause-all-pacers:checked ~ div .pacer-pause-label,
.field-guide-stage:has(#pause-all-pacers:checked) .pacer-pause-label {
  opacity: 0.5;
  pointer-events: none;
}

.pacer-pause-input:focus-visible ~ .pacer-controls .pacer-pause-label {
  outline: 3px solid var(--accent);
  outline-offset: 2px;
}

.pacer-pause-input:checked ~ .pacer-track .pacer-fill {
  animation-play-state: paused;
}

.pacer-pause-input:checked ~ .pacer-controls .pacer-pause-label {
  background-color: var(--accent);
  border-color: var(--accent);
  color: var(--cta-ink);
}

.pacer-controls {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: var(--space-sm);
}

@media (prefers-reduced-motion: reduce) {
  .pacer-fill {
    animation: none;
    transform: scaleX(0.5);
  }
  #pause-all-pacers,
  .pacer-pause-input,
  .pacer-pause-label,
  .master-pause-pill {
    display: none;
  }
}

.recorder-notes-grid {
  display: grid;
  gap: var(--space-sm);
}

.mechanism-box {
  background-color: var(--inset);
  border-radius: var(--radius-sm);
  padding: var(--space-md);
  display: flex;
  flex-direction: column;
  gap: var(--space-xs);
}

/* Boundary Shield 3-column grid */
.shield-grid {
  display: grid;
  gap: var(--space-md);
}

.shield-card {
  background-color: var(--card);
  border: 1px solid var(--border);
  border-radius: var(--radius-sm);
  padding: var(--space-md);
  display: flex;
  flex-direction: column;
  gap: var(--space-sm);
}

.shield-script {
  background-color: var(--inset);
  border-radius: var(--radius-sm);
  padding: var(--space-sm) var(--space-md);
  white-space: normal;
  margin: 0;
  font-family: var(--font-body);
  font-size: 0.875rem;
  line-height: 1.55;
  color: var(--ink);
}

/* Ex Libris Double-Bordered Letterpress Bookplate (/about) */
.bookplate-outer {
  background-color: var(--card);
  border: 1px solid var(--border);
  border-radius: var(--radius-xs);
  padding: var(--space-sm);
}

.bookplate-inner {
  border: 1px solid var(--border);
  padding: var(--space-xl) var(--space-lg);
  display: flex;
  flex-direction: column;
  align-items: center;
  text-align: center;
  gap: var(--space-md);
}

.bookplate-rule {
  width: 64px;
  border-top: 1px solid var(--accent);
}

.two-col-grid {
  display: grid;
  gap: var(--space-md);
}

/* 4-column Newspaper Colophon Footer */
.colophon-footer {
  background-color: var(--dock);
  border-top: 1px solid var(--border);
  margin-top: var(--space-xl);
}

.colophon-grid {
  max-width: var(--container-max);
  margin: 0 auto;
  padding: var(--space-xl) var(--page-margin);
  display: grid;
  gap: var(--space-lg);
}

.colophon-link {
  font-family: var(--font-body);
  font-size: 0.875rem;
  color: var(--ink-secondary);
  text-decoration: underline;
  text-underline-offset: 4px;
}

.colophon-link:hover {
  color: var(--accent);
}

.cta-row {
  display: flex;
  flex-wrap: wrap;
  gap: var(--space-sm);
}

/* Responsive Breakpoints */
@media (max-width: 639px) {
  .masthead-nav .nav-link {
    background-color: var(--card);
    border: 1px solid var(--border);
    border-radius: var(--radius-sm);
    justify-content: center;
    text-align: center;
  }
  .masthead-nav .nav-support-pill {
    border-radius: var(--radius-sm);
    border-color: color-mix(in srgb, var(--accent-alt) 55%, var(--border));
  }
  .masthead-nav .nav-link[aria-current="page"] {
    border: 2px solid var(--accent);
    font-weight: 700;
    color: var(--accent);
  }
}

@media (min-width: 640px) {
  .two-col-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
  .recorder-notes-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
  .colophon-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}

@media (min-width: 768px) {
  .text-display-lg {
    font-size: 3.25rem;
    line-height: 1.1;
    letter-spacing: -0.02em;
  }
  .text-display-md {
    font-size: 2.5rem;
    line-height: 1.15;
    letter-spacing: -0.015em;
  }
  .masthead-inner {
    flex-direction: row;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    padding: var(--space-md) var(--page-margin);
    gap: var(--space-md);
  }
  .masthead-brand-row {
    justify-content: flex-start;
    gap: var(--space-md);
  }
  .masthead-wordmark {
    font-size: 1.875rem;
  }
  .masthead-subline {
    font-size: 0.9375rem;
  }
  .masthead-dateline {
    font-size: 0.75rem;
    border-left: 1px solid var(--border);
    padding-left: var(--space-md);
  }
  .masthead-nav {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-sm);
  }
  .nav-link {
    min-height: 48px;
    padding: var(--space-xs) var(--space-md);
    font-size: 0.875rem;
  }
  .dispatch-card {
    padding: var(--space-xl);
  }
  .drop-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
  .lifelines-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
  .shield-grid {
    grid-template-columns: repeat(3, minmax(0, 1fr));
  }
}

@media (min-width: 1024px) {
  .newspaper-grid {
    grid-template-columns: repeat(12, minmax(0, 1fr));
  }
  .lead-column {
    grid-column: span 8;
  }
  .rail-column {
    grid-column: span 4;
  }
  .colophon-grid {
    grid-template-columns: repeat(4, minmax(0, 1fr));
  }
}

@media print {
  :root {
    --canvas: ${day.canvas};
    --card: ${day.card};
    --inset: ${day.inset};
    --dock: ${day.dock};
    --sheet: ${day.sheet};
    --ink: ${day.primaryText};
    --ink-secondary: ${day.secondaryText};
    --border: ${day.controlBorder};
    --border-subtle: ${day.controlBorder};
    --accent: ${day.accentPrimary};
    --accent-alt: ${day.accentSecondary};
    --cta-ink: ${day.primaryCtaText};
    --status-open: ${day.statusOpen};
    --status-waitlist: ${day.statusWaitlist};
    --status-paused: ${day.statusPaused};
    --status-verify: ${day.statusVerify};
  }
  .no-print,
  .site-masthead,
  .skip-link,
  .filter-sticky,
  .cta-row {
    display: none;
  }
  body {
    background: ${day.card};
    color: ${day.primaryText};
  }
  .page-main,
  .page-main-narrow {
    max-width: none;
    padding: 0;
  }
  details > :not(summary),
  .disclosure-body {
    display: flex;
  }
  details::details-content {
    content-visibility: visible;
    block-size: auto;
    display: block;
  }
  .dispatch-card a[href^="http"]::after,
  .drop-grid a[href^="http"]::after,
  .lifeline-card a[href^="http"]::after,
  .recorder-card a[href^="http"]::after {
    content: " (" attr(href) ")";
    font-family: var(--font-mono);
    font-size: 0.72rem;
    word-break: break-all;
  }
  .lifeline-card .btn-primary,
  .lifeline-card .btn-secondary {
    display: inline-flex;
  }
  .dispatch-card,
  .paper-card,
  .lifeline-card,
  .recorder-card,
  .bookplate-outer {
    break-inside: avoid;
    border-color: ${day.secondaryText};
  }
}

@media (forced-colors: active) {
  .lens-pill,
  .filter-pill,
  .pacer-pause-label,
  .evidence-seg,
  .pacer-track {
    forced-color-adjust: none;
    border: 2px solid ButtonText;
    background-color: Canvas;
    color: CanvasText;
  }
  #lens-both:checked ~ .lens-bar label[for="lens-both"],
  #lens-treatment:checked ~ .lens-bar label[for="lens-treatment"],
  #lens-beside:checked ~ .lens-bar label[for="lens-beside"],
  #cat-all:checked ~ .filter-bar label[for="cat-all"],
  #cat-house:checked ~ .filter-bar label[for="cat-house"],
  #cat-money:checked ~ .filter-bar label[for="cat-money"],
  #cat-work:checked ~ .filter-bar label[for="cat-work"],
  #cat-travel:checked ~ .filter-bar label[for="cat-travel"],
  #cat-resets:checked ~ .filter-bar label[for="cat-resets"],
  #cat-peer:checked ~ .filter-bar label[for="cat-peer"],
  #cat-kids:checked ~ .filter-bar label[for="cat-kids"],
  #pause-all-pacers:checked + label[for="pause-all-pacers"],
  .pacer-pause-input:checked ~ .pacer-controls .pacer-pause-label {
    forced-color-adjust: none;
    background-color: Highlight;
    color: HighlightText;
    border-color: Highlight;
    outline: 3px double CanvasText;
    outline-offset: 2px;
  }
  .evidence-seg-filled,
  .pacer-fill {
    forced-color-adjust: none;
    background-color: Highlight;
    border-color: Highlight;
  }
  :focus-visible,
  #lens-both:focus-visible ~ .lens-bar label[for="lens-both"],
  #lens-treatment:focus-visible ~ .lens-bar label[for="lens-treatment"],
  #lens-beside:focus-visible ~ .lens-bar label[for="lens-beside"],
  #cat-all:focus-visible ~ .filter-bar label[for="cat-all"],
  #cat-house:focus-visible ~ .filter-bar label[for="cat-house"],
  #cat-money:focus-visible ~ .filter-bar label[for="cat-money"],
  #cat-work:focus-visible ~ .filter-bar label[for="cat-work"],
  #cat-travel:focus-visible ~ .filter-bar label[for="cat-travel"],
  #cat-resets:focus-visible ~ .filter-bar label[for="cat-resets"],
  #cat-peer:focus-visible ~ .filter-bar label[for="cat-peer"],
  #cat-kids:focus-visible ~ .filter-bar label[for="cat-kids"],
  #pause-all-pacers:focus-visible + label[for="pause-all-pacers"],
  .pacer-pause-input:focus-visible ~ .pacer-controls .pacer-pause-label {
    outline: 3px solid CanvasText;
    outline-offset: 3px;
  }
}
''';
}

String _formatCycleSeconds(int ms) {
  final secs = ms / 1000.0;
  final fixed = secs.toStringAsFixed(2);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}
