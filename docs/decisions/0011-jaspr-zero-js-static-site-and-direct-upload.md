# A website without scripts, built and published in Dart

- Status: accepted
- Date: 2026-12-23

## Context

The website has to say how Chairside works and prove that it means it. A page that promises no tracking should not load a single script. It also has to work on old phones, with large text, and without a mouse.

## Decision

- **Jaspr 0.23.5** builds plain HTML from Dart components, with the same colors, texts, and limits as the app.
- **No scripts at all.** The header `script-src 'none'` makes the browser enforce it.
- **The sample phone on the front page** works with form controls and CSS alone: themes, text size, hand, topics, and study notes.
- **One command publishes it.** `deploy-site` uploads the files through Cloudflare's Direct Upload API and then compares every live page with the build, byte by byte.

Tests read every built page: headings, labels, links, contrast, house style, and the absence of scripts and inline styles.

## Consequences

- There is nothing to track with, and nothing that can break in an old browser.
- If a Cloudflare setting ever adds a script to the pages, the check after publishing fails.
- Interactive ideas have to work without scripts, or they are left out.
- Jaspr is young. The build uses a small part of it, and a change of tool would leave the components and tests mostly usable.

## Alternatives considered

- **A JavaScript generator such as Astro.** Mature and pleasant, but it brings Node.js and a second language for the shared facts.
- **Hand-written HTML.** Eight pages would be possible, but the numbers on them come from code, and so do the sample stories.
- **Wrangler for publishing.** It is the usual tool, and it would be the only reason to install Node.js.
