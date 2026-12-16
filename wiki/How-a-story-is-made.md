# How a story is made

Every story passes through code, a model, code again and a person before it is signed and published. Only three of the nine steps cost money, and none of them can publish anything.

```mermaid
flowchart TD
  f["1 Fetch<br/>code"] --> d["2 Filter and dedupe<br/>code"]
  d --> i["3 Integrity<br/>code"]
  i --> t["4 Triage<br/>Gemini, batch"]
  t --> w["5 Draft<br/>Gemini, batch"]
  w --> c["6 Checks and scoring<br/>code"]
  c --> x["7 Fact-check<br/>Gemini, batch"]
  x --> r["8 Review<br/>a person"]
  r --> p["9 Publish<br/>code"]
```

1. **Fetch.** Each night a Dart program on GitHub Actions reads a reviewed list of public sources: the FDA, EMA and MHRA, PubMed, Europe PMC, ClinicalTrials.gov and the National Cancer Institute. The list, with each source's license terms, is [`config/sources.json`](../config/sources.json).
2. **Filter and dedupe.** Code drops items with no cancer words, stale items, animal-only and cell-line studies, protocols, errata, commentary, press releases and roundups. Items about the same study are grouped by DOI, NCT and PMID, and the most authoritative one is kept: a regulator over a journal over an institute or society.
3. **Integrity.** Code asks Crossref whether a paper was retracted or corrected, and ClinicalTrials.gov for the trial's status and primary outcomes. Retracted papers are dropped. Terminated, withdrawn and suspended trials are held back.
4. **Triage.** A small model says whether the item is useful news for patients and suggests its tags. Code refuses answers it can see are wrong.
5. **Draft.** A larger model writes the story from the source's public text alone, as fixed JSON fields. Code sets the source link itself.
6. **Checks and scoring.** Code runs every rule (see [Rules explained](Rules-explained.md)) and scores the draft. The model's own scores can only lower the result.
7. **Fact-check.** A second model call lists the source passage behind each claim. Code confirms each passage is really in the source, and flags any that is not.
8. **Review.** The editor reads the draft beside its source, with every finding highlighted, and approves, edits or rejects it.
9. **Publish.** Code runs every check again, re-asks Crossref and ClinicalTrials.gov, signs the edition with Ed25519, deploys one static file, reads it back and verifies it.

After publication, a weekly sweep asks Crossref and ClinicalTrials.gov about every story from the past year and puts any change in front of the editor. Corrections and retractions are published openly on the [corrections page](https://readchairside.com/corrections).

The full detail is in [editorial-pipeline.md](../docs/editorial-pipeline.md) and [editor-desk.md](../docs/editor-desk.md).
