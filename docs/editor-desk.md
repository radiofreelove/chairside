# The Editor

The Editor is the private desk where every Chairside story is reviewed. It has two parts: the desk database (Supabase Postgres, Phase 3) and the Editor app (Flutter web, Phase 4, in `apps/editor`). Only the editor can reach either. Two jobs work beside them: the publish job, which turns a queued edition into the signed file readers get, and the weekly retraction sweep. This page covers all four; how to run the app locally and how it is built is in [apps/editor/README.md](../apps/editor/README.md).

## Access

```mermaid
flowchart LR
  browser["Editor's browser"] --> access["Cloudflare Access<br/>email one-time code"]
  access --> app["The Editor<br/>static Flutter web build"]
  app --> auth["Supabase Auth<br/>email sign-in link + TOTP (aal2)"]
  auth --> db[("Desk database<br/>row-level security")]
```

- The Editor is served at `desk.readchairside.com` behind Cloudflare Access (free for small teams). Visitors who are not on the Access allow list never receive the app.
- Inside, the editor signs in to Supabase with an email sign-in link and a TOTP second factor. Row-level security requires the second-factor assurance level (`aal2`) and membership in the `editors` allow list for every read and write.
- There is no anonymous access to any table. The reader app does not use the database at all.

Sign-in in the app goes: email address, then the sign-in link in Supabase Auth's standard email, then the authenticator code. The link opens the Editor in a new tab; the Editor takes the session out of the address bar before it draws anything, and says plainly when a link has expired or was already used. Open the link in the browser that passed Cloudflare Access, or Access drops the session on the way and a new link is needed (see [decision 0014](decisions/0014-desk-sign-in-link.md)). The first sign-in shows a QR code and a setup key for the authenticator app instead, drawn by the Editor itself so the key never goes to a QR service. If the account is not on the `editors` list the Editor says so and shows nothing of the desk. The session is kept in the browser tab only (`sessionStorage`), so closing the tab means signing in again; if the desk refuses a request for want of a session, the Editor closes any open review screen and returns to sign-in with the desk's message. If checking the session fails at startup, the Editor offers to try again or start over.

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

The schema, policies and database tests live in `supabase/` and run in CI against a local Postgres (see [supabase/README.md](../supabase/README.md)).

Phase 4 adds functions for everything else an editor does, each with the same checks (an active editor with `aal2`, `expected_updated_at`, a decision row and the audit log): `edit_draft` saves edited text with the rule results the Editor computed for it; `correct_story` adds a correction note (and, optionally, changed text) to a published story; `request_redraft` sends a draft back with a note; `queue_edition` and `cancel_queued_edition` manage editions. `transition_draft` also gains `clear_flag`, for a story the sweep flagged that turns out to be sound. The publish job signs in as its own role, `chairside_publisher`, which reads the desk and can only mark a queued edition published or failed; the sweep, as `chairside_pipeline`, can only raise a retraction flag.

## What the pipeline writes

The pipeline signs in as `chairside_pipeline` and only ever adds work for review:

