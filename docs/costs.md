# Costs

Chairside should cost its owner nothing new each month. Two things have a price once a year.

## Every month

| What | Plan | Cost | Source, checked 2026-12-23 |
| --- | --- | --- | --- |
| Gemini Helium | Paid tier, on a monthly credit of $40 | $3 to $10 of the credit, $15 at most | [Google's prices](https://aistudio.google.com/docs/pricing) |
| Auditors on Workers AI | Free, 10,000 Neurons a day | $0 | [Cloudflare's prices](https://developers.cloudflare.com/workers-ai/platform/pricing/) |
| Database on D1 | Free, 5 million rows read and 100,000 written a day | $0 | [Limits](https://developers.cloudflare.com/d1/platform/limits/) |
| Website and edition | Free, no charge for requests to static files | $0 | [Static files](https://developers.cloudflare.com/workers/static-assets/billing-and-limitations/) |
| GitHub, with Linux and Mac machines | Standard machines are free for public repositories | $0 | [GitHub's billing page](https://docs.github.com/en/billing/concepts/product-billing/github-actions) |
| **New money each month** | | **$0** | |

## Every year

| What | Cost |
| --- | --- |
| Apple Developer Program | $99 ([Apple](https://developer.apple.com/programs/enroll/), checked 2026-12-23) |
| The domain `readchairside.com` | The registrar's renewal price |

## The credit

The plan counts on a credit of $40 a month from the owner's Google AI Ultra subscription. Some facts about it matter:

- Google announced credits of $10 a month for AI Pro and $100 for AI Ultra ([January 2026](https://blog.google/innovation-and-ai/technology/developers-tools/gdp-premium-ai-pro-ultra/), checked 2026-12-23). Smaller Ultra plans may get $40 (unverified). The page for credits in AI Studio shows the real amount.
- To use credits for the Gemini API, a project needs a prepaid balance of at least $5 ([November 2026](https://blog.google/innovation-and-ai/technology/developers-tools/google-cloud-credits-gdp-ai-studio/), checked 2026-12-23).
- Credits last 12 months, and only the main subscriber can claim them.

Without any credit, the most that Chairside could cost is still the cap of $15 a month.

## How the estimate is made

Only the first rehearsal has run, so this comes from the size of real requests. Two real abstracts, one of 1,900 characters and one of 3,100, were put into the exact requests that the pipeline would send:

| Call | Input tokens, about | Output with thinking, assumed | Cost |
| --- | --- | --- | --- |
| Sorting a study | 1,600 to 1,900 | 250 to 600 | $0.004 to $0.008 |
| Writing a card | 2,300 to 2,600 | 1,000 to 2,400 | $0.011 to $0.022 |

The input counts one token for every 4 bytes, which is an assumption too. A month then costs:

| Kind of month | Calls a day | A month of 30 days |
| --- | --- | --- |
| Quiet | 10 for sorting, 3 for writing | About $3 |
| Busy | 30 for sorting, 9 for writing | About $9 |
| Every limit reached every day | 40 for sorting, 13 for writing | The stop at $15 ends it before the month is over |

The owner's plan expected $4.85. The rehearsal in phase 4 will replace all of this with real numbers. Its target is an average below $0.40 a day.

Two audits for a card use up to 240 Neurons. Eight of them stay below 2,000 of the 10,000 free ones.

## Seeing the real numbers

`dart run chairside_engine spend-report` adds up the ledger. Once a month someone compares it with the page on spending in AI Studio, as [Operations](operations.md) describes. [Spending caps](spending-caps.md) explains the limits.
