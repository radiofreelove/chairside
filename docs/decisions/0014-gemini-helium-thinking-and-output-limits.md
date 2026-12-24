# Give Gemini Helium room to finish within the per-call cap

- Status: accepted
- Date: 2026-12-24

## Context

In the Gemini Interactions API, `max_output_tokens` caps thinking tokens and visible output tokens together, and lowering the limit cuts the answer off instead of making the model think more briefly ([Long decode guide](https://aistudio.google.com/docs/long-decode), checked 2026-12-24).

In the first live shadow rehearsal on 2026-12-24, five of nine sorting calls at `low` thinking and `400` output tokens stopped early as `incomplete`, using about 376 thought tokens before the 112-token JSON answer finished. All three card drafts at `medium` thinking and `2,400` output tokens used every one of their 2,400 tokens on thinking and wrote zero output tokens, which tripped the stage breaker.

The per-call spending cap of 50,000 micro-dollars ($0.05) may not go up without the owner's approval.

## Decision

Set `thinking_level` to `low` for both sorting and writing in [`config/ai_models.json`](../../config/ai_models.json).

Raise `max_output_tokens` to `1,600` for sorting and `4,000` for writing, and raise `maxGeminiOutputTokens` in [`request_contract.dart`](../../packages/chairside_core/lib/src/rules/request_contract.dart) to `4,000`.

Keep all four spending caps and all daily call limits unchanged. Even a 24,000-byte repair request reserves 48,000 micro-dollars at worst, inside the 50,000 micro-dollar cap for one call.

## Consequences

- Sorting and writing have room for `low` thinking plus the full JSON answer, while Google still bills only the tokens actually used.
- Writing uses fewer thought tokens at `low` than at `medium`. The 57 rules in code and both cross-company auditors still check every card before it can pass.
- Worst-case reservations before each call are higher (39,000 micro-dollars for a 12,000-byte draft instead of 27,000), and they settle back down to actual token counts as soon as the response arrives.

## Alternatives considered

- **Keep `medium` thinking for writing and raise `max_output_tokens` to `8,000`.** That would reserve more than 50,000 micro-dollars per call and require raising the per-call spending cap.
- **Switch to `minimal` thinking everywhere.** `low` thinking kept sorting accurate on completed calls and costs only a few hundred thought tokens once the ceiling is above 400.
