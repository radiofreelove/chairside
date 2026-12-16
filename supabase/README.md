# supabase

The editorial desk's database: Postgres on a Supabase free project. Readers never touch it. See [docs/editor-desk.md](../docs/editor-desk.md) for what it holds and who can reach it.

## What is here

| Path | Purpose |
| --- | --- |
| `migrations/20261215090000_desk_tables.sql` | Enum types (matching `chairside_model`) and the tables |
| `migrations/20261215090100_desk_security.sql` | The `chairside_pipeline` role, grants and row-level security |
| `migrations/20261215090200_desk_functions.sql` | `updated_at` and audit triggers, append-only guards, `transition_draft`, `rate_draft`, `purge_expired_source_text`, `ai_spend_month_to_date_micros` |
| `migrations/20261215120000_editor_and_publishing.sql` | Phase 4: `edit_draft`, `correct_story`, `request_redraft`, `queue_edition` and `cancel_queued_edition` for editors; `transition_draft` gains `clear_flag` and records retraction reasons; the `chairside_publisher` role with `mark_edition_published` and `mark_edition_failed`; `flag_story` for the weekly sweep |
| `migrations/20261216140000_audit_fixes.sql` | Pre-Phase-5 hardening and bug fixes: adds `cleared_flag_reason` and `drafts_approved_at_status_check`, clears `approved_at` and `text_purge_after` on `hold` and `reopen`, stops `clear_flag` from leaving a stale note or repeating the same flag next week, adds five table/foreign-key indexes, scopes `pipeline_all` to `nightly` and `sweep`, and revokes default sequence grants |
| `tests/*.sql` | Database tests, one transaction each, rolled back at the end |
| `tests/support/supabase_shim.sql` | Just enough of Supabase (API roles, `auth.uid()`, `auth.jwt()`, its default grants) to run everything on plain Postgres. Never applied to the hosted project |
| `tests/support/helpers.sql` | `tests.expect_error`, sign-in helpers and seed data |
| `tool/test.sh` | Starts a throwaway Postgres, applies the stand-in, the migrations and the helpers, and runs every test |

## Running the tests

```sh
bash supabase/tool/test.sh

# Then also run the pipeline's desk code against the same database, as the
# chairside_pipeline role (it is given a login for the test only):
bash supabase/tool/test.sh -- bash -c 'cd tools/pipeline && dart test test/postgres_desk_test.dart'

# And, on a fresh database, the publish job's desk code as chairside_publisher
# and the sweep's as chairside_pipeline:
bash supabase/tool/test.sh -- bash -c 'cd tools/pipeline && dart test test/postgres_publish_test.dart'
```

It needs PostgreSQL 15 or later server binaries (`initdb`, `pg_ctl`, `postgres`) and `psql`. It looks under `/usr/lib/postgresql`; set `PG_BINDIR` otherwise. CI runs it on every push in the "Desk database migrations and tests" job. The hosted project runs Postgres 17; the tests also pass on 16.

The tests check that:

- no table, view or function is reachable without signing in, and every table has row-level security;
- only an active editor on the allow list whose session has the second factor (`aal2`) can read the desk, and even an editor changes it only through the desk functions;
- the pipeline role can write only sources, candidates, drafts that wait for review, the ledger and its runs;
- every decision checks the move, the reason and `expected_updated_at`, and writes a decision row and the audit log;
- the audit log, decisions and the ledger are append-only, even for the database owner;
- source text is purged after its date unless it is public domain, and never copied into the audit log;
- month-to-date spend follows the UTC calendar month.

## Error codes

Desk functions raise these SQLSTATE codes, so the Editor can show a plain message:

| Code | Meaning |
| --- | --- |
| `CH401` | Not an editor with a second factor |
| `CH403` | The record is append-only |
| `CH404` | No such draft |
| `CH409` | The draft changed since it was opened |
| `CH422` | That move is not allowed (wrong status, missing reason, failed gate) |

Postgres's own `42501` means a role has no privilege, and `23514` a failed check. The Editor maps `CH401`, `42501` and an expired session to "sign in again", `CH409` to "reload", `CH404` to "not found" and `CH422`, `23514` and `P0001` to the desk's own message (`apps/editor/lib/src/desk/desk.dart`).

## Applying to the hosted project

Migrations are applied to the hosted desk in filename order, by a maintainer with the owner's approval, and never edited once applied: a change is a new migration. Logins for `chairside_pipeline` and `chairside_publisher` are turned on separately, with a password whose SCRAM verifier is set by `alter role` and whose plain text lives only in the matching repository secret (see [docs/setup/accounts.md](../docs/setup/accounts.md#phase-3-desk-and-pipeline)). Both have had logins since 16 December 2026 (UTC).

The hosted desk is the project `chairside-desk` (ref `zmvfdosejhmtddmuvuks`, us-east-1). The first three migrations were applied to it on 15 December 2026 and the fourth and fifth on 16 December 2026 (UTC), each with the owner's yes, through the Supabase connector, which records each one under the time it was applied rather than the filename's timestamp:

| File | Recorded on the hosted project as |
|---|---|
| `20261215090000_desk_tables.sql` | `20261215193551` `desk_tables` |
| `20261215090100_desk_security.sql` | `20261215193730` `desk_security` |
| `20261215090200_desk_functions.sql` | `20261215193755` `desk_functions` |
| `20261215120000_editor_and_publishing.sql` | `20261216005953` `editor_and_publishing` |
| `20261216140000_audit_fixes.sql` | `20261216170906` `audit_fixes` |

The contents are identical. If the Supabase CLI is ever pointed at the hosted project, run `supabase migration repair` to line the two histories up before `db push`, or it will try to apply them again.

After the fifth migration the project's security advisor reports eight function warnings, all expected (plus leaked-password protection, which applies only to password sign-ins the desk does not use): signed-in users can run the `security definer` functions `is_editor`, `transition_draft`, `rate_draft`, `edit_draft`, `correct_story`, `request_redraft`, `queue_edition` and `cancel_queued_edition`. That is how editors change the desk. Every one but `is_editor` refuses anyone who is not an active editor with a second factor, and `is_editor` only tells the caller whether they are one. Anonymous callers can run none of them, and signed-in users cannot run the publish job's or the sweep's functions (`start_publishing`, `mark_edition_published`, `mark_edition_failed`, `flag_story`); this was checked on the hosted project after the migration.
