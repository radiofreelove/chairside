# Run it yourself

The code is MIT-licensed, so you can run Chairside's method for another field, another language or another country. The Chairside name and app icon are not covered by the code license, so a copy needs its own name and icon. Everything below is a starting map, not a supported product: there is one maintainer, and the code is written for Chairside first.

## Try it locally first

No API key and no cloud account are needed to run the tests, build the website or read the rules. The commands are in the [README](../README.md#run-it-locally) and [development.md](../docs/development.md).

## What is specific to cancer

| What | Where | Notes |
| --- | --- | --- |
| The source list and each source's license terms | [`config/sources.json`](../config/sources.json) | Each source records its authority and license tier; only text whose license allows it is sent to a model |
| The 13 topic tags | `packages/chairside_model/lib/src/enums.dart` and the desk migrations | The Editor and the app read the Dart list, and `tools/pipeline/test/schema_parity_test.dart` checks the database's list against it |
| Cancer words for broad regulator feeds | The pipeline's screening code | See [editorial-pipeline.md](../docs/editorial-pipeline.md#cancer-words-for-broad-feeds) |
| Endpoint families (overall survival, progression-free survival, response, safety) and the surrogate cap | `packages/chairside_rules/lib/src/endpoints.dart`, `scoring.dart` | Specific to clinical trials; a non-medical field would replace them |
| Banned words and their clinical exceptions | `packages/chairside_rules/lib/src/language.dart` | |
| Prompts | [`tools/pipeline/prompts`](../tools/pipeline/prompts) | Versioned by file name |
| Reader-facing words | `packages/chairside_model/lib/src/copy.dart` and the [`site`](../site) pages | |

## What you would set up

| Service | What for | Cost when this was written |
| --- | --- | --- |
| GitHub Actions | The nightly pipeline, the publish job, the weekly sweep and deploys | Free for public repositories |
| Supabase | The private desk database: apply the migrations in [`supabase/migrations`](../supabase/migrations) | Free plan |
| Cloudflare | Three Workers serving static files (configs in [`edge`](../edge)), and Access in front of the Editor | Free plans |
| Google AI Studio | A Gemini API key on a project used for nothing else, with a spend cap | Pay as you go; set your own limits in [`config/gemini_models.json`](../config/gemini_models.json) |
| Apple Developer Program | Only if you ship the app | $99 a year |

The secrets a deployment needs are listed in [privacy-and-security.md](../docs/privacy-and-security.md#secrets-inventory). The edition signing key is made with `tools/pipeline/tool/make_edition_key.sh`, and its public half must be added to both `config/edition_keys.json` and `trustedEditionKeys` in `packages/chairside_model/lib/src/verify.dart`. The owner's setup checklist, [docs/setup/accounts.md](../docs/setup/accounts.md), records every step taken for Chairside.

## Things to decide before you start

- **The model's terms.** Google's Gemini API terms forbid using the service "in clinical practice, to provide medical advice". Check the terms of any provider you use against what you publish.
- **Who edits.** The method assumes a person approves every story. Removing that step removes the main safeguard.
- **Copyright.** Summaries are original prose, closed-access text is never sent to a model, and non-public source text is purged 14 days after a decision. Check the terms of every source you add.
- **Privacy.** The design depends on the app never sending anything but one identical request. Adding accounts, analytics or notifications changes the privacy label and the whole threat model.
