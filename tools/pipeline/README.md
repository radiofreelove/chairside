# chairside_pipeline

The nightly editorial pipeline. It reads public sources, screens what it finds, checks integrity, and asks Gemini, in half-price batches inside the spend guard, to triage, draft and fact-check. Code checks every draft against the editorial rules and scores it. It never publishes. The design, the source list and its terms are in [docs/editorial-pipeline.md](../../docs/editorial-pipeline.md).

```sh
dart run chairside_pipeline:pipeline sources                 # list the sources in config/sources.json
dart run chairside_pipeline:pipeline intake                  # steps 1 to 3; prints a summary, writes nothing
dart run chairside_pipeline:pipeline intake --json           # every candidate and the reason it was kept or dropped
dart run chairside_pipeline:pipeline intake --source fda_medwatch
dart run chairside_pipeline:pipeline intake --via-proxy      # development behind an HTTPS proxy only
```

Run these from the repository root. `--config <path>` reads a different source list.

Exit codes: 0 every source worked, 1 at least one source failed (the others still ran), 64 usage error, 65 invalid source list, 66 unreadable file.

## Layout

| Folder | What it holds |
| --- | --- |
| `lib/src/net/` | The safe fetcher: address policy, redirect and retry handling, per-host pacing, and the `dart:io` transport that connects to the checked address |
| `lib/src/sources/` | Parsing and checking `config/sources.json` |
| `lib/src/adapters/` | One adapter per kind of source: feeds, the FDA approvals table, PubMed, Europe PMC, ClinicalTrials.gov and GOV.UK search |
| `lib/src/text/` | Turning HTML into plain public text |
| `lib/src/screen/` | Step 2: cancer words, freshness, item pages, the prefilter from `chairside_rules`, and study clustering |
| `lib/src/integrity/` | Step 3: Crossref, Europe PMC trial links and ClinicalTrials.gov status |
| `lib/src/registry/` | Reading ClinicalTrials.gov study records |
| `lib/src/ai/` | Steps 4 to 7: the untrusted-data envelope, triage, drafting with every code check and score, the fact check, the batch runner and the spend ledger |
| `prompts/` | The versioned system instructions for triage, drafting and the fact check. Change them only in a reviewed pull request; each draft records the prompt ids it was made with |
| `lib/src/desk_enums.dart` | Enums that exist only in the desk; their values match the database |

## Tests

```sh
cd tools/pipeline && dart test
```

Every network call in the tests goes to a fake transport and a fake resolver; nothing is fetched. The fixtures in `test/fixtures/` are made-up records in each source's shape. `schema_parity_test.dart` reads the enums in `supabase/migrations` and fails if any differs from the Dart enums. `source_config_test.dart` parses the real `config/sources.json`.

## Rules for this package

- Every request goes through `SafeFetcher`. Never construct an `HttpClient` or call `package:http` directly.
- Never send text from an `abstract_only` source beyond its title and abstract, and never fetch its item pages.
- Use the project's editorial address for NCBI and Crossref. Never put a person's name or address in a request.
- A source that fails must not stop the run; record it in the source's health and carry on.
- Every Gemini call goes through `BatchRunner`, which asks the spend guard first and writes a ledger row for every request. Never call `GeminiClient` directly from a step.
- Model output is data. Read it with the strict readers in `lib/src/ai/json_reading.dart`, and never let it choose a URL, a source or an action.
