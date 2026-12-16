# Gemini and the budget

Gemini writes first drafts and helps check them. It never publishes, never sees reader data, and never runs without the spend guard's permission. Everything here is implemented in `packages/chairside_gemini` and configured in `config/gemini_models.json`.

## Model roles

| Role | Config key | Default model | Mode |
| --- | --- | --- | --- |
| Triage | `triage` | `gemini-3.5-flash-lite` | Batch |
| Draft | `draft` | `gemini-3.8-flash` | Batch |
| Fact-check | `fact_check` | `gemini-3.5-flash-lite` | Batch |
| Smoke test | `smoke` | `gemini-3.5-flash-lite` | Single call |

Each role is pinned to an exact, stable model code. Google's `-latest` aliases (used in Phase 0) are swapped to each new release with two weeks' notice by email, which could change behavior and price without a change here, so they are no longer used. Changing a model is a reviewed one-line edit in `config/gemini_models.json` with its price.

Google's models page (opened 15 December 2026) lists 3.5 Flash-Lite as its most cost-effective current Flash-Lite model and 3.8 Flash as its most capable Flash model. Gemini 4 Hydrogen costs the same as 3.8 Flash from January 2027 and is the first alternative to try for drafting if drafts disappoint (option).

## Prices

Prices are in US dollars per million tokens, in the `pricing` section of `config/gemini_models.json`. Thinking tokens are billed as output. Batch calls get the `batch_discount` (0.5, half price).

**Verified on 15 December 2026** on Google's pricing page, https://aistudio.google.com/docs/pricing (the old ai.google.dev address now redirects there). Paid tier, per million tokens:

| Model entry | Input | Output | Batch input | Batch output | Notes |
| --- | --- | --- | --- | --- | --- |
| `gemini-3.5-flash-lite` | $0.30 | $2.50 | $0.15 | $1.25 | |
| `gemini-3.8-flash` | $1.50 | $7.50 | $0.75 | $3.75 | Listed at half these prices through 31 December 2026; the January 2027 prices are used so estimates never run low |
| Any other model (fallback) | $4.00 | $20.00 | | | Gemini 4 Carbon, the most expensive text model listed |

The batch prices on the page are exactly half the standard ones, which is the `batch_discount` of 0.5. Recheck the page whenever a model changes, and at least every three months; update `checked_on` each time.

### How cost is estimated

```text
cost (micro-dollars) = ceil((prompt_tokens * input_price + (output_tokens + thinking_tokens) * output_price) * (batch ? 0.5 : 1))
```

A price in dollars per million tokens is the same number as a price in micro-dollars per token, so the arithmetic stays in whole micro-dollars (`int`). Cached prompt tokens are billed at the full input price, which overestimates slightly.

## Four layers of protection

| Layer | Limit | What happens |
| --- | --- | --- |
| 1. Code ledger | $25 a month | Scheduled batches stop. Editor redraft requests still run. |
| 2. Code hard stop | $30 a month | No call of any kind until the 1st of the next month (UTC). |
| 3. Google AI Studio project spend cap | $40 a month | Google stops serving the project. Google labels this feature experimental and warns that charges can run past it during a reporting delay of about 10 minutes, and that batch jobs can overshoot it (search summary, unverified). That is why it is the backstop, not the plan. |
| 4. Cloud Billing budget alerts | $10, $20, $30 | Emails to the owner. Alerts never stop spending by themselves. |

The owner confirmed layers 3 and 4 on 15 December 2026, and also set a $38 spend cap in the Google Cloud console, so Google's own limits now sit at $38 and $40. Layers 1 and 2 stay well below both.

The guard checks the month's recorded spend plus the call's worst-case estimate before every call. The smoke test counts its input with the free `countTokens` call. The nightly batches estimate input at one token for every three characters of prompt, instructions and schema (English runs nearer four, so this errs high) and assume every request uses its whole output allowance, thinking included. Batches that were sent but not yet collected count against the month too. In Phase 0 the month-to-date figure is passed in by hand (`--month-to-date-usd`); from Phase 3 the nightly run reads it from the desk (`ai_spend_month_to_date_micros`, the sum of the `ai_ledger` table for the UTC month), and the monthly check reconciles the ledger with Cloud Billing.

## Batch settings

