# Privacy and security

## The privacy promise

Chairside collects no data about its readers. This is a design property, not a policy: the app has nothing to send and nowhere to send it.

- No accounts, sign-in, email capture or profiles.
- No analytics, crash reporting, advertising, attribution, remote configuration or push notifications.
- One network request: an anonymous, cookieless `GET` of a public, signed file, with no query string and no identifiers.
- Filters, saved stories, questions, visit notes, nods and settings stay on the device.
- Reader data never reaches any AI service, because none exists outside the device.

### Why the App Store label is "Data Not Collected"

Apple defines collecting data as transmitting it off the device "in a way that allows you and/or your third-party partners to access it for a period longer than what is necessary to service the transmitted request in real time", and says data "processed only on device is not 'collected'" (App Store Connect, App Privacy Details, opened 15 December 2026).

The only transmission is the edition request. It carries the IP address and standard HTTP headers that every request carries, which Cloudflare needs to serve the file. Chairside does not use Cloudflare's logs to identify, count or profile readers. On that basis the accurate label is Data Not Collected. If anything ever changes this, the label must change first.

### The website

readchairside.com sets no cookies, runs no JavaScript, loads nothing from third parties and has no analytics. Its privacy page says so in plain language.

## Threat model

| Asset | Threat | Defense |
| --- | --- | --- |
| Integrity of what readers see | A forged or altered edition (compromised hosting, DNS or network) | Ed25519 signature verified on the device with pinned public keys; rollback protection by edition date |
| Integrity of what readers see | A model invents or distorts a claim | Code grounding of every number, endpoint and comparison; fact-check pass; human approval; re-check at publish |
| Integrity of what readers see | Prompt injection in source text | Source text fenced and escaped as untrusted data; output limited to schema fields; code checks; human approval |
| Signing key | Theft from CI | Stored only as a GitHub Actions secret available to the publish workflow; pinned actions; rotation procedure |
| Desk | Account takeover | Cloudflare Access, then email code plus TOTP; row-level security requires `aal2` and allow-list membership |
| Desk | Pipeline credential misuse | Dedicated database role limited to inserting and updating draft tables |
| Budget | Runaway Gemini spend or a stolen key | Spend guard at $25 and $30, Google-side cap at $40, budget alerts, key restricted to one API and one project |
| Pipeline host | Server-side request forgery through source URLs | HTTPS on port 443 to host names only; every resolved address must be public, on every redirect hop, and the connection goes to the address that was checked; 5 MiB and 30 second limits; see [editorial-pipeline.md](editorial-pipeline.md#fetch-safety) |
| Repository | Committed secrets | `tools/repo_check` secret patterns in CI; `.gitignore` for key and signing files |
| Supply chain | A compromised action or package | Actions pinned by commit SHA; Dependabot updates reviewed; the reader app limited to Flutter-team packages |
| Readers | Exposure on a shared device | Discreet home-screen name; nothing sensitive in notifications (there are none) |

## Secrets inventory

| Secret | Where it lives | Used by | Phase |
| --- | --- | --- | --- |
| `GEMINI_API_KEY` | GitHub Actions secret | Smoke test, pipeline | 0 |
| `CLOUDFLARE_API_TOKEN` | GitHub Actions secret, scoped to Workers deploy for the one zone | Site and edition deploys | 1 |
| `CLOUDFLARE_ACCOUNT_ID` | GitHub Actions variable (not secret) | Deploys | 1 |
| `DESK_DATABASE_URL`: the session pooler connection string for the `chairside_pipeline` role, with its password, TLS required | GitHub Actions secret | Nightly pipeline | 3 |
| `EDITION_SIGNING_KEY` | GitHub Actions secret | Publish job | 4 |
| App Store Connect API key | GitHub Actions secrets | iOS release workflow | 5 |

No secret is ever stored in the repository, printed in logs, or placed in a URL.

## Data retention

| Data | Kept for |
| --- | --- |
| Non-public source text | 14 days after the editorial decision |
| Public-domain source text | As long as the story is published, for corrections |
| Drafts and decisions | Indefinitely, for the audit trail |
| Gemini ledger rows | Indefinitely (no personal data) |
| Reader data | Never received |

## Reporting a vulnerability

See [SECURITY.md](../SECURITY.md).
