# Four layers of spending caps

- Status: accepted
- Date: 2026-12-23

## Context

The pipeline runs without a person watching. A loop, a mistake in a limit, or a leaked key could spend money for hours. Google marks its own project caps as experimental and says that billing data can lag by up to around 10 minutes ([billing guide](https://aistudio.google.com/docs/billing), checked 2026-12-23).

A normal month is expected to cost [between $3 and $10](../costs.md#how-the-estimate-is-made). The credit in the owner's plan is $40.

## Decision

Every call has to get past four layers:

1. **The call:** at most $0.05, with a hard limit on output and thinking tokens.
2. **The day:** at most $0.75, 40 calls for sorting, and 13 for writing.
3. **The month:** a warning at $12 and a stop at $15, kept in our own ledger.
4. **Google:** $20 a month and 15 requests a minute, set in AI Studio, with auto-reload off.

Money is counted in whole micro-dollars. The worst case of a call is written into the ledger before the call is sent, and corrected afterwards. If the ledger cannot be reached, nothing is sent.

Settings and variables can lower a cap. Raising one takes a new decision record and a change to [`spend_caps.dart`](../../packages/chairside_core/lib/src/spend/spend_caps.dart).

## Consequences

- The worst day costs $0.75, and the worst month $15, even if everything else goes wrong in our code.
- An outage of the database means no new stories that day.
- A busy news day can reach the limit on calls. The studies wait for the next day.
- A leaked key could still spend up to Google's cap, because a stranger would not use our ledger. That is why the fourth layer exists.

## Alternatives considered

- **Only Google's cap.** It reacts late, is marked experimental, and knows nothing about days or calls.
- **Budget alerts.** They send emails and stop nothing.
- **Counting after the call.** A crash between the call and the entry would hide its cost.
