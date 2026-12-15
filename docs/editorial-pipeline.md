# Editorial pipeline

The pipeline is a Dart command-line program in `tools/pipeline` (Phase 3), run by GitHub Actions. It turns public sources into drafts in the desk. It never publishes; publishing is a separate job the editor starts (see [editor-desk.md](editor-desk.md)).

## Schedule

| Job | When (UTC) | What |
| --- | --- | --- |
| Nightly | 08:17 daily (about 3 a.m. Eastern) | Steps 1 to 7 below |
| Publish | On the editor's request | Step 9 |
| Retraction sweep | 09:23 every Monday | Re-checks every published story's sources |

Times use odd minutes so the runs avoid the top-of-the-hour queue on GitHub's shared runners. Final times are set in Phase 3.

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
3. **Integrity.** For each surviving candidate: Crossref for DOIs (retractions, withdrawals and removals drop the paper, an expression of concern quarantines it, and a work that is itself a correction or retraction notice is dropped); Europe PMC for the trial a PubMed record links to (used only when exactly one trial is linked); and ClinicalTrials.gov for that trial's status and primary outcomes. Terminated, withdrawn and suspended trials are quarantined. A service that cannot be reached is noted as `unavailable` and the candidate stays in; the publish step checks again.
4. **Triage.** A Flash-Lite batch decides whether each candidate is useful news for patients and assigns the cancer tag, evidence stage and supportive-care flag. Output is strict JSON validated against a schema; anything invalid is dropped and logged.
5. **Draft.** A Flash batch writes the badge, headline, Layer 1, Layer 2, study context and glossary from the fenced source text alone, as JSON matching the draft schema.
6. **Code checks and scoring.** Every rule in [editorial-rules.md](editorial-rules.md): language, limits, numeric and endpoint grounding, comparators, survival claims, the surrogate cap and the scoring gate. Results are stored with the draft, rule by rule.
7. **Fact-check.** A second Flash-Lite batch maps each claim in the draft to the source sentence that supports it. Unsupported claims are flagged for the editor, never silently fixed.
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
| NCI | Text is free of copyright unless noted; NCI asks to be credited | Full public text; story credits name NCI (Phase 4) |
| ClinicalTrials.gov | Free to all; attribute it, keep data current, show when it was processed and state changes; copyright applies outside the United States | Full record text; the time each record was fetched is kept with the candidate. Story credits that name ClinicalTrials.gov and show that date come with the publish step in Phase 4 |
| EMA | Content may be reproduced commercially with acknowledgement; third-party content excluded | Full public text; story credits name EMA (Phase 4) |
| GOV.UK (MHRA) | Open Government Licence v3.0, which allows commercial use with attribution | Full public text; story credits name MHRA and the licence (Phase 4) |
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
- Every address the name resolves to must be public. If any answer is private, loopback, link-local, shared, reserved or a documentation range, the request is refused. The connection then goes to the address that was checked, so a second, different DNS answer cannot redirect it.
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

### First live run

On 15 December 2026, `intake --via-proxy` read all twelve enabled sources without an error (192 requests). Of the items it found, 72 reached triage. The others were dropped before any model would see them: 54 had no cancer words, 35 were stale, 7 were corrections or errata found through Crossref, 3 were paywall teasers, 1 was a roundup page, 1 duplicated another item's study, and 1 was quarantined because its trial was terminated. The first night carries a backlog; later nights should be smaller because only new items count.

## Gemini calls

- Every call goes through `packages/chairside_gemini` and the spend guard. Scheduled batches pause once the month reaches $25; nothing runs past $30. See [gemini-and-budget.md](gemini-and-budget.md).
- Every request has a maximum output length, and batches are kept small, so no single job can move spend far.
- Prompts are versioned files in `tools/pipeline/prompts/`, reviewed like code.
- Every call writes a ledger row: time, job, model, model version, tokens in, out and thinking, estimated cost, batch or not.
- Model output is always parsed as JSON against a schema; free text is never trusted.

## Prompt-injection defenses

- Source text is XML-escaped and wrapped in a labeled block; the system instruction says everything inside is untrusted data.
- Model output can only fill fixed JSON fields; it cannot choose URLs, sources, tags outside the enums, or actions.
- Every number and comparison in the output must be found in the source by code.
- A person approves every story.

## Failure handling

| Failure | Effect |
| --- | --- |
| A source is down | That adapter is skipped and its health record updated; the run continues |
| Gemini returns an error or invalid JSON | The candidate stays at its last good step and is retried the next night, at most twice |
| The spend guard refuses | The run stops cleanly and records why; the editor sees a banner in the desk |
| The desk is unreachable | The run fails loudly; nothing is lost because candidates are refetched |
| A whole night fails | Readers keep the last edition; nothing publishes without the editor anyway |