Every nightly call is a Batch API request with JSON output constrained by a schema (`toResponseSchema` converts `responseJsonSchema` into Gemini's OpenAPI 3.0 `responseSchema` field so both `generateContent` and Batch API requests accept it). The first scheduled run sent the schema as `responseJsonSchema`, and all 12 draft answers came back complete but without the required `self_scores` object, so the batch had not applied it. Google's `v1beta` discovery document (revision 20261216, read on 16 December 2026) lists `responseSchema` and the JSON Schema field as deprecated in favor of `generationConfig.responseFormat` (`text.mimeType` and `text.schema`), and Google's batch guide still shows `responseSchema` in its structured output example. Whether a batch applies `responseSchema` to these models is not yet confirmed by a live run (unverified). If it does not, the run fails with the reason and no candidate loses an attempt ([decision 0015](decisions/0015-unreadable-batch-fails-the-run.md)). Thinking levels were checked against Google's thinking guide on 15 December 2026: 3.5 Flash-Lite supports `minimal` (its default) to `high`; 3.8 Flash supports `low`, `medium` (its default) and `high`, not `minimal`.

| Step | Model | Thinking | Output allowance | Worst case per request |
| --- | --- | --- | --- | --- |
| Triage | `gemini-3.5-flash-lite` | `minimal` | 512 tokens | $0.0016 |
| Draft | `gemini-3.8-flash` | `low` | 4,096 tokens | $0.0203 |
| Fact-check | `gemini-3.5-flash-lite` | `low` | 4,096 tokens | $0.0061 |

The worst case is for a candidate with the most public text the pipeline keeps (12,000 characters) and a full registry record, at batch prices. A test in `tools/pipeline/test/ai_test.dart` fails if a prompt or schema change pushes any of these past the figures above.

## Projected spend

The plan assumes 60 candidates a day reach triage, 12 are drafted and fact-checked, and, from Phase 4, the editor asks for 5 redrafts a day. Token counts per call are estimates (inference) and include thinking tokens: triage 2,000 to 3,000 in and 200 to 300 out; draft and redraft 4,000 to 8,000 in and 1,200 to 2,500 out; fact-check 5,000 to 7,000 in and 600 to 1,000 out. At the verified prices above (January 2027 prices for 3.8 Flash), for a 30-day month:

| Job | Calls a month | Low estimate | High estimate |
| --- | --- | --- | --- |
| Triage, 3.5 Flash-Lite batch | 1,800 | $0.99 | $1.49 |
| Draft, 3.8 Flash batch | 360 | $2.70 | $5.54 |
| Fact-check, 3.5 Flash-Lite batch | 360 | $0.54 | $0.83 |
| Editor redrafts, 3.8 Flash (`CallKind.editorRequest`, allowed between $25 and $30; Phase 4) | 150 | $2.25 | $4.61 |
| **Total per month** | | **$6.48** | **$12.47** |

Shadow mode in Phase 3 has no redrafts, so it should cost about $4 to $8 a month. Even if every request used its whole output allowance, 60 triage calls and 12 drafts with fact-checks a day would cost about $0.41 a day, or $12.30 a month, still under the $25 pause. Those counts are enforced in code as daily limits across the full run and its follow-ups (see [editorial-pipeline.md](editorial-pipeline.md#the-desk-is-the-pipelines-memory)). Deduplication uses study identifiers in code, so no embedding calls are planned. The `ai_ledger` table records the real figures from the first nightly run on, and the Phase 3 gate compares them with Cloud Billing.

## The smoke test

`bin/gemini_smoke.dart` makes one call that costs a fraction of a cent:

1. Reads `GEMINI_API_KEY` from the environment (never from a file or argument).
2. Loads `config/gemini_models.json`.
3. Counts the prompt's tokens (free).
4. Asks the spend guard, as a `smokeTest` call, with the worst-case estimate.
5. Sends a fixed 13-word prompt with a 256-token output limit.
6. Prints the reply, tokens, estimated cost and a JSON ledger line, and writes a table to the GitHub job summary.

Exit codes: 0 success, 1 API or network error, 2 usage or config error, 3 refused by the guard. Run it locally or with the "Gemini smoke test" workflow in the Actions tab.

```sh
GEMINI_API_KEY=... dart run chairside_gemini:gemini_smoke
GEMINI_API_KEY=... dart run chairside_gemini:gemini_smoke --list-models
GEMINI_API_KEY=... dart run chairside_gemini:gemini_smoke --model gemini-3.8-flash --month-to-date-usd 3.20
```

## Key handling

- The key lives in the `GEMINI_API_KEY` GitHub secret and in the owner's local environment, nowhere else.
- The key is restricted in Google Cloud to the Generative Language API, in a project used for nothing but Chairside.
- The client sends it in the `x-goog-api-key` header, never in a URL, and replaces it with `[redacted]` in any error text.
- `tools/repo_check` fails CI if anything shaped like a Google API key is committed.

## Terms of use

Google's Gemini API Additional Terms of Service (effective 23 March 2026, opened 15 December 2026 at https://aistudio.google.com/docs/terms) say: "You may not use the Services in clinical practice, to provide medical advice, or in any manner that is overseen by or requires clearance or approval from a medical device regulatory agency." Chairside drafts general research news for a human editor and gives no individual advice. The owner reviewed this and accepted it on 15 December 2026; see [decision 0005](decisions/0005-gemini-with-spend-guard.md). The same terms require API users to be 18 or older.

## The Gemini Ultra plan

A Google AI Ultra plan may include Google Cloud credits. Reports disagree on what it includes for developers (all search summaries, unverified): one Google post says Ultra carries $100 a month in Google Cloud credits; newer listings show a $99.99 tier with $40 in credits and a $199.99 tier with $100; a December 2026 report says the credits can be claimed in AI Studio for Gemini API use after a $5 prepayment.

What this means for Chairside:

- **If the credit can be applied to the Chairside Cloud project's billing account,** it would likely cover the whole projected Gemini bill. Claiming it is an owner step in [setup/accounts.md](setup/accounts.md). The spend guard limits stay the same either way, because credits can lapse or change.
- **Useful for the owner's own work, outside the pipeline:** Deep Research and NotebookLM for background reading on a story before approving it; Google's coding agents as a second reviewer on pull requests if wanted; image tools for website illustrations (the app icon is drawn separately and must contain no generated medical imagery).
- **Not useful:** video tools do not help with App Store previews, which must show the app itself.
- **Not allowed:** consumer Gemini apps must never be given reader data. There is none to give, by design.
