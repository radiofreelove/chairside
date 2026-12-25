# How a story is made

Every day at 10:17 UTC a program looks for new research. A study has to pass seven gates, one after another. Each gate can only say no. A study that gets stuck is dropped, and nobody waves it through.

```mermaid
flowchart TD
  S["12 public sources"] --> G1
  G1{"1. Reading<br/>Is it news for patients?"} -->|yes| G2
  G2{"2. Integrity<br/>Retracted, or stopped early?"} -->|no| G3
  G3{"3. Sorting<br/>What kind of evidence is it?"} -->|clear| G4
  G4["4. Writing<br/>Gemini Helium drafts a card"] --> G5
  G5{"5. Rules<br/>58 checks in code"} -->|all pass| G6
  G5 -->|one repair| G4
  G6{"6. Audit<br/>Two models from other makers"} -->|both agree| G7
  G7{"7. Publishing<br/>High enough scores?"} -->|yes| E["Signed edition<br/>six stories at most"]
  G1 -->|no| X["Dropped"]
  G2 -->|yes, or unknown| X
  G3 -->|unclear| X
  G5 -->|still wrong| X
  G6 -->|one says no| X
  G7 -->|no| X
  E --> W["Every Monday:<br/>has a journal retracted it?"]
  W -->|yes| R["Taken down, with a note"]
```

## The seven gates

| Gate | What happens |
| --- | --- |
| 1. Reading | The program reads 12 public sources, such as the FDA, the National Cancer Institute, and major journals. Opinion, advertising, animal studies, and old news are dropped. |
| 2. Integrity | Three registries are asked whether the paper was retracted or the trial stopped. If nobody can answer, the study does not go on. |
| 3. Sorting | Gemini Helium proposes what kind of news it is. Code confirms that from the study's own record, and code writes the evidence label. |
| 4. Writing | Gemini Helium writes a card from the public text, and from nothing else. |
| 5. Rules | [58 rules](Rules-explained.md) compare the card with the source. The writer gets one chance to repair it. |
| 6. Audit | [Two models from two other companies](Autonomous-verification.md) look for facts without a quote, for spin, and for advice. Both have to agree. |
| 7. Publishing | Code adds up the scores, keeps two places for news about comfort and symptoms, signs the edition, uploads it, and reads it back. |

On a day without a new story, the last edition stays. That is normal.

## What a story looks like

It has two layers. The first says what was found and why it matters, in a minute of reading. The second opens on demand: how the study worked, what is still not known, and the primary source with its publisher, publication date, and any trial number, PubMed ID, or DOI. Every story links to its source and names the models that wrote and checked it.

## After publication

- Every Monday the program asks the registries about each story of the past year. A retracted paper is taken down at once.
- A story can be corrected or withdrawn within minutes. [All corrections are public](https://readchairside.com/corrections).
- Saved copies on a phone get a warning when their story is withdrawn.

The full description is in [Autonomous pipeline](../docs/autonomous-pipeline.md).
