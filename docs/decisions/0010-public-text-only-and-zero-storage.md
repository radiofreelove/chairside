# Models see public text only, and we keep little

- Status: accepted
- Date: 2026-12-23

## Context

The pipeline sends text to two companies. Journal abstracts are usually under copyright. Text from the internet can carry instructions meant for models. And nobody should have to ask whether Chairside sends anything about readers to an AI company.

## Decision

- **Public text only.** Models get the public text of one source, facts from the trial registry, and the draft. There is nothing about readers to send, because nothing about readers ever arrives.
- **Abstracts, never full articles.** The pipeline opens no publisher pages. Abstracts are read, summarized, and never republished.
- **Fences.** Source text is escaped and placed between tags, and the instructions say that it is data.
- **Storage off.** Every Gemini call sends `store: false`. A test fails if a call leaves it out.
- **Short memory.** Source text that is not in the public domain is deleted from our database 14 days after the decision about it.
- **Quiet logs.** Logs and issues never contain source text, drafts, or keys.

## Consequences

- `store: false` is not the same as no storage. Google keeps prompts and answers for 55 days to detect misuse ([usage policies](https://aistudio.google.com/docs/usage-policies), checked 2026-12-23). [How Chairside uses AI](../ai-use.md#what-the-companies-keep) says so in plain words.
- Cloudflare says that it neither keeps the text nor trains on it ([data usage](https://developers.cloudflare.com/workers-ai/platform/data-usage/), checked 2026-12-23).
- Details that stand only in the full article are missing from the cards.
- After 14 days the text behind an old decision is gone. The quotes that proved a published story stay in its audit record.

## Alternatives considered

- **Google's enterprise platform with no logging.** It needs an agreement and a different product. For public text the gain is small.
- **Keeping everything for later review.** Useful for debugging, but it would be a growing archive of other people's texts.
