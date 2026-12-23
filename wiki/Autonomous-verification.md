# Why trust automated news

No person reads a story before it goes out. That should make you careful, and it made us careful. This page says what stands between a mistake and a reader, and what can still go wrong.

## A doubt is enough

The system is built to say no. A number that cannot be found, a registry that does not answer, an auditor that is not sure: each of them keeps a story back. Nobody has to notice a problem for that to happen, because silence counts as no.

A missing story harms nobody. A wrong one can.

## Three companies, and no model grades itself

| Job | Made by |
| --- | --- |
| Writes | Google (Gemini Helium) |
| Looks for a word-for-word quote behind every fact | Meta (Llama 4 Scout) |
| Looks for spin, missing harms, and advice | Mistral AI (Mistral Small 3.1) |

A model can overlook its own mistakes, and a model from the same company may share them. So the writer never approves its own work, and a story needs a yes from both of the others.

## Code has the last word

Models can be talked into things. Code cannot.

- **Quotes.** When an auditor says "the source says so", code looks for that quote in the source, letter by letter.
- **Numbers.** [57 rules](Rules-explained.md) compare every number with its unit, its outcome, and its group.
- **Labels.** Code writes "Phase 3 trial" from the study's own record. A model cannot make weak evidence look strong.
- **Scores.** Evidence needs at least 20 of 25 points, and the total at least 80 of 100. Early studies get 16 points at most, so they never go out by themselves. When code and models disagree about a score, the lowest counts.

## What can still go wrong

- A sentence can be true and still leave a wrong impression.
- The most important finding of a study may not become the headline.
- A mistake in the source becomes a mistake in the story.
- All three models can miss the same thing.

[What code cannot check](../docs/editorial-rules.md#what-code-cannot-check) is the honest list. If you find such a mistake, please write to `editorial@readchairside.com`.

## The test before the start

Before anything is published automatically, a person compares 30 stories with their sources, line by line.

| What is checked | How many of 30 must be right |
| --- | --- |
| Numbers, units, and lengths of time | 30 |
| The right outcome, and no false claim of longer life | 30 |
| No hype and no medical advice | 30 |
| All six points of the checklist | 29 |

**Result: none yet.** The review has not taken place. It will stand here, on the [website](https://readchairside.com/editorial-standards), and in the [roadmap](../docs/roadmap.md#the-gate-of-phase-4), with every error. Until then, automatic publishing is switched off.
