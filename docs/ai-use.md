# How Chairside uses AI

This page says exactly where a language model is used in Chairside, what it can see, what it cannot do, and what stops it from going wrong. Readers get a shorter version on the [editorial standards](https://readchairside.com/editorial-standards) page. The technical detail is in [editorial-pipeline.md](editorial-pipeline.md), [editorial-rules.md](editorial-rules.md) and [gemini-and-budget.md](gemini-and-budget.md).

## The short version

- A model (Google's Gemini) writes the **first draft** of each story, and a second model call lists the source passage behind each claim. That is all it does in the product.
- It sees **public text only**: regulatory notices, trial registry records, public-domain government text, open-access articles whose license allows it, and abstracts. It never sees anything about readers, because no such data exists outside their devices.
- It **decides nothing**. Code chooses the sources, sets the link to the primary source, checks every claim and computes the scores. A person approves, edits or rejects every story.
- It is **capped**. Code refuses any call that could take the month past $30, and Google enforces a $40 project cap on top.

## Where the model is used

| Step | Model | What it does | What code does with the answer |
| --- | --- | --- | --- |
| Triage | `gemini-3.5-flash-lite`, batch | Says whether an item is useful news for patients, and suggests the cancer tag, evidence stage, jurisdiction and approval pathway | Reads the JSON strictly and refuses answers it can see are wrong, such as a regulatory decision from a journal, or a phase 3 tag on a phase 1 or non-randomized study. Jurisdiction for FDA, EMA and MHRA comes from config, not the model. |
| Draft | `gemini-3.8-flash`, batch | Writes the badge, headline, two layers, study context, up to four glossary terms and its own four scores | Runs every rule in [editorial-rules.md](editorial-rules.md) and keeps the lower of the model's score and the code's score for each measure. Sets the source link itself. |
| Fact-check | `gemini-3.5-flash-lite`, batch | Lists each claim with the shortest passage from the source that supports it | Looks for each quoted passage in the source. A claim whose quote is not really there, or that the model doubts, is flagged for the editor. Nothing is silently fixed. |
| Redraft (from Phase 4) | `gemini-3.8-flash` | Rewrites a draft when the editor asks, with the editor's note | The same checks as a first draft. |

The exact prompts are in [`tools/pipeline/prompts`](../tools/pipeline/prompts), versioned by file name. Model codes are pinned in [`config/gemini_models.json`](../config/gemini_models.json); a moving alias such as `-latest` is not used, so behavior and price change only through a reviewed edit.

## What the model cannot do

- **Choose what is published.** Only the editor can approve a story, in the private desk, signed in with an email link and an authenticator code.
- **Choose a source or a link.** Sources come from the reviewed list in [`config/sources.json`](../config/sources.json). The primary source URL is copied by code from the item, and a rule checks it matches character for character.
- **Raise a score.** The final score for each measure is the lower of the model's and the code's.
- **Introduce a number.** Every number in a draft must be in the source, with the same unit and the same endpoint.
- **Act on instructions hidden in a source.** Source text is XML-escaped and wrapped in a labeled block that the prompt calls untrusted data. Because every `<` and `>` is escaped, nothing in a source can close the block. The model's output can only fill fixed JSON fields.

## Why use a model at all

Turning a regulatory notice or a trial abstract into a few calm, plain sentences is slow, careful work. A first draft that already keeps to the word limits, explains abbreviations and states a limit saves the editor most of that time, so one person can review a full edition every day. The checks are built on the assumption that the model will sometimes be wrong: it is treated as a fast, untrusted junior writer whose every number is checked by code and whose every story is read by a person beside its source.

A draft the model cannot do well, for example because only a short abstract is public, is left for the editor to write by hand.

## What is sent, and what is kept

Only the source text for one item, the fixed instructions and a JSON schema are sent. Closed-access publisher text is never sent ([decision 0008](decisions/0008-public-text-only-to-ai.md)). Because only public text is sent, nothing private could reach Google whatever its terms say about use of API data.

The desk keeps non-public source text for 14 days after the editorial decision, then purges it. Drafts, decisions and the cost ledger are kept for the audit trail. See [privacy-and-security.md](privacy-and-security.md#data-retention).

## Google's terms

Google's Gemini API Additional Terms of Service say: "You may not use the Services in clinical practice, to provide medical advice, or in any manner that is overseen by or requires clearance or approval from a medical device regulatory agency." Chairside drafts general research news for a human editor and gives no individual advice. The owner reviewed this and accepted it on 15 December 2026; see [gemini-and-budget.md](gemini-and-budget.md#terms-of-use).

## AI in building Chairside

Separately from the product, much of this repository's code and documentation was written with an AI coding assistant, working under the rules in [AGENTS.md](../AGENTS.md). Commits made that way say so in their trailers. Every change, whoever or whatever wrote it, has to pass the same formatting, analysis, tests, repository checks and accessibility checks in CI.
