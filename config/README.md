# Configuration

| File | Read by | Purpose |
| --- | --- | --- |
| `gemini_models.json` | `packages/chairside_gemini` | Which Gemini model does each job, list prices per million tokens, the batch discount, and the monthly spend limits |

Change these files only through a reviewed pull request, and update [docs/gemini-and-budget.md](../docs/gemini-and-budget.md) in the same change. When prices are confirmed on Google's pricing page, set `"verified": true` and update `"checked_on"`.

Later phases add `sources.json` (the pipeline's source list) here.
