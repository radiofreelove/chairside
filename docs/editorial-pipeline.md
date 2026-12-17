# Editorial pipeline

The pipeline is a Dart command-line program in `tools/pipeline` (Phase 3), run by GitHub Actions. It turns public sources into drafts in the desk. It never publishes; publishing is a separate job the editor starts (see [editor-desk.md](editor-desk.md)).

## Schedule

| Job | When (UTC) | What |
| --- | --- | --- |
| Nightly, full run | 08:17 daily (about 3 a.m. Eastern) | Steps 1 to 7 below |
| Nightly, follow-ups | 11:47, 15:47 and 19:47 daily | Collect batches Google had not finished, then send the next step. Skips sources (`--skip-intake --intake-if-stale-hours 18`), reading them only if no enabled source was tried in the last 18 hours |
| Publish | 14:07, 17:07, 20:07 and 23:07 daily, and by hand (Phase 4) | Step 9, for an edition the editor queued; stops after one query when nothing is queued (see [editor-desk.md](editor-desk.md#publish-job)) |
| Retraction sweep | 09:23 every Monday (Phase 4) | Asks Crossref and ClinicalTrials.gov about every story published in the last year and flags changes for the editor (see [editor-desk.md](editor-desk.md#retraction-sweep)) |

All four nightly times are in `.github/workflows/nightly.yml`. Times use odd minutes so the runs avoid the top-of-the-hour queue on GitHub's shared runners, and the full run falls inside NCBI's overnight window for larger jobs (9 p.m. to 5 a.m. Eastern). Follow-ups skip reading sources unless `--intake-if-stale-hours 18` detects a missed full run.

Google aims to finish a batch within 24 hours, and often finishes sooner. Each run waits at most 10 minutes for a batch it sent and checks earlier batches once, so a runner is never left idle for long (standard GitHub-hosted Linux runners are free for public repositories, while private copies are billed against their monthly minutes). A batch still running is left for the next run. When batches finish quickly, the full run does all of steps 4 to 7 itself; when they do not, the follow-ups carry the work through by the afternoon. Expected runner time is about 15 to 25 minutes a day, or roughly 450 to 750 minutes a month, and at most about 2 hours on a day when every batch is slow (estimates; GitHub's own usage page is the record). For a private copy on GitHub's Free plan, the 2,000 included minutes a month (see [setup/accounts.md](setup/accounts.md)) must also cover CI. GitHub's billing page says that without a payment method on file, "usage is blocked once you consume the included compute usage" (github/docs, product billing for GitHub Actions, read 15 December 2026), so running out stops the pipeline rather than charging. Phase 4 adds the publish job (about 4 minutes on a day with nothing queued, so about 120 a month, plus a few minutes for each edition published), the weekly sweep (a few minutes a week) and the Editor's CI job, which tests and builds the Editor on every push (estimates, to be checked against the usage page once they run).

## The nine steps

```mermaid
flowchart TD
  f["1 Fetch<br/>code"] --> d["2 Filter and dedupe<br/>code"]
  d --> i["3 Integrity<br/>code"]
  i --> t["4 Triage<br/>Gemini Flash-Lite, batch"]
  t --> w["5 Draft<br/>Gemini Flash, batch"]
  w --> c["6 Code checks and scoring<br/>code"]
  c --> x["7 Fact-check<br/>Gemini Flash-Lite, batch"]
  x --> r["8 Editor review<br/>person"]
  r --> p["9 Publish<br/>code"]
```

Only steps 4, 5 and 7 cost money.

1. **Fetch.** Pull new items from the source list (below) through the safe fetcher (see [Fetch safety](#fetch-safety)). Each source records its health (last success, last error, item count) in the desk. A source that fails is skipped and the run continues.
2. **Filter and dedupe.** In this order, cheapest first: skip URLs the desk already holds; for broad regulator feeds, drop items with no cancer words; drop undated and stale items (freshness windows); fetch the item's own page where the source allows it; apply the human-study prefilter; then cluster by DOI, NCT and PMID and keep the most authoritative item per study. The rules are in [editorial-rules.md](editorial-rules.md#before-drafting).
3. **Integrity.** For each surviving candidate: Crossref for DOIs (`retraction`, `partial_retraction`, `withdrawal` and `removal` drop the paper, `expression_of_concern` quarantines it, and a work that is itself a correction or retraction notice is dropped); Europe PMC for the trial a PubMed record links to (used only when exactly one trial is linked); and ClinicalTrials.gov for that trial's status and primary outcomes. Terminated, withdrawn and suspended trials are quarantined, as are registry items whose NCT returns 404 (`trial_not_found`); missing NCT numbers linked from literature items are cleared before re-clustering against already-seen studies. A service that cannot be reached is noted as `unavailable` and the candidate stays in; the publish step checks again.
4. **Triage.** A Flash-Lite batch decides whether each candidate is useful news for patients and assigns the cancer tag, evidence stage, jurisdiction, approval pathway and supportive-care flag. Output is JSON constrained by a schema and then read strictly in code. When `is_patient_news` is true, code refuses answers it can see are wrong: a regulatory decision or safety notice from a journal or the registry, an approval pathway on anything but a regulatory decision, a phased trial that mismatches its phase or a non-randomized study tagged as a phase 2 or phase 3 trial (unphased randomized trials may use `phase2_trial` or `phase3_trial`), a systematic review whose source never says review or meta-analysis, and a Supportive Care tag without the supportive-care flag. When `is_patient_news` is false, the candidate retires as `not_news` and stage tags are not checked. For FDA, EMA and MHRA sources the jurisdiction comes from `config/sources.json`, not the model. A refused or invalid answer leaves the candidate to be retried, and passing triage resets prior failed triage attempts before drafting.
5. **Draft.** A Flash batch writes the badge, headline, Layer 1, Layer 2, study context, up to four glossary terms and its own four subscores from the fenced source text alone, as JSON matching the draft schema. The primary source URL is set by code from the candidate, never by the model.
6. **Code checks and scoring.** Every rule in [editorial-rules.md](editorial-rules.md): language, limits, numeric and endpoint grounding, comparators, survival claims, the surrogate cap and the scoring gate. Results are stored with the draft, rule by rule.
7. **Fact-check.** A second Flash-Lite batch lists each claim in the draft with the shortest passage copied from the source that supports it. Code then looks for each quoted passage in the source text (ignoring case, spacing and the XML escapes the model saw). A claim is flagged for the editor when the model doubts it or its quote is not really in the source. Nothing is silently fixed.
8. **Editor review.** In the desk. See [editor-desk.md](editor-desk.md).
9. **Publish.** Re-run every check, assemble the edition under the edition rules, sign it and deploy it. See [edition-format.md](edition-format.md).

## Sources

The list is `config/sources.json`. Sixteen sources were reviewed on 15 December 2026; twelve are enabled. Every source records the page its terms come from, a one-line summary of those terms and the date they were read, and the program refuses to start if any of that is missing.

| Source | Lane | Authority | Tier | How it is read | Enabled |
| --- | --- | --- | --- | --- | --- |
| FDA oncology approval notifications | Regulators | `us_fda` | Public domain | The approvals table, then each notice page | Yes |
| FDA press announcements | Regulators | `us_fda` | Public domain | RSS, cancer words required, then each page | Yes |
| FDA MedWatch safety alerts | Regulators | `us_fda` | Public domain | RSS, cancer words required, then each page | Yes |
| EMA news | Regulators | `nci_society` | Open access | RSS, cancer words required, then each page | Yes |
| MHRA pages about cancer | Regulators | `nci_society` | Open access | GOV.UK search API, cancer words required, then each page | Yes |
| PubMed: major general and oncology journals | Literature | `peer_reviewed_journal` | Abstract only | E-utilities search and fetch | Yes |
| PubMed: supportive and palliative care journals | Literature | `peer_reviewed_journal` | Abstract only | E-utilities search and fetch | Yes |
| PubMed: Cochrane reviews about cancer | Literature | `peer_reviewed_journal` | Abstract only | E-utilities search and fetch | Yes |
| Europe PMC: open-access cancer trials and guidelines | Literature | `peer_reviewed_journal` | Abstract only | Europe PMC REST search, title and abstract terms only | Yes |
| ClinicalTrials.gov: phase 3 cancer trials with new results | Trial registry | `secondary` | Public domain | API v2, results first posted in the last 10 days | Yes |
| NCI news releases | Institutes | `nci_society` | Public domain | RSS, then each page | Yes |
| NCI Cancer Currents blog | Institutes | `nci_society` | Public domain | RSS, then each page | Yes |
| EMA assessment reports | Regulators | `nci_society` | Open access | RSS | No: lists every revision of every report with no therapeutic area |
| ESMO news | Institutes | `nci_society` | Abstract only | RSS | No: all rights reserved, and the terms page could not be read |
| MASCC news | Institutes | `nci_society` | Abstract only | RSS | No: association news, not research |
| Health Canada recalls and alerts | Regulators | `nci_society` | Open access | RSS | No: commercial reproduction needs permission |

Studies that ESMO and MASCC cover still reach the desk through PubMed and the journals, so disabling their feeds loses little.

### What the terms say

| Source | What the terms page says (read 15 December 2026) | What the pipeline does |
| --- | --- | --- |
| FDA | Website content is not copyrighted unless noted and is in the public domain | Full public text, page by page |
| NCI | Text is free of copyright unless noted; NCI asks to be credited | Full public text; the story credit reads "Based on material from the National Cancer Institute." |
| ClinicalTrials.gov | Free to all; attribute it, keep data current, show when it was processed and state changes; copyright applies outside the United States | Full record text; the time each record was fetched is kept with the candidate. Any story that draws on a trial record, from the registry itself or from registry details added to a journal or agency item, gets the credit "Trial details from ClinicalTrials.gov record NCT..., read on [UTC date], summarized by Chairside." |
| EMA | Content may be reproduced commercially with acknowledgement; third-party content excluded | Full public text; the story credit reads "Source: European Medicines Agency." |
| GOV.UK (MHRA) | Open Government Licence v3.0, which allows commercial use with attribution | Full public text; the story credit names MHRA and adds the licence's attribution statement, "Contains public sector information licensed under the Open Government Licence v3.0." |
| PubMed (NLM) | NLM does not claim copyright on abstracts but publishers or authors may; no more than 3 requests a second; send `tool` and `email`; run large jobs between 9 p.m. and 5 a.m. Eastern | Title and abstract only; 400 ms between requests; the project address as `email`; the nightly run starts at 3:17 a.m. Eastern |
| Europe PMC | The copyright page sits behind a browser challenge and could not be read | Treated like PubMed: title and abstract only |
| Crossref | The REST API asks callers to identify themselves with `mailto` for the polite pool | Sends the project address |

### Authority and license tier

The authority decides which item wins when several describe the same study: `us_fda` beats `peer_reviewed_journal`, which beats `nci_society`, which beats `secondary`. `nci_society` covers national cancer institutes, regulators other than the FDA, and professional societies. The trial registry is `secondary`, so a journal article about a trial always wins over the registry entry.

The license tier decides what text may be sent to a model and kept (decision 0008):

| Tier | Text kept and sent | Item pages fetched |
| --- | --- | --- |
| `public_domain` | Full public text, up to 12,000 characters | Yes, where configured |
| `open_access` | Full public text, up to 12,000 characters | Yes, where configured |
| `abstract_only` | Title and abstract | Never; the program refuses a config that asks |

### Cancer words for broad feeds

FDA press releases, MedWatch, EMA news and the GOV.UK search cover every kind of medicine. For those sources only (`require_oncology_terms`), an item whose title and summary contain none of a fixed list of cancer words (cancer, tumor, leukemia, lymphoma, myeloma, metastatic, chemotherapy, CAR-T, and similar, matched as whole words) is dropped as `not_oncology` before any page is fetched.

## Fetch safety

Every request goes through one fetcher in `tools/pipeline/lib/src/net/`:

- HTTPS on port 443 only, to a host name. Address literals, user names in URLs, and names such as `localhost` are refused.
- Every address the name resolves to must be public. If any answer is private, loopback, link-local, shared, reserved or a documentation range, the request is refused. The connection goes to the checked primary address and falls back at most once to a checked alternate address family (for example IPv4 when IPv6 fails or answers 401 or 403), so a second, different DNS answer cannot redirect it.
- Redirects are followed by hand, at most five, and every hop is checked the same way. A redirect to plain HTTP is refused.
- Bodies over 5 MiB are cut off and refused; every request times out after 30 seconds.
- 429, 502, 503 and 504 answers and network errors are retried at most twice, honoring `Retry-After` up to 30 seconds.
- Requests to the same host are spaced: 400 ms for NCBI, 250 ms for everyone else.
- Every request sends the user agent `chairside-pipeline/1.0 (+https://readchairside.com; editorial@readchairside.com)`.

## Running it

The program is `dart run chairside_pipeline:pipeline` from the repository root.

| Command | What it does |
| --- | --- |
| `sources` | Prints the source list with each source's status |
| `intake` | Runs steps 1 to 3 and prints a summary; nothing is written anywhere |
| `intake --json` | The same, as JSON, with every candidate and its reason |
| `intake --source <id>` | Only the named sources (repeatable) |
| `intake --via-proxy` | Development only: sends requests through the `HTTPS_PROXY` in the environment and skips the local address checks, because the proxy resolves names itself. Workflows never use it |

Exit codes: 0 when every source worked, 1 when any source failed (the rest still ran), 64 for a usage error, 65 for an invalid source list, 66 for an unreadable file.

The nightly workflow runs `nightly`, which writes to the desk. It needs the `DESK_DATABASE_URL` environment variable and, unless `--skip-models` is given, `GEMINI_API_KEY` (see [setup/accounts.md](setup/accounts.md#phase-3-desk-and-pipeline)).

| Command | What it does |
| --- | --- |
| `nightly` | The full run: steps 1 to 7, written to the desk |
| `nightly --skip-intake` | A follow-up: reads no sources; collects earlier batches and sends the next steps |
| `nightly --skip-intake --intake-if-stale-hours <n>` | Same follow-up, but runs intake if no enabled source was tried in the last `n` hours |
| `nightly --skip-models` | Intake only: steps 1 to 3, written to the desk; sends nothing to Gemini and needs no API key |
| `nightly --wait-minutes <n>` | How long to wait for each new batch before leaving it running (default 10, at most 120) |

`nightly` exits 0 when the run succeeded or the spend guard stopped it (a stop is shown as a warning in the Actions log and recorded on the run), 1 when the run failed, 64 for a usage error, 69 when the desk cannot be reached, and 78 when a secret is missing or the connection string is unsafe. Error messages never repeat the connection string, and a password in an error is replaced with `[hidden]`.

From the Actions tab, the "Nightly pipeline" workflow can be run by hand in three modes: `intake-only` (the default, which costs nothing), `follow-up` and `full`.

## The desk is the pipeline's memory

Every step reads its work from the desk and writes its result back before the next step starts, so a run that is cut short loses nothing.

- **Candidates.** Every new item is stored, including ones dropped by code, so the same URL is never fetched into the desk twice. A dropped item keeps only its URL key, title, dates, identifiers and reason; its text is never stored. URLs fetched in the last 180 days count as known, and an item older than that is stale by the freshness rules anyway.
- **One story per study.** A study's cluster key counts as seen while a candidate for it waits for triage or a draft, or has been drafted. A later item about the same study is dropped as `study_seen_before`. A study triaged as not news, quarantined or failed does not block a later item, such as an approval after a journal article.
- **Daily limits.** Each UTC day, across the full run and its follow-ups, the pipeline sends at most 60 triage requests, 12 drafts and 12 fact checks. A follow-up only uses what the day has left: the desk counts the day's ledger rows plus requests in batches still pending from the day's runs. Work is taken most authoritative source first (`us_fda`, then journals, then NCI and societies), newest first within that. Whatever does not fit waits for the next day. These limits set the worst case in [gemini-and-budget.md](gemini-and-budget.md#batch-settings).
- **Drafts.** A draft is stored as soon as it is written and scored, whether or not it passes the gate, so the editor (and, in shadow mode, the owner's ratings) sees what the model produced and why it failed. Its fact check is added to the same row when that batch returns. A draft still has no fact check after three days only if every attempt failed; the desk shows that.
- **Attempts.** A model step that fails for a candidate (an API error, JSON that does not read, or an answer code refuses) counts one attempt. The third failed attempt marks the candidate `failed` for a person to look at. A batch that is still running is not a failure.
- **Unreadable batches.** When a batch returns at least two answers and none can be read, or at least three unreadable answers making up at least half of the batch (each an API error, or JSON without the fields the schema asks for), the unreadable answers are treated as a batch-level fault: an API change, or a schema the API did not apply. No unreadable answer costs its candidate an attempt (any readable answers in the same batch are still applied), the step's count is `<step>_unreadable`, and the run is recorded as `failed` with the most common error (grouped by base message regardless of key order), so the Health screen and the GitHub run (an error annotation, exit code 1) both show it. Scheduled follow-up runs later the same UTC day skip new batches for that step so sub-cap batches are not resent repeatedly; a manual run passes `--retry-unreadable` to retry after a fix, within the day's limits. Answers that read but that code refuses always count an attempt, however many there are. A single unreadable answer counts as that candidate's own failure, so a candidate that always breaks its answer still retires. Each stored error names what came back instead, such as "self_scores must be an object, but the answer has no self_scores (answer fields: badge, headline, ...)": field names and kinds of value, never the values.
- **Batches still running.** As soon as Google accepts a batch, its name, its step, its request keys and its estimate are written to the run's record (`pipeline_runs.counts.pending_batches`). A later run collects it, applies the answers, and only then removes it, so a batch is never paid for twice. While a batch is pending, its candidates are kept out of new batches, and its estimate counts against the month in the spend guard.
- **Run records.** Each run writes one `pipeline_runs` row: when it started and finished, `succeeded`, `stopped` (by the spend guard) or `failed` with the reason (an error, or an unreadable batch), its counts, and its spend added up from the ledger. A run left `running` for more than 7 hours (a cancelled job or a lost runner) is marked failed by the next run.
- **Keeping source text.** Text that is not public domain is cleared 14 days after the decision about it: the editor's, or the pipeline's own when triage says not news, integrity quarantines it, or it fails three times. Every run calls the desk's purge function before it finishes. Public-domain text (FDA, NCI, ClinicalTrials.gov) is kept.

### What a run records

The counts on each run record, for the desk's Health screen:

| Count | Meaning |
| --- | --- |
| `sources_read`, `sources_failed` | Sources fetched without and with an error (full runs only) |
| `new_items`, `new_<status>` | Items not seen before, in total and by where screening left them |
| `stored` | New candidates written to the desk |
| `batches_collected`, `batches_left_running` | Earlier batches finished tonight, and tonight's batches left for a later run |
| `triage_news`, `triage_not_news`, `triage_failed` | Triage answers |
| `drafted`, `drafts_passing_gate`, `draft_failed` | Drafts stored, how many pass the gate, and failed attempts |
| `fact_checked`, `fact_check_flags`, `fact_check_failed` | Fact checks stored, claims flagged for the editor, and failed attempts |
| `triage_unreadable`, `draft_unreadable`, `fact_check_unreadable` | Unreadable answers in a batch fault; these cost no attempt and fail the run |
| `unreadable` | Candidates whose source is no longer listed or whose text is gone |
| `purged` | Candidates whose stored source text was cleared |

### First live run

On 15 December 2026, `intake --via-proxy` read all twelve enabled sources without an error (192 requests). Of the items it found, 72 reached triage. The others were dropped before any model would see them: 54 had no cancer words, 35 were stale, 7 were corrections or errata found through Crossref, 3 were paywall teasers, 1 was a roundup page, 1 duplicated another item's study, and 1 was quarantined because its trial was terminated. The first night carries a backlog; later nights should be smaller because only new items count.

## Gemini calls

- Every call goes through `packages/chairside_gemini` and the spend guard. Scheduled batches pause once the month reaches $25; nothing runs past $30. See [gemini-and-budget.md](gemini-and-budget.md).
- Every request has a maximum output length, and batches are kept small, so no single job can move spend far.
- Every nightly call is a Batch API request at half price. The models, thinking levels and output allowances for each step are in [gemini-and-budget.md](gemini-and-budget.md#batch-settings).
- Prompts are versioned files in `tools/pipeline/prompts/` (`triage.v1.md`, `draft.v1.md`, `fact_check.v1.md`), reviewed like code. Each draft stores the prompt ids it was made with, such as `draft.v1+3f9a0c1d2b4e`: the version from the file name plus a hash of the prompt text and its output schema, so an edited prompt is visible even if nobody bumped the version.
- Every request writes a ledger row: time, job, model, model version, tokens in, out and thinking, estimated cost, batch name, and whether the API returned a complete answer. A request that fails costs nothing and is still recorded.
- Model output is always JSON constrained by a schema and then read strictly in code; free text is never trusted.
- A batch that has not finished when the run stops waiting keeps running at Google. Its estimate still counts against the month, and a later run collects it (see [The desk is the pipeline's memory](#the-desk-is-the-pipelines-memory)).

## Prompt-injection defenses

- Source text is XML-escaped and wrapped in a labeled `<untrusted_candidate_data>` block, with registry data in a separate `<clinicaltrials_registry_metadata>` block; the system instruction says everything inside is untrusted data. Because every `<` and `>` is escaped, nothing in a source can close the block.
- Model output can only fill fixed JSON fields; it cannot choose URLs, sources, tags outside the enums, or actions.
- Every number and comparison in the output must be found in the source by code.
- A person approves every story.

## Failure handling

| Failure | Effect |
| --- | --- |
| A source is down | That adapter is skipped and its health record updated (last error, consecutive failures); the run continues |
| Gemini returns an error or invalid JSON, or code refuses the answer | The candidate stays at its last good step and is retried by a later run; the third failed attempt marks it `failed` for a person |
| All of 2+ answers, or at least 3 and half of a batch, are unreadable | Readable answers still apply; no unreadable answer loses an attempt; the run is recorded as `failed` with the most common error and a GitHub error annotation; scheduled follow-ups pause that step until the next UTC day (manual runs pass `--retry-unreadable`) |
| A batch is still running | It is left at Google and collected by a later run; its candidates are not sent again |
| The spend guard refuses | Nothing more is sent; the run is recorded as `stopped` with the reason and shows a warning in the Actions log; the editor sees a banner in the desk |
| The desk is unreachable | The run fails loudly. Nothing is lost: items that were not stored are fetched again the next night while they are still fresh |
| A run is cut off (timeout, lost runner) | The next run marks it failed; batches it sent are still collected |
| A whole night fails | Readers keep the last edition; nothing publishes without the editor anyway |
