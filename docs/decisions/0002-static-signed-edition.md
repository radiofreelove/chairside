# 0002: The app reads a static, signed edition file

- Status: accepted
- Date: 2026-12-15

## Context

The app must show the day's stories, work offline, collect no data, survive back-office outages and pass App Review with a Data Not Collected label. A live API would need keys in the app, would see every request, and would fail when the database is down.

## Decision

The publish job writes the whole edition as one JSON file, signs it with Ed25519, and deploys it as a static file at `https://readchairside.com/edition/v1/latest.json`. The app fetches it anonymously and verifies the signature with public keys compiled into the app. The format is in [edition-format.md](../edition-format.md).

## Consequences

- The app holds no secrets and sends no identifiers.
- Serving costs nothing and scales without effort.
- Integrity does not depend on the host: a tampered file fails verification.
- Readers keep the last edition when anything upstream fails.
- Changes reach readers on their next fetch, not instantly; corrections are fast enough at that pace.
- Key rotation needs an app update that ships the next key ahead of time.

## Alternatives considered

- Reading the database from the app through a public view: needs an API key in the app, exposes request metadata, couples readers to database uptime.
- Unsigned static file: cheaper, but anyone able to alter the hosting or the network path could change what readers see.
