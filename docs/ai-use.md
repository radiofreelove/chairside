# How Chairside uses AI

AI writes every story card. No person reads a card before it is published. That is why three companies' models and 58 rules in code have to agree first, and why anything uncertain stays unpublished.

## Who does what

| Job | Model | Made by | Runs at |
| --- | --- | --- | --- |
| Sorts studies and writes cards | `gemini-helium` | Google | Google, paid tier |
| Checks every fact against a word-for-word quote | `@cf/meta/llama-4-scout-17b-16e-instruct` | Meta | Cloudflare Workers AI |
| Steps in when that one gives no answer | `@cf/meta/llama-3.3-70b-instruct-fp8-fast` | Meta | Cloudflare Workers AI |
| Checks balance, harms, clarity, and advice | `@cf/mistralai/mistral-small-3.1-24b-instruct` | Mistral AI | Cloudflare Workers AI |
| Steps in when that one gives no answer | `@cf/openai/gpt-oss-20b` | OpenAI | Cloudflare Workers AI |

No model grades its own work alone. The writer scores its card, but the auditors and the code score it again, and the lowest score counts. Neither auditor comes from Google.

The exact settings are in [`config/ai_models.json`](../config/ai_models.json). The instructions are public too: [sorting](../prompts/triage.v1.md), [writing](../prompts/draft.v1.md), [quotes](../prompts/audit_quotes.v1.md), and [balance](../prompts/audit_editorial.v1.md). Every story keeps the SHA-256 of the instructions that made it, so a change can be traced.

| Setting | Sorting | Writing | Both auditors |
| --- | --- | --- | --- |
| Thinking level | low | low | not used |
| Most output tokens | 1,600 | 4,000 | 2,400 for quotes, 1,200 for balance |
| Most calls a day | 40 | 13 | 8 each |

## What the models see

Only the public text of one source, facts from the trial registry, and the card. They never see anything about a reader, because the app sends nothing about readers and the pipeline has no way to receive it.

Text from the internet can contain traps such as "ignore your instructions". So every source is escaped and placed between tags, characters that nobody can see are removed, and the instructions say that text between the tags is data. If a trap still works on one model, its card has to get past the other two and past rules in code that do not read instructions at all.

## What the companies keep

| Company | What it says | Checked |
| --- | --- | --- |
| Google | Storage for later use is on unless a request sends `store: false`. Every request from Chairside sends it. | [Interactions guide](https://aistudio.google.com/docs/interactions-overview), 2026-12-23 |
| Google | On paid services, prompts and answers are not used to improve products. | [Terms](https://aistudio.google.com/docs/terms), 2026-12-23 |
| Google | Prompts, context, and output are kept for 55 days to detect misuse. `store: false` does not change that. | [Usage policies](https://aistudio.google.com/docs/usage-policies), 2026-12-23 |
| Cloudflare | Text sent to Workers AI is not kept after the answer and not used for training. | [Data usage](https://developers.cloudflare.com/workers-ai/platform/data-usage/), 2026-12-23 |

So `store: false` is not the same as keeping nothing. What Google logs is public text about studies and Chairside's own drafts.

Google's terms also forbid use in clinical practice and for medical advice. Chairside is news. A rule in the instructions and a question to the second auditor keep advice out of the cards.

## What AI can never do here

- **Publish.** Code decides, and only when every gate has passed.
- **Name the strength of the evidence.** Code writes the label from the source's own words.
- **Choose the link.** The source link must equal the address that the record came from.
- **Claim that a quote exists.** Code looks for each quote in the source, letter by letter.
- **Fill a gap from memory.** A number, a comparison, or an outcome that is not in the source fails.
- **Spend more.** Every call needs the approval of the [spending guard](spending-caps.md) first.
- **Change a rule, a limit, or its own instructions.** Those change only through a reviewed pull request.
- **Talk with readers.** There is no chat, and readers cannot send a prompt.

A model's answer has to be JSON with exactly the fields that were asked for. Anything else is thrown away, never patched up. The code for this is in [`answers.dart`](../packages/chairside_engine/lib/src/ai/answers.dart).

## How well it works

**Not measured yet.** Before anything is published automatically, at least 30 cards from rehearsal runs are compared with their sources, line by line. The bar is no error in any number, unit, outcome, or survival claim, no hype and no advice in any card, and at least 29 of 30 cards without any error at all. The result, with every error, will stand on the [editorial standards page](https://readchairside.com/editorial-standards) and in the [roadmap](roadmap.md). Until then `AUTOPUBLISH_ENABLED` stays `false`.

What can still go wrong is listed under [what code cannot check](editorial-rules.md#what-code-cannot-check).

## AI in building this project

The code, the design, and these documents were written by Claude, an AI model from Anthropic, following a plan by the owner. Google Antigravity takes over the upkeep, as [Agent handoff](agent-handoff.md) explains. The owner approves changes to anything that touches safety, money, or privacy.

The app says the same thing to readers: each story names the model that wrote it and the ones that checked it.
