# Security Policy

## Reporting a Vulnerability

Do not open public issues for security vulnerabilities. Use GitHub Private Vulnerability Reporting on `radiofreelove/chairside` or email `security@readchairside.com`. We aim to acknowledge reports within 5 business days.

## Threat Model and Controls

- Client app networking is restricted strictly to two anonymous, cookieless GET patterns (`latest.json` capped at 1 MiB, `/audio/v1/*.m4a` capped at 1.6 MiB).
- `latest.json` is Ed25519-verified before JSON decoding, with monotonic `published_at` anti-rollback checks.
- Audio files are SHA-256-verified against the signed manifest before `AVAudioPlayer` opens them.
- Engine requests use `SafeHttpClient` (HTTPS port 443, global-IP DNS validation with IPv4-mapped/NAT64/6to4 IPv6 unwrapping, manual redirect checks, request deadlines, and 5 MiB body cap).
- Both Cloudflare static-asset Workers deploy with `observability.enabled = false` plus post-deploy Worker settings read-back verification.
- Default `GITHUB_TOKEN` is read-only; secrets live strictly in `main`-only GitHub Environments (`site`, `publish`, `ios-release`), and edge workflows serialize via `chairside-edge-state` concurrency.
- Gemini spend caps enforce atomic conditional D1 pre-debit reservations (`USD 0.75/day`, `USD 15.00/month`) retaining worst-case reservation when usage metadata is missing.
