# Gemini and the budget

Gemini writes first drafts and helps check them. It never publishes, never sees reader data, and never runs without the spend guard's permission. Everything here is implemented in `packages/chairside_gemini` and configured in `config/gemini_models.json`.

## Model roles

| Role | Config key | Default model | Mode |
| --- | --- | --- | --- |
| Triage | `triage` | `gemini-flash-lite-latest` | Batch |
| Draft | `draft` | `gemini-flash-latest` | Batch |
| Fact-check | `fact_check` | `gemini-flash-lite-latest` | Batch |
| Smoke test | `smoke` | `gemini-flash-lite-latest` | Single call |

The `-latest` aliases follow Google's newest model in each tier, which is convenient in Phase 0 but can change behavior without notice. In Phase 3, each role is pinned to an exact model ID taken from `gemini_smoke --list-models`, and changing a model becomes a reviewed one-line edit.

## Prices

Prices are in US dollars per million tokens, in the `pricing` section of `config/gemini_models.json`. Thinking tokens are billed as output. Batch calls get the `batch_discount` (0.5, half price).

**The current figures are unverified placeholders.** Google's pricing page could not be opened directly when this repository was created, so the figures came from search summaries (checked 15 December 2026) and were set deliberately high, to cover the most expensive model each alias might point to:

| Model entry | Input | Output | Reason for the figure |
| --- | --- | --- | --- |
| `gemini-flash-lite-latest` | $0.30 | $2.50 | Above the $0.25 and $1.50 reported for 3.1 Flash-Lite |
| `gemini-flash-latest` | $1.50 | $9.00 | Matches the highest Flash price reported ($1.50 and $9.00 for 3.5 Flash) |
| Any other model (fallback) | $4.00 | $18.00 | Pro tier long-context price, the highest reported |

Overestimates make the guard stop early rather than late. Before Phase 3, the figures are checked on https://ai.google.dev/gemini-api/docs/pricing, corrected, and `verified` is set to `true` with a new `checked_on` date.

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

The guard checks the month's recorded spend plus the call's worst-case estimate (input tokens counted with the free `countTokens` call, output at its maximum) before every call. In Phase 0 the month-to-date figure is passed in by hand (`--month-to-date-usd`); from Phase 3 it comes from the `ai_ledger` table, and the monthly check reconciles the ledger with Cloud Billing.

## Projected spend

The plan assumes 60 candidates a day reach triage, 12 are drafted and fact-checked, and the editor asks for 5 redrafts a day. At the reported list prices, with batch discounts:

| Job | Low estimate | High estimate |
| --- | --- | --- |
| Triage, Flash-Lite batch | $0.99 | $1.44 |
| Draft, Flash batch | $2.34 | $7.02 |
| Fact-check, Flash-Lite batch | $0.85 | $1.22 |
| Editor redrafts, Flash | $1.95 | $5.85 |
| Embeddings for dedupe | $0.15 | $0.15 |
| **Total per month** | **$6.29** | **$15.68** |

These come from search-summary prices and will be recomputed with verified prices in Phase 3.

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
GEMINI_API_KEY=... dart run chairside_gemini:gemini_smoke --model gemini-flash-latest --month-to-date-usd 3.20
```

## Key handling

- The key lives in the `GEMINI_API_KEY` GitHub secret and in the owner's local environment, nowhere else.
- The key is restricted in Google Cloud to the Generative Language API, in a project used for nothing but Chairside.
- The client sends it in the `x-goog-api-key` header, never in a URL, and replaces it with `[redacted]` in any error text.
- `tools/repo_check` fails CI if anything shaped like a Google API key is committed.

## Terms of use

Google's Gemini API terms restrict use "in clinical practice, to provide medical advice" (search summary, unverified wording). Chairside drafts general research news for a human editor and gives no individual advice. The owner reviewed this and accepted it on 15 December 2026; see [decision 0005](decisions/0005-gemini-with-spend-guard.md). The same terms require API users to be 18 or older.

## The Gemini Ultra plan

A Google AI Ultra plan may include Google Cloud credits. Reports disagree on what it includes for developers (all search summaries, unverified): one Google post says Ultra carries $100 a month in Google Cloud credits; newer listings show a $99.99 tier with $40 in credits and a $199.99 tier with $100; a December 2026 report says the credits can be claimed in AI Studio for Gemini API use after a $5 prepayment.

What this means for Chairside:

- **If the credit can be applied to the Chairside Cloud project's billing account,** it would likely cover the whole projected Gemini bill. Claiming it is an owner step in [setup/accounts.md](setup/accounts.md). The spend guard limits stay the same either way, because credits can lapse or change.
- **Useful for the owner's own work, outside the pipeline:** Deep Research and NotebookLM for background reading on a story before approving it; Google's coding agents as a second reviewer on pull requests if wanted; image tools for website illustrations (the app icon is drawn separately and must contain no generated medical imagery).
- **Not useful:** video tools do not help with App Store previews, which must show the app itself.
- **Not allowed:** consumer Gemini apps must never be given reader data. There is none to give, by design.
