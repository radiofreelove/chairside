# Security policy

Chairside is built so that there is very little to steal: the reader app collects no data, has no accounts and fetches one public, signed file. The parts worth protecting are the editorial desk, the edition signing key, the API keys used by the pipeline, and the integrity of what readers see.

## Reporting a vulnerability

Email **editorial@readchairside.com** with "Security" at the start of the subject line, or open a private report on GitHub through [private vulnerability reporting](https://github.com/radiofreelove/chairside/security/advisories/new). Please include:

- what you found and where (website, app, edition file, desk),
- steps to reproduce, and
- what an attacker could do with it.

Please do not open a public issue, and do not access data that is not yours, change the published edition, or run automated scans that degrade the website. We will acknowledge a report within 5 working days and keep you informed until it is resolved.

## In scope

- `https://readchairside.com` and its edition files under `/edition/`.
- The Chairside iPhone and iPad app.
- The private editorial desk and its sign-in.
- This repository, including CI workflows.

## Especially valuable reports

- Any way to make the app accept an edition that was not signed with the Chairside key.
- Any way for the app to send data off the device beyond the single edition request.
- Any way to read or change desk data without an editor's account and second factor.
- Any leak of an API key, token or signing key.

## What we do

- Edition signing uses Ed25519. The app pins the public keys and rejects anything that does not verify. The rotation procedure is in [docs/operations.md](docs/operations.md).
- API keys live in GitHub secrets and are scoped to a single project each.
- GitHub Actions are pinned by commit SHA and workflows request read-only permissions unless a job needs more.
- `tools/repo_check` blocks committed keys, tokens and signing files in CI.

More detail is in [docs/privacy-and-security.md](docs/privacy-and-security.md).
