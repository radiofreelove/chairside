# Cloudflare's free plan for files, state, and auditors

- Status: accepted
- Date: 2026-12-23

## Context

The project should cost nothing new each month. It needs a place for a website and one signed file, a small private database, and models from makers other than Google.

## Decision

One Cloudflare account on the free plan does all of it:

- **Two Workers with static files only.** `chairside-site` serves the website, and `chairside-edition` serves the signed file. No code runs when a reader asks for a file. Requests to static files are free and unlimited ([billing page](https://developers.cloudflare.com/workers/static-assets/billing-and-limitations/), checked 2026-12-23).
- **One D1 database**, `chairside-state`, with [eight tables](../../migrations/0001_initial_d1.sql) for the pipeline's memory and for the two ledgers. The free plan allows 5 million rows read and 100,000 written a day ([limits](https://developers.cloudflare.com/d1/platform/limits/), checked 2026-12-23).
- **Workers AI** for the two auditors, within 10,000 free Neurons a day.

Uploads use Cloudflare's Direct Upload API from [Dart code](../../packages/chairside_engine/lib/src/deploy/cf_direct.dart). The project needs neither Node.js nor Wrangler.

The database is private to the pipeline. Neither the app nor the website can reach it.

## Consequences

- Hosting costs $0 a month, and a sudden rush of readers costs nothing either.
- When a free limit is reached, calls fail instead of producing a bill.
- The website, the edition, the database, and the auditors depend on one company. If it is down, apps keep their last edition, and no new one is made.
- Cloudflare can retire a model. Each auditor therefore has a second model, and the daily watchdog reports trouble.
- A free database keeps seven days of history for recovery ([limits](https://developers.cloudflare.com/d1/platform/limits/), checked 2026-12-23). After that, only a backup of our own would help.

## Alternatives considered

- **A Postgres service such as Supabase.** It adds accounts, access rules, and a server to look after, for a few thousand rows.
- **State in the Git repository.** The repository is public, and drafts and journal abstracts must not be.
- **GitHub Pages for the website.** It cannot send the security headers that this site relies on (unverified).
