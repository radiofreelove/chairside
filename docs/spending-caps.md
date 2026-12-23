# Spending caps

Gemini Helium is the only part of Chairside that costs money each month. A normal month should cost between $3 and $10, and code stops it at $15. This page explains every limit between a bug and a bill.

No live run has happened yet, so the normal month is an estimate. [Costs](costs.md) shows how it is made up.

## The unit

All money is counted in whole micro-dollars. One dollar is 1,000,000 micro-dollars. Whole numbers cannot pick up rounding errors, so there are no fractions anywhere in the ledger.

## Four layers

Each layer works even if the others fail. The first three are in this repository. The fourth is in Google's settings.

| Layer | Limit | What happens there |
| --- | --- | --- |
| 1. One call | 50,000 micro-dollars ($0.05), and a hard limit on output tokens | The call is not sent. A study that is too long goes to quarantine. |
| 2. One UTC day | 750,000 micro-dollars ($0.75), 40 calls for sorting, and 13 for writing | No more Gemini calls that day. |
| 3. One UTC month | A warning at 12,000,000 micro-dollars ($12) and a hard stop at 15,000,000 ($15) | The warning opens a GitHub issue. The hard stop ends all Gemini calls until the next month. |
| 4. Google AI Studio | A cap of $20 a month on the project, and 15 requests a minute | Google refuses calls. |

All four sit inside a monthly credit of $40 that comes with the owner's existing Google plan.

The first three limits are constants in [`spend_caps.dart`](../packages/chairside_core/lib/src/spend/spend_caps.dart). The same numbers stand in [`config/ai_models.json`](../config/ai_models.json) and can be lowered there or with the repository variables `GEMINI_DAILY_HARD_CAP_MICRO_USD`, `GEMINI_MONTHLY_HARD_CAP_MICRO_USD`, and `GEMINI_MONTHLY_WARN_MICRO_USD`. The lowest value always counts, so a mistyped variable can stop spending and can never raise a cap. [`spend_test.dart`](../packages/chairside_core/test/spend_test.dart) covers this.

## What a call costs

Gemini Helium costs $1.50 for a million input tokens and $7.50 for a million output tokens, and "output" includes the model's thinking ([Google's price list](https://aistudio.google.com/docs/pricing), checked 2026-12-23). In whole micro-dollars, rounded up:

```text
cost = (input_tokens * 15 + (output_tokens + thought_tokens) * 75 + 9) ~/ 10
```

Two examples:

| Call | Input | Output and thinking | Cost |
| --- | --- | --- | --- |
| Sorting a study | 1,900 | 400 | 5,850 micro-dollars, or $0.00585 |
| Writing a card | 2,600 | 2,400 | 21,900 micro-dollars, or $0.0219 |

`max_output_tokens` limits answer and thinking together. When a model uses it up, the answer comes back as `incomplete`. It is still billed, so it still counts.

## How a call is approved

1. The guard works out the worst case: one token for every 2 bytes of the request, plus the whole output limit. Real text has 3 to 4 bytes for each token, so the true cost is lower.
2. It asks the ledger in the database what the day and the month have cost so far. If the database does not answer, the call is not sent.
3. If the worst case would pass a cap, the call is not sent.
4. The worst case goes into the ledger before the call goes out. A crash can therefore never hide a cost.
5. When the answer arrives, the entry is corrected to the token counts that Google reports. If there are none, the worst case stays.

Calls that arrive at the same moment are decided one after another, so two of them cannot take the same money. A failed call is never repeated automatically. The code is in [`spend_guard.dart`](../packages/chairside_engine/lib/src/ai/spend_guard.dart), and the table `ai_spend_ledger` is in [`0001_initial_d1.sql`](../migrations/0001_initial_d1.sql). The table refuses any row for a call that Google was allowed to store.

## Why our stop is lower than Google's

Google marks its project caps as experimental and says that billing data can lag by up to around 10 minutes, so a project can pass its cap in that window ([Google's billing guide](https://aistudio.google.com/docs/billing), checked 2026-12-23). Our own ledger has no such delay. It stops $5 earlier, and the daily limit means that even a runaway loop could spend $0.75 before the next UTC day.

Budget emails from Google Cloud only inform. They stop nothing.

**Prepay or Postpay.** With Prepay, calls fail with status 402 once the balance is used up, for every project on that billing account. Auto-reload would refill it, so it has to stay off. With Postpay there is no balance to run out, and the project cap is the last limit on Google's side.

## The auditors cannot create a bill

The auditors run on Cloudflare Workers AI. The free plan includes 10,000 Neurons a day and further calls fail once they are used ([Cloudflare's price list](https://developers.cloudflare.com/workers-ai/platform/pricing/), checked 2026-12-23). Chairside stops itself at 8,000 and allows 8 audits a day for each auditor. No card is started that could not be audited the same day.

## Watching it

- [`spend-watchdog.yml`](../.github/workflows/spend-watchdog.yml) reads the ledger every day at 22:07 UTC and opens an issue at the warning line and at the stop.
- `dart run chairside_engine spend-report --month 2027-01` prints the days and the stages of a month. It needs a Cloudflare token that can read the database.
- Issues hold totals and names of stages. They never hold a word from a source or a draft.

## Changing a cap

Lowering a cap takes one edit. Raising one takes a decision record, a change to the constants, and the owner's review. The check `config_and_doc_parity` fails when the settings promise more than the code allows. See [ADR-0007](decisions/0007-four-layer-spend-caps.md).
