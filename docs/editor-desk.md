# The Editor

The Editor is the private desk where every Chairside story is reviewed. It has two parts: the desk database (Supabase Postgres, Phase 3) and the Editor app (Flutter web, Phase 4). Only the editor can reach either.

## Access

```mermaid
flowchart LR
  browser["Editor's browser"] --> access["Cloudflare Access<br/>email one-time code"]
  access --> app["The Editor<br/>static Flutter web build"]
  app --> auth["Supabase Auth<br/>email code + TOTP (aal2)"]
  auth --> db[("Desk database<br/>row-level security")]
```

- The Editor is served from a private hostname behind Cloudflare Access (free for small teams). Visitors who are not on the allow list never receive the app.
- Inside, the editor signs in to Supabase with an email code and a TOTP second factor. Row-level security requires the second-factor assurance level (`aal2`) and membership in an editor allow list for every read and write.
- There is no anonymous access to any table. The reader app does not use the database at all.

## Desk data

| Table | Holds |
| --- | --- |
| `sources` | Source definitions and fetch health |
| `candidates` | Fetched items after prefilter, with integrity results |
| `drafts` | Model drafts, rule results, scores and fact-check flags |
| `decisions` | Every approve, edit, reject, hold, retract and correction, with who and when |
| `editions` | Assembled editions, their signature key ID and publish status |
| `ai_ledger` | One row per Gemini call: job, model, tokens, estimated cost |
| `pipeline_runs` | One row per nightly, sweep or publish run, with counts, spend and any stop reason, for the Health screen |
| `draft_ratings` | The owner's 1 to 5 ratings of drafts during shadow mode |
| `audit_log` | Append-only record of every change |
| `editors` | The allow list |

Editors read the desk but never write tables directly. State changes go through `transition_draft`, which checks the move is allowed (approve, hold, reject with a reason, reopen, retract with a reason, archive), uses optimistic concurrency (`expected_updated_at`), and writes a decision row and the audit log in the same transaction. A draft that failed the gate cannot be approved. Ratings go through `rate_draft`. The audit log, decisions and the ledger refuse updates and deletes, even from the database owner. Source text that is not public domain is purged 14 days after the decision; the nightly run calls `purge_expired_source_text` each night.

The schema, policies and database tests live in `supabase/` and run in CI against a local Postgres (see [supabase/README.md](../supabase/README.md)). The Editor app itself, including editing a draft's text, comes in Phase 4.

## What the pipeline writes

The pipeline signs in as `chairside_pipeline` and only ever adds work for review:

- Every new item becomes a `candidates` row, including items code dropped (with the reason and no text), so nothing is fetched into the desk twice.
- Every draft is stored as soon as it is scored, with each rule finding, the code, model and final scores, whether it passes the gate and why not, the prompt ids and the model. Drafts that fail the gate are stored too, so the editor and the shadow-mode ratings see what the model produced; they cannot be approved.
- The fact check is added to the same draft row when its batch returns: each claim, the quote the model gave, whether code found the quote in the source, and a count of flags.
- Each run writes one `pipeline_runs` row with its counts, its spend, and any batches left running at Google (see [editorial-pipeline.md](editorial-pipeline.md#the-desk-is-the-pipelines-memory)).

The role's policies keep its drafts in `needs_review`: it cannot approve, publish, retract or change a draft after the editor has acted on it, and it cannot delete anything. A test runs the pipeline's own desk code against the real migrations as that role to confirm this.

## Review screens (Phase 4)

- **Queue.** Drafts waiting, newest first, with tag, evidence stage, scores and flag counts. Filters for supportive care and for flagged drafts.
- **Review.** The source text and the draft side by side. Numbers, endpoints and comparators in the draft are highlighted and linked to where they appear in the source. Fact-check flags appear beside the claims they question. Every edit re-runs the rules as the editor types, with each failing rule named in plain words.
- **Actions.** Approve, edit, hold, reject, or request a redraft (an `editorRequest` call under the spend guard). Rejection reasons are recorded to improve prompts.
- **Edition builder.** Shows approved stories, the six-slot limit and the supportive-care reservation, and lets the editor order them. Publish asks for confirmation.
- **Corrections and retractions.** Add a correction note or retract a published story; the next publish carries it.
- **Health.** Last pipeline run, source health, month-to-date Gemini spend against the $25, $30 and $40 lines.

## Publish job

Started from the Editor, run by GitHub Actions:

1. Read the approved stories for the edition date.
2. Re-run every rule in [editorial-rules.md](editorial-rules.md) on every story and correction note. Any failure stops the job and reports the rule.
3. Assemble the edition: at most 6 stories, supportive-care reservation, retracted IDs.
4. Serialize, sign with the Ed25519 key, wrap in the envelope (see [edition-format.md](edition-format.md)).
5. Deploy to Cloudflare, read the file back from the public URL, and verify the signature.
6. Mark the edition and its stories published, in one transaction, and write the audit log.

If the editor does nothing on a given day, nothing publishes and readers keep the previous edition, clearly dated.
