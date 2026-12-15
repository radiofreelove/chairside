# 0005: Gemini through an in-repo client with a spend guard

- Status: accepted
- Date: 2026-12-15

## Context

Drafting needs a capable, inexpensive model with batch pricing and JSON output. The owner set a hard ceiling of $40 a month and wants spend to be as close to zero as practical. Google's official Dart SDK for Gemini is deprecated (search summary, unverified), and the project needs only a few REST calls.

Google's Gemini API Additional Terms of Service (effective 23 March 2026, opened 15 December 2026 at https://aistudio.google.com/docs/terms) say: "You may not use the Services in clinical practice, to provide medical advice, or in any manner that is overseen by or requires clearance or approval from a medical device regulatory agency." Chairside drafts general research news for a human editor; it gives no individual advice.

## Decision

- Use the paid Gemini Developer API: Flash-Lite for triage and fact-checking, Flash for drafting, both through the Batch API at half price.
- Call it through `packages/chairside_gemini`, a small REST client in this repository.
- Check every call with `SpendGuard` first: scheduled work pauses at $25 a month, everything stops at $30. Google's project spend cap is set to $40 and Cloud Billing alerts fire at $10, $20 and $30.
- Keep model IDs and prices in `config/gemini_models.json`, overestimated until verified.
- The owner reviewed the medical-use clause and accepted it on 15 December 2026.

## Consequences

- No third-party SDK to track; the client is small enough to read in one sitting and fully tested.
- The guard depends on accurate prices and a correct ledger; both are reconciled with Cloud Billing monthly.
- The client is model-agnostic at its edges, so another provider could be added behind the same guard if terms or prices change.

## Alternatives considered

- The deprecated SDK: no future fixes.
- The Firebase AI SDK: brings Firebase into the project, which the privacy rules forbid.
- No AI at all: the editor would write every story from scratch, which does not scale to a daily edition for one person.
