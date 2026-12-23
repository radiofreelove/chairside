# Spending caps and costs

Chairside is free, and it has no ads and no sponsors. The owner pays for it. This page shows what it costs and why it cannot suddenly cost more.

## What it costs

| What | Expected |
| --- | --- |
| Gemini Helium, the model that writes | $3 to $10 a month, out of a $40 credit in a Google plan that the owner already has |
| The two auditors, the database, and the website | $0, on Cloudflare's free plan |
| Tests on GitHub | $0, because the project is public (unverified) |
| Apple's developer program | $99 a year |

Nothing has run live yet, so the first line is an estimate from the size of real requests. [Costs](../docs/costs.md) shows the math.

## Four limits

Only the writing model costs money, and four limits stand around it. Each one works without the others.

| Limit | How much | What happens there |
| --- | --- | --- |
| One call | $0.05 | It is not sent |
| One day | $0.75 | No more calls until tomorrow |
| One month | $15, with a warning at $12 | No more calls until next month |
| Google's own cap | $20 a month | Google refuses |

The highest possible cost of a call is written down before it goes out. If that note cannot be made, there is no call. A program that runs wild at night could spend 75 cents before the day is over.

The auditors have no price at all: when the free amount is used up, Cloudflare refuses, and no bill follows.

## When a limit is reached

There are no new stories, and the last edition stays up. The owner gets a note. Nobody raises a limit to make a note go away: that needs a written decision and the owner's yes.

More in [Spending caps](../docs/spending-caps.md).
