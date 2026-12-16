# Costs

| Item | Cost |
| --- | --- |
| Gemini API | About $4 to $13 a month, projected; capped in code at $30 |
| Cloudflare Workers and Access | $0 (free plans; static files only) |
| Supabase | $0 (free plan) |
| GitHub Actions | $0 (free for public repositories) |
| Apple Developer Program | $99 a year |
| Domain | A yearly renewal |

Readers never touch a server that costs money per request, so the bill does not grow with the number of readers. There is no advertising, sponsorship or paid tier; the editor pays.

The spend guard checks every Gemini call against the month's recorded spend plus the call's worst-case cost. Scheduled jobs pause at $25, every call stops at $30, and Google enforces a $40 project cap behind that. The real spend is recorded per call and compared with Google Cloud Billing every month.

More: [costs.md](../docs/costs.md) and [gemini-and-budget.md](../docs/gemini-and-budget.md).
