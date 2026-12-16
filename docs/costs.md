# What Chairside costs to run

Chairside is meant to cost a few dollars a month, paid by the editor, with no advertising, sponsorship or paid tier. This page lists every cost, where the limit is enforced, and what would change the numbers. Prices were checked on the dates given; anything not opened at its source is marked unverified.

## Every cost

| Item | Monthly cost | Where the limit lives | Notes |
| --- | --- | --- | --- |
| Gemini API | About $4 to $8 in shadow mode; about $6.50 to $12.50 once the editor asks for redrafts (projected) | Code: scheduled jobs pause at $25 and every call stops at $30. Google: $40 project cap and a $38 Cloud console cap. | Detail below and in [gemini-and-budget.md](gemini-and-budget.md#projected-spend) |
| Cloudflare Workers | $0 | Static assets only, on the free plan | The website, the edition file and the Editor each run as their own Worker |
| Cloudflare Access | $0 | Free Zero Trust plan for small teams | Guards the Editor; the seat limit is unverified |
| Supabase | $0 | Free plan | The private desk database. Free projects pause after a period without activity (period unverified); the nightly run should keep it active (inference). |
| GitHub | $0 | Standard runners are free for public repositories | While the repository was private, the Free plan's 2,000 included minutes a month applied (github.com/pricing, opened 15 December 2026) |
| Domain (readchairside.com) | A yearly renewal | Registrar | The amount depends on the registrar and is not recorded here |
| Apple Developer Program | $99 a year (about $8.25 a month) | Apple | Needed from Phase 5 to put the app on TestFlight and the App Store ([developer.apple.com](https://developer.apple.com/programs/enroll/), opened 16 December 2026) |

Everything a reader touches (the website, the edition file and the app) is static, so the number of readers does not change the bill. A hundred readers and a hundred thousand cost the same, within the free plans' request limits.

## Gemini in detail

The projection assumes 60 items a day reach triage and 12 are drafted and fact-checked, all as batch calls at half price, plus 5 standard-price redrafts a day once the Editor is in use. Token counts per call are estimates (inference). At Google's paid-tier prices, opened on 15 December 2026 and recorded in [`config/gemini_models.json`](../config/gemini_models.json):

| Job | Calls a month | Low | High |
| --- | --- | --- | --- |
| Triage, 3.5 Flash-Lite batch | 1,800 | $0.99 | $1.49 |
| Draft, 3.8 Flash batch | 360 | $2.70 | $5.54 |
| Fact-check, 3.5 Flash-Lite batch | 360 | $0.54 | $0.83 |
| Editor redrafts, 3.8 Flash standard | 150 | $2.25 | $4.61 |
| **Total** | | **$6.48** | **$12.47** |

Even if every request used its whole output allowance, the daily call limits in code would hold the month to about $12.30 before redrafts, under the $25 pause. The real figures go into the desk's `ai_ledger` table from the first nightly run, and the monthly check compares them with Google Cloud Billing.

## How the limits are enforced

Before every call, the spend guard in [`packages/chairside_gemini`](../packages/chairside_gemini) adds the month's recorded spend to the call's worst-case estimate (input overestimated at one token per three characters, output at its full allowance) and refuses the call if the total would cross a limit. Batches that were sent but not yet collected already count. When the guard refuses, the run stops and records why, the Actions log shows a warning and the editor sees a banner in the desk. Nothing is lost: candidates wait for the next month or a manual draft.

Google's own caps are the backstop, not the plan: Google describes its project spend cap as experimental and says charges can run past it during a reporting delay (search summary, unverified). See [gemini-and-budget.md](gemini-and-budget.md#four-layers-of-protection).

## What would change the numbers

- **More sources or looser filters** mean more triage calls. Triage is the cheapest step, and the daily limits cap it.
- **A different model** is a one-line, reviewed change in `config/gemini_models.json` with its price. The projection is redone at the same time.
- **Google price changes.** The draft model is listed at half price through 31 December 2026; the projection already uses the January 2027 price so it never runs low.
- **A Google AI Ultra plan's Cloud credits**, if they can be applied to the Chairside project, could cover the Gemini bill. Reports disagree on what the plan includes (unverified); see [gemini-and-budget.md](gemini-and-budget.md#the-gemini-ultra-plan). The limits stay the same either way.

## What is deliberately not paid for

- **Analytics, crash reporting or attribution services.** Not paid for, and not allowed: see [privacy-and-security.md](privacy-and-security.md).
- **Apple Search Ads.** Not planned; any spend would be the owner's decision first.
- **A mailing list or newsletter service.** Not planned, because it would mean holding readers' email addresses.
- **Paid hosting tiers.** Nothing a reader uses needs a server.
