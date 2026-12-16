# AI use

Google's Gemini does three narrow jobs in the nightly pipeline, and nothing else in the product.

| Job | What the model does | What code does with the answer |
| --- | --- | --- |
| Triage | Says whether an item is useful news for patients and suggests its tags | Refuses answers it can see are wrong, such as a regulatory decision from a journal, or a phase 3 tag on a phase 1 or non-randomized study |
| Draft | Writes the story from the source's public text, as fixed JSON fields | Runs every rule, keeps the lower of its own and the model's scores, sets the source link itself |
| Fact-check | Lists the source passage behind each claim | Confirms each passage is really in the source, and flags any that is not |

**What it sees:** public text only, meaning regulatory notices, registry records, public-domain government text, abstracts and open-access articles whose license allows it. Never closed-access publisher text, and never anything about readers.

**What it cannot do:** choose a source, set a link, introduce a number, raise a score, or publish. Source text is escaped and wrapped as untrusted data, so instructions hidden in a source cannot take over. A person approves every story.

**What it costs:** projected at about $4 to $13 a month, with a hard stop in code at $30. See [Costs](Costs.md).

**Why use it at all:** a first draft that already keeps to the limits, explains abbreviations and states a limit saves the editor most of the writing time, so one person can review a full edition every day. The checks assume the model will sometimes be wrong.

Separately, much of this repository's code and documentation was written with an AI coding assistant, as the commit trailers show. It all passes the same CI.

More: [ai-use.md](../docs/ai-use.md) and the prompts themselves in [`tools/pipeline/prompts`](../tools/pipeline/prompts).
