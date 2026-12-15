# 0008: Only public text reaches a model

- Status: accepted
- Date: 2026-12-15

## Context

Sending text to a model is a form of copying and disclosure. Publisher articles are copyrighted; reader data must never leave the device.

## Decision

- The pipeline sends a model only public-domain text, open-access text whose license allows it, and abstracts. Closed-access full text is never sent.
- Source text is wrapped in a labeled, escaped block and treated by the prompt as untrusted data.
- Non-public source text stored in the desk is purged 14 days after the editorial decision.
- Reader data is never sent to any model; architecturally, none exists outside the device.

## Consequences

- Some stories have less source text to work from; the editor may write those by hand.
- Each source in `config/sources.json` (Phase 3) records its license tier, and the pipeline enforces it.

## Alternatives considered

- Sending full text under fair-use reasoning: legally uncertain and unnecessary for short summaries.
