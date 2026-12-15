# 0003: The website is static Jaspr with zero JavaScript

- Status: accepted
- Date: 2026-12-15

## Context

The website must be fast, accessible, private (no tracking, no cookies) and safe under a content security policy of `script-src 'none'`. It must share copy, palette and type with the rest of the project.

## Decision

Build the site with Jaspr in static mode, in Dart, generating plain HTML and CSS at build time. Interactive touches (the comfort settings preview) use HTML form controls and CSS only.

## Consequences

- Zero JavaScript means a strict policy, nothing to track with, and nothing to break.
- The site lives in the same workspace and can share constants with the app.
- Jaspr is a smaller project than the large JavaScript frameworks; if it ever stalls, the output is plain HTML that any generator can reproduce.

## Alternatives considered

- Flutter web: ships a large JavaScript and WebAssembly runtime, cannot meet `script-src 'none'`, and is weaker for text-first accessibility.
- A JavaScript static site generator: a second language and toolchain for little gain.
