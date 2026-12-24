# How AI is used

AI writes every story. This page says which models do what, what they see, and what their makers keep. [How Chairside uses AI](../docs/ai-use.md) has the sources for each statement.

## The models

| Job | Model | Made by | Runs at |
| --- | --- | --- | --- |
| Sorts studies and writes the cards | Gemini Helium | Google | Google |
| Checks every fact against a quote | Llama 4 Scout | Meta | Cloudflare |
| Checks balance, harms, and advice | Mistral Small 3.1 | Mistral AI | Cloudflare |
| Stand-in for the first check | Llama 3.3 70B | Meta | Cloudflare |
| Stand-in for the second check | gpt-oss-20b | OpenAI | Cloudflare |

Gemini Helium uses brief thinking (`low`) when it sorts and when it writes, with limits of 1,600 and 4,000 output tokens. Every setting is in [`ai_models.json`](../config/ai_models.json).

You can read the exact instructions that each model gets: [sorting](../prompts/triage.v1.md), [writing](../prompts/draft.v1.md), [quotes](../prompts/audit_quotes.v1.md), and [balance](../prompts/audit_editorial.v1.md).

## What the models see

They see the public text of one study, facts from the trial registry, and the card. **They never see anything about you.** The app sends nothing about its readers, so there is nothing to pass on.

## What the companies keep

- **Google** does not use the text to improve its products on paid plans. Every request asks Google not to store it (`"store": false`). Google still keeps requests for 55 days to look for misuse.
- **Cloudflare** says that it keeps nothing after the answer and trains no model with it.

Checked on 2026-12-23. All of it is public text about studies and our own drafts.

## What AI cannot do here

It cannot publish, choose the evidence label, change a link, spend more than allowed, or change a rule. It has no tools, and nobody can chat with it. Code decides what goes out, and a person decides about the exceptions.

## Who built this

Claude, an AI model from Anthropic, wrote the code, the design, and these pages from the owner's plan. The owner approves changes to anything that touches safety, money, or privacy.

In the app, every story names the model that wrote it and the ones that checked it.
