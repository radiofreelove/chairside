import 'package:chairside_core/chairside_core.dart';

/// Generates the external stylesheet (`/assets/styles.css`) from [tokens].
///
/// Zero inline styles are emitted into HTML so strict CSP (`style-src 'self'`)
/// and `script-src 'none'` pass cleanly.
String generateSiteStylesheet(DesignTokens tokens) {
  final day = tokens.palettes['daylight']!;
  final eve = tokens.palettes['evening']!;
  final dayHc = tokens.palettes['daylight_high_contrast']!;
  final eveHc = tokens.palettes['evening_high_contrast']!;

  return '''
@font-face {
  font-family: "Newsreader";
  src: url("/fonts/Newsreader-Variable.woff2") format("woff2");
  font-weight: 200 800;
  font-display: swap;
}

@font-face {
  font-family: "Plus Jakarta Sans";
  src: url("/fonts/PlusJakartaSans-Variable.woff2") format("woff2");
  font-weight: 200 800;
  font-display: swap;
}

@font-face {
  font-family: "JetBrains Mono";
  src: url("/fonts/JetBrainsMono-Variable.woff2") format("woff2");
  font-weight: 100 800;
  font-display: swap;
}

:root {
  --canvas: ${day.canvas};
  --card: ${day.card};
  --inset: ${day.inset};
  --dock: ${day.dock};
  --sheet: ${day.sheet};
  --ink: ${day.primaryText};
  --ink-secondary: ${day.secondaryText};
  --border: ${day.controlBorder};
  --accent: ${day.accentPrimary};
  --accent-alt: ${day.accentSecondary};
  --cta-ink: ${day.primaryCtaText};
  --status-open: ${day.statusOpen};
  --status-waitlist: ${day.statusWaitlist};
  --status-paused: ${day.statusPaused};
  --status-verify: ${day.statusVerify};
  --font-display: "Newsreader", Georgia, serif;
  --font-body: "Plus Jakarta Sans", -apple-system, sans-serif;
  --font-mono: "JetBrains Mono", ui-monospace, monospace;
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
    --accent: ${eveHc.accentPrimary};
    --accent-alt: ${eveHc.accentSecondary};
    --cta-ink: ${eveHc.primaryCtaText};
    --status-open: ${eveHc.statusOpen};
    --status-waitlist: ${eveHc.statusWaitlist};
    --status-paused: ${eveHc.statusPaused};
    --status-verify: ${eveHc.statusVerify};
  }
}

* {
  box-sizing: border-box;
}

body {
  margin: 0;
  background-color: var(--canvas);
  color: var(--ink);
  font-family: var(--font-body);
  font-size: 1rem;
  line-height: 1.6;
}

.skip-link {
  position: absolute;
  left: -9999px;
  top: 0;
  background: var(--accent);
  color: var(--cta-ink);
  padding: 0.75rem 1rem;
  z-index: 100;
}

.skip-link:focus {
  left: 0.5rem;
  top: 0.5rem;
}

.shell {
  max-width: 680px;
  margin: 0 auto;
  padding: 1rem 1.25rem 3rem;
}

.site-header {
  border-bottom: 1px solid var(--border);
  padding: 1rem 0;
  margin-bottom: 1.5rem;
}

.brand {
  font-family: var(--font-display);
  font-size: 1.5rem;
  font-weight: 600;
  color: var(--ink);
  text-decoration: none;
}

.site-nav ul {
  list-style: none;
  padding: 0;
  margin: 0.75rem 0 0;
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}

.site-nav a {
  display: inline-flex;
  align-items: center;
  min-height: 44px;
  padding: 0.25rem 0.65rem;
  border: 1px solid var(--border);
  border-radius: 999px;
  color: var(--ink);
  text-decoration: none;
  font-size: 0.9rem;
}

.site-nav a[aria-current="page"] {
  background: var(--accent);
  border-color: var(--accent);
  color: var(--cta-ink);
}

h1, h2, h3 {
  font-family: var(--font-display);
  line-height: 1.2;
  color: var(--ink);
}

h1 {
  font-size: clamp(1.85rem, 4vw, 3.25rem);
  margin: 0.5rem 0 1rem;
}

h2 {
  font-size: 1.45rem;
  margin: 1.75rem 0 0.75rem;
}

.mono {
  font-family: var(--font-mono);
  font-variant-numeric: tabular-nums;
  font-size: 0.85rem;
}

.card {
  background: var(--card);
  border: 1px solid var(--border);
  border-radius: 14px;
  padding: 1.25rem;
  margin: 1rem 0;
}

.inset {
  background: var(--inset);
  border-left: 3px solid var(--accent);
  border-radius: 8px;
  padding: 0.85rem 1rem;
  margin: 0.85rem 0;
}

.lens-bar,
.filter-bar {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin: 1rem 0;
  border: 0;
  padding: 0;
}

.lens-pill,
.filter-pill {
  display: inline-flex;
  align-items: center;
  min-height: 52px;
  padding: 0 1rem;
  border: 1px solid var(--border);
  border-radius: 999px;
  background: var(--card);
  color: var(--ink);
  cursor: pointer;
}

.lens-pill:has(input:checked),
.filter-pill:has(input:checked) {
  background: var(--accent);
  border-color: var(--accent);
  color: var(--cta-ink);
}

.lens-pill input,
.filter-pill input {
  margin-right: 0.45rem;
}

.meter {
  display: flex;
  gap: 0.35rem;
  list-style: none;
  padding: 0;
  margin: 0.5rem 0;
}

.meter li {
  flex: 1;
  height: 10px;
  border-radius: 999px;
  background: var(--inset);
  border: 1px solid var(--border);
}

.meter li.filled {
  background: var(--accent-alt);
  border-color: var(--accent-alt);
}

.status-pill {
  display: inline-flex;
  align-items: center;
  gap: 0.35rem;
  padding: 0.25rem 0.65rem;
  border-radius: 999px;
  border: 1px solid currentColor;
  font-size: 0.85rem;
  font-weight: 600;
}

.status-open { color: var(--status-open); }
.status-waitlist_seasonal { color: var(--status-waitlist); }
.status-paused { color: var(--status-paused); }
.status-verify_on_site { color: var(--status-verify); }

.lifeline-list .lifeline-card[data-kids="true"] {
  display: none;
}

.directory-wrap:has(#kids-toggle:checked) .lifeline-card[data-kids="true"] {
  display: block;
}

.directory-wrap:has(#cat-house:checked) .lifeline-card:not([data-category="house_and_meals"]),
.directory-wrap:has(#cat-money:checked) .lifeline-card:not([data-category="money_and_bills"]),
.directory-wrap:has(#cat-work:checked) .lifeline-card:not([data-category="work_and_legal"]),
.directory-wrap:has(#cat-travel:checked) .lifeline-card:not([data-category="travel_and_flights"]),
.directory-wrap:has(#cat-resets:checked) .lifeline-card:not([data-category="resets_and_retreats"]),
.directory-wrap:has(#cat-peer:checked) .lifeline-card:not([data-category="peer_low_pressure"]),
.directory-wrap:has(#cat-kids:checked) .lifeline-card:not([data-category="kids_at_home"]) {
  display: none;
}

.directory-wrap:has(#cat-kids:checked) .lifeline-card[data-category="kids_at_home"] {
  display: block;
}

.horizon-track {
  position: relative;
  height: 72px;
  border-radius: 12px;
  background: var(--inset);
  border: 1px solid var(--border);
  display: flex;
  align-items: center;
  justify-content: center;
  overflow: hidden;
  margin: 0.75rem 0;
}

.horizon-bar {
  width: 64px;
  height: 12px;
  border-radius: 999px;
  background: var(--accent-alt);
  animation: horizon-breathe 10s ease-in-out infinite;
}

@keyframes horizon-breathe {
  0%, 100% { transform: scaleX(1); }
  30% { transform: scaleX(2.4); }
  90% { transform: scaleX(1); }
}

@media (prefers-reduced-motion: reduce) {
  .horizon-bar {
    animation: none;
    width: 140px;
  }
}

.cta-row {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem;
  margin: 1rem 0;
}

.cta-link {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-height: 52px;
  padding: 0 1.25rem;
  border-radius: 999px;
  background: var(--accent);
  color: var(--cta-ink);
  text-decoration: none;
  font-weight: 600;
}

.cta-secondary {
  background: var(--card);
  color: var(--ink);
  border: 1px solid var(--border);
}

details {
  margin: 0.75rem 0;
}

summary {
  cursor: pointer;
  min-height: 44px;
  display: flex;
  align-items: center;
  font-weight: 600;
  color: var(--accent);
}

.script-pre {
  background: var(--inset);
  border: 1px solid var(--border);
  border-radius: 8px;
  padding: 0.85rem;
  white-space: pre-wrap;
  overflow-x: auto;
}

.site-footer {
  border-top: 1px solid var(--border);
  margin-top: 2.5rem;
  padding-top: 1rem;
  font-size: 0.9rem;
  color: var(--ink-secondary);
}

@media print {
  .site-header, .site-nav, .skip-link, .cta-row {
    display: none;
  }
  .shell {
    max-width: none;
    padding: 0;
  }
  .card {
    border: 1px solid #444444;
    break-inside: avoid;
  }
}
''';
}
