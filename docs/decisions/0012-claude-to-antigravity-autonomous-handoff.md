# Several agents build and maintain it, and one person owns it

- Status: accepted
- Date: 2026-12-23

## Context

One person owns the project and cannot look after it every day. AI agents do most of the work, and different ones at different times. Agents forget, and each new one starts without the reasons behind the code.

## Decision

- **Meta Muse** set up the accounts: Cloudflare, GitHub, and their settings.
- **Claude** builds the first version from the owner's plan.
- **Google Antigravity** takes over the upkeep once the first version is out.
- **The owner** decides about money, keys, the App Store, and everything in [Human exceptions](../human-exceptions.md).

What one agent knows has to be in the repository, not in a chat: [`AGENTS.md`](../../AGENTS.md) holds the rules, these records hold the reasons, and three guides in [`.agents/skills/`](../../.agents/skills) hold the steps for routine work.

Everything runs in public on GitHub Actions. Each action is pinned to a commit, tokens can only read unless a job needs more, and secrets are reachable only from the `main` branch.

Documents change in the same pull request as the code. [Ten checks](../development.md#the-ten-checks) enforce what a program can.

## Consequences

- A new agent, or a person, can start from the repository alone.
- Agents make mistakes with confidence. Tests, checks, and the owner's review of sensitive files are the answer to that.
- The owner needs less than 15 minutes in a normal month.
- An agent never handles a secret. The owner pastes keys into GitHub directly.

## Alternatives considered

- **One agent for everything.** Simpler, but it ties the project to one company's product.
- **A handover document at the end.** It would be out of date after a week. Checks keep these documents true.