- Every new item becomes a `candidates` row, including items code dropped (with the reason and no text), so nothing is fetched into the desk twice.
- Every draft is stored as soon as it is scored, with each rule finding, the code, model and final scores, whether it passes the gate and why not, the prompt ids and the model. Drafts that fail the gate are stored too, so the editor and the shadow-mode ratings see what the model produced; they cannot be approved.
- The fact check is added to the same draft row when its batch returns: each claim, the quote the model gave, whether code found the quote in the source, and a count of flags.
- Each run writes one `pipeline_runs` row with its counts, its spend, and any batches left running at Google (see [editorial-pipeline.md](editorial-pipeline.md#the-desk-is-the-pipelines-memory)).

The role's policies keep its drafts in `needs_review`: it cannot approve, publish, retract or change a draft after the editor has acted on it, and it cannot delete anything. A test runs the pipeline's own desk code against the real migrations as that role to confirm this.

## The Editor app

The Editor is a Flutter web app with a rail of four screens. It uses the same rules code as the pipeline and the publish job (`chairside_rules`, compiled to JavaScript): `assessStory` runs the validator, the grounding checks, the code subscores, the cap by the model's own scores, and the gate, against the same capped source text and registry record the pipeline drafted from. What the Editor shows is therefore what the publish job will find.

| Screen | What it does |
| --- | --- |
| Queue | Drafts waiting for review or held, newest first, with cancer tag, evidence stage, score, gate result, finding count and fact check flags. Filters: all, supportive care, fact check flagged, passes the gate. |
| Review | The source on one side and the draft on the other (side by side at 1100 pixels wide or more, as two tabs below that). See below. |
| Edition | The edition builder for yesterday, today or tomorrow (UTC), and the recent editions. See [Editions](#editions). |
| Published | Published and archived stories, with any the sweep flagged first and the reason it gave. Opening one leads to correct, retract, clear the flag or archive. |
| Health | Recent pipeline, publish and sweep runs with their counts and stop reasons, each source's last success, and month-to-date Gemini spend against the $25, $30 and $40 lines. The spend is the desk's estimate at list prices; Cloud Billing is the final word. |

### Reviewing a draft

- **The source pane** shows the public text the draft was written from, the source's integrity results (Crossref and the trial registry), any note the editor gave when asking for a redraft, and, once the 14-day purge has run, a plain statement that the text is gone and the rules can no longer run on it.
- **Each field** of the draft (badge, headline, why it matters, more detail, study context, glossary) shows its word and sentence count against its limit, the rule findings in it in plain words, and the fact check's claims about it with the quote the model gave and whether code found that quote in the source.
- **Chips** under each field list every number, endpoint and comparison in it, marked found or not found in the source. Selecting a chip highlights the same number, endpoint or comparison in the source, scrolls to it, and announces it for screen readers; below 1100 pixels wide it also switches to the Source tab. A claim's quote can be highlighted the same way. The chips are a reading aid; the grounding rules decide what passes (they also allow, for example, a hazard ratio's complement in a sentence framed as a relative reduction).
- **The check panel** shows the code, model and final scores, the gate minimums and every reason the gate fails. When the source text has been purged, it also lists the stored rule findings.
- **Edits** re-run the rules 150 milliseconds after the last keystroke, and again immediately when saving or recording a correction. Approve is unavailable while there are unsaved edits, while the stored draft fails the gate, or while the rules find problems in the current text. Saving stores the text and the Editor's rule results through `edit_draft`; a draft saved with findings stays in the queue and cannot be approved until it passes. The publish job runs every rule again before signing, so a wrong result stored here can delay a story but never publish a failing one.
- **Decisions**: approve, hold, reject (with a reason, kept to improve prompts), reopen, and ask for a new draft. A new draft is written by the next nightly run from the same source with the editor's note in the prompt, under the usual daily limits and spend guard, and is checked like every draft; this is the only way the Editor causes a Gemini call, and the Editor itself never calls Gemini.
- **Rating**: during shadow mode, the owner rates the model's draft from 1 (unusable) to 5 (publish as written), with optional notes.
- **History** lists earlier drafts of the same study and every decision on this one, with when, the move and the reason. Who made each decision is in the `decisions` table and the audit log.

Every change sends back the `updated_at` the Editor read. If someone or something changed the draft in between, the desk refuses with "The draft changed since it was opened; reload it", and nothing is overwritten.

### Editions

The edition builder starts from what edition assembly would build (the same `assembleEdition` the publish job uses): at most six stories, with up to two slots held for supportive-care stories while any are approved, minus anything retracted or flagged. The editor can reorder, take out and add stories; `checkEdition` runs on every change and names anything that would stop publishing, such as a seventh story or a supportive-care slot given to another story. Queuing asks for confirmation, listing the stories in reading order and when the next publish run is.

- An edition can be dated yesterday, today or tomorrow (UTC), and never older than the newest edition already published, because the app keeps only the newest.
- Queuing a date that is already published publishes it again (for a correction or an added story); it must keep every story already published that day that is not retracted.
- A queued edition can be cancelled or replaced until the publish job claims it. While the job holds it (`publishing`), it cannot be changed, so what is signed is what was queued.
- The screen links to the publish workflow, so the owner can start it at once instead of waiting for the next scheduled run (14:07, 17:07, 20:07 and 23:07 UTC).

### Corrections and retractions

- **A correction** is a note for readers (the correction note rules apply: at most 80 words, and every language rule), optionally with changed text that must pass the gate. It is saved on the story, and readers see it once the edition holding the story is queued and published again.
- **A retraction** needs a reason. The story leaves every later edition, and each edition published in the next 90 days lists its ID as retracted, so readers' apps remove it; readers who saved it see that it was retracted.
- **A flag** from the weekly sweep only asks the editor to look. The editor retracts the story or clears the flag with a reason (for example, that the notice found is about a different paper).

## Publish job

`.github/workflows/publish.yml` runs four times a day (14:07, 17:07, 20:07 and 23:07 UTC) and can be started by hand. When nothing is queued it stops after one database query. It needs three repository secrets: `PUBLISH_DATABASE_URL` (the desk as `chairside_publisher`), `EDITION_SIGNING_KEY` and `CLOUDFLARE_API_TOKEN`; until all three exist every run skips cleanly.

```mermaid
flowchart TD
  q["Edition queued in the Editor"] --> claim["Claim it: queued to publishing"]
  claim --> rules["Run every rule again on every story,<br/>the edition rules and the credits"]
  rules --> recheck["Ask Crossref and ClinicalTrials.gov<br/>about each source again"]
  recheck --> sign["Build edition v1, sign with Ed25519<br/>(the key must be one the app trusts)"]
  sign --> deploy["Deploy to the Worker chairside-edition"]
  deploy --> read["Read the file back from readchairside.com,<br/>byte for byte, and verify it with the app's code"]
  read --> done["Mark the edition and its stories published"]
  rules -- "any failure" --> failed["Mark failed, with the reason,<br/>shown in the Editor"]
  recheck -- "a source changed" --> failed
  deploy -- "deploy failed" --> failed
  read -- "not live after 10 tries" --> failed
```

1. **Claim.** The newest queued edition moves to `publishing`. An older queued date is marked failed (the app keeps only the newest edition; its stories stay approved). A claim left by a run that stopped is released as failed, with a note that readers may already have it.
2. **Check.** Every story is read back from the desk and every rule in [editorial-rules.md](editorial-rules.md) runs again (the same `assessStory`), with the edition rules (six stories, the supportive-care reservation, no duplicates, nothing retracted) and each story's credits (see [edition-format.md](edition-format.md)). Any failure stops the job and names the rule and story.
3. **Recheck the sources.** Crossref and ClinicalTrials.gov are asked about each story's source again. A retraction, withdrawal, expression of concern, or a trial that stopped stops the edition. A service that cannot be reached stops it only if that service was never able to check the source at intake.
4. **Sign.** The edition is serialized and signed with the Ed25519 private key from `EDITION_SIGNING_KEY`, which is written to a file only the runner can read and deleted as soon as signing is done. The job refuses to sign with a key whose public half is not in the app's trusted keys.
5. **Deploy.** Wrangler deploys `build/edition` (the file and `edge/edition/_headers`) to the Worker `chairside-edition`, which serves only `readchairside.com/edition/*`. Publishing never redeploys the website.
6. **Confirm.** The job reads `https://readchairside.com/edition/v1/latest.json` back, up to 10 times 15 seconds apart, checks it is byte for byte the file it signed, and verifies it with the app's own verification code (`readSignedEdition` in `chairside_model`). Only then does it mark the edition and its stories published, in one transaction, and record the run.

Whatever fails, the edition is marked failed with the reason, the Editor shows it, and readers keep what they had. The Actions log gets the same reason without any story text (`forPublicLog`): story labels keep only the story ID and quoted excerpts are dropped, because the logs of a public repository can be read by anyone and an approved story is not public until it is published. If the editor queues nothing on a given day, nothing publishes and readers keep the previous edition, clearly dated.

## Retraction sweep

`.github/workflows/sweep.yml` runs on Mondays at 09:23 UTC, as `chairside_pipeline`, and sends nothing to Gemini. It asks Crossref about every story published in the last year (retractions, withdrawals and expressions of concern) and ClinicalTrials.gov about every trial (stopped, withdrawn or gone), and raises a flag with the reason on any story whose source changed. A flag never changes what readers see: the editor decides in the Editor, and a retraction reaches readers with the next edition.

## Hosting

| Piece | Where | Deployed by |
| --- | --- | --- |
| The Editor | Worker `chairside-editor` (static assets only, `edge/editor/wrangler.jsonc`), at `desk.readchairside.com` behind Cloudflare Access | "Editor deploy" workflow, by hand |
| The edition file | Worker `chairside-edition` (static assets only, `edge/edition/wrangler.jsonc`), on the route `readchairside.com/edition/*` | The publish job |
| The website | Worker `chairside-site` | "Website deploy" workflow, by hand |

The Editor Worker has no `workers.dev` address and no route. Its only address is the custom domain `desk.readchairside.com`, attached on 16 December 2026 right after the Access application "Chairside desk" was set up to protect that hostname (one-time PIN login, one Allow policy naming the owner's address, 24-hour sessions). A custom domain must never be attached before Access protects it. Its security policy (`edge/editor/_headers`) allows scripts only from the Editor itself (plus `'wasm-unsafe-eval'` for the web engine) and network requests only to the desk's Supabase project. The deploy workflow checks the build, then checks that the live hostname answers only with Access's sign-in. See [decision 0012](decisions/0012-edition-on-its-own-worker.md) and [decision 0013](decisions/0013-editor-on-flutter-web-behind-access.md).
