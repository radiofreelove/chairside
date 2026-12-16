# 0004: Supabase Postgres holds the editorial desk

- Status: accepted
- Date: 2026-12-15

## Context

The editor needs a private place to review drafts, with strong sign-in, an audit trail and transactional state changes, at no cost.

## Decision

Use a new Supabase project on the free plan as the desk: Postgres with row-level security on every table, no anonymous access, Supabase Auth with email code and TOTP (an email sign-in link since [decision 0014](0014-desk-sign-in-link.md)), and state transitions through database functions. Cloudflare Access sits in front of the Editor app.

## Consequences

- Readers never touch the database, so its uptime and limits do not affect them.
- Free projects pause after about a week of inactivity; the nightly pipeline's writes keep the project active.
- Schema, policies and tests live in `supabase/` and run against a local database in CI.

## Alternatives considered

- Files in git as the desk: drafts and unpublished text would sit in repository history.
- A hosted CMS: monthly cost, weaker control over rules and audit.
