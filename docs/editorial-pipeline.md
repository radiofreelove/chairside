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

1. **Fetch.** Pull new items from the source list (below). HTTPS only. Every hop, including redirects, is checked against private and local address ranges. Responses have size and time limits. Each adapter records fetch health (last success, last error, item counts) in the desk.
2. **Filter and dedupe.** Apply the human-study prefilter, freshness windows, URL hashing and identifier clustering from [editorial-rules.md](editorial-rules.md#before-drafting).
3. **Integrity.** Crossref and retraction checks for DOIs, Europe PMC links from papers to trials, ClinicalTrials.gov status and primary outcomes. Terminated and withdrawn trials are quarantined.
4. **Triage.** A Flash-Lite batch decides whether each candidate is useful news for patients and assigns the cancer tag, evidence stage and supportive-care flag. Output is strict JSON validated against a schema; anything invalid is dropped and logged.
5. **Draft.** A Flash batch writes the badge, headline, Layer 1, Layer 2, study context and glossary from the fenced source text alone, as JSON matching the draft schema.
6. **Code checks and scoring.** Every rule in [editorial-rules.md](editorial-rules.md): language, limits, numeric and endpoint grounding, comparators, survival claims, the surrogate cap and the scoring gate. Results are stored with the draft, rule by rule.
7. **Fact-check.** A second Flash-Lite batch maps each claim in the draft to the source sentence that supports it. Unsupported claims are flagged for the editor, never silently fixed.
8. **Editor review.** In the desk. See [editor-desk.md](editor-desk.md).
9. **Publish.** Re-run every check, assemble the edition under the edition rules, sign it and deploy it. See [edition-format.md](edition-format.md).

## Sources

About 26 public feeds and APIs in four lanes. The exact list, each source's terms of use and its adapter are fixed and reviewed in Phase 3, and kept in `config/sources.json`.

| Lane | Examples |
| --- | --- |
| Regulators | FDA oncology approvals and safety communications, openFDA, EMA, MHRA, Health Canada |
| Literature | PubMed, Europe PMC, open-access journal feeds |
| Trial registry | ClinicalTrials.gov API v2 |
| Institutes and societies | NCI, ESMO, MASCC and similar guideline and patient-education bodies |

Each source has an authority level (`us_fda`, `peer_reviewed_journal`, `nci_society` or `secondary`) and a license tier that decides what text may be sent to a model.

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
