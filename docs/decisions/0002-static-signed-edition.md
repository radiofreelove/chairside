# One signed file for everyone

- Status: accepted
- Date: 2026-12-23

## Context

People who read about cancer treatment should not have to wonder who is watching. A server that answers questions about topics or saved stories would learn about health. A server also costs money, needs care, and can be broken into.

News about medicine must arrive unchanged. A changed number could hurt someone.

## Decision

There is one file for all readers at `/edition/v1/latest.json`. It holds the day's stories and the ids of all retracted ones. Filters, saved stories, questions, and notes stay on the device.

The file is signed with Ed25519. Apps carry the public keys and check the signature before they read a byte of the content. They also refuse an edition that is older than one they already accepted, or one dated more than 48 hours ahead.

Two public keys are planned from the start, so the second can take over the day the first is lost.

## Consequences

- The server cannot learn what anyone reads, because every request is the same.
- There is nothing to scale and almost nothing to attack. A break-in at Cloudflare cannot change a story without the signing key.
- The app works offline with the last edition.
- Nothing can be personalized on a server. That is the point.
- A new value in a frozen field, such as a new topic, needs a version 2 of the format. See [Edition format](../edition-format.md#new-fields).
- The signing key is the most valuable secret of the project. [Operations](../operations.md) has the plan for a leak.

## Alternatives considered

- **An API with accounts.** It could sync devices, but it would hold health data.
- **HTTPS alone.** It protects the way from Cloudflare to the reader, but not against a changed file on the server.
- **Sign the JSON fields instead of the bytes.** Every reader would have to rebuild exactly the same text first, which is easy to get wrong in a way that nobody notices.
