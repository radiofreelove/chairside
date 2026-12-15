# chairside_gemini

A small REST client for the Gemini Developer API, with cost estimates and the monthly spend guard. Used only by Chairside's back office (the pipeline and its tools). The reader app never depends on it.

## What is here

| File | Purpose |
| --- | --- |
| `lib/src/client.dart` | `GeminiClient`: `generate`, `generateText`, `countTokens`, `listModels`, and the Batch API calls `createBatch`, `getBatch` and `cancelBatch`; `GeminiException` with the key redacted |
| `lib/src/request.dart` | `GenerateRequest` (system instruction, output allowance, optional JSON schema and `ThinkingLevel`) and its high-side input token estimate |
| `lib/src/response.dart` | `GenerateResult` and `parseGenerateResponse`: text without thought parts, usage, finish and block reasons, model version |
| `lib/src/batch.dart` | `BatchJob`, `BatchItem` and `BatchState`; reads both the `BATCH_STATE_*` and `JOB_STATE_*` names and matches results to requests by key |
| `lib/src/usage.dart` | `TokenUsage`, read from a response's `usageMetadata` |
| `lib/src/pricing.dart` | `PriceTable` and `ModelPrice`; `costMicros` rounds up and bills thinking tokens as output |
| `lib/src/spend_guard.dart` | `SpendGuard` and `CallKind`: pause scheduled work at $25, stop everything at $30 |
| `lib/src/model_config.dart` | Loads `config/gemini_models.json` (roles, prices, limits) |
| `lib/src/money.dart` | Integer micro-dollar helpers and formatting |
| `bin/gemini_smoke.dart` | One small call to prove the key, billing and model work |

## Usage

```dart
import 'package:chairside_gemini/chairside_gemini.dart';

final config = GeminiModelConfig.load('config/gemini_models.json');
final client = GeminiClient(apiKey: apiKeyFromEnvironment);
final model = config.modelFor('triage');

final promptTokens = await client.countTokens(model: model, prompt: prompt);
final estimate = config.pricing.costMicros(
  model,
  TokenUsage(promptTokens: promptTokens, outputTokens: 512),
);
final decision = config.guard.check(
  monthToDateMicros: ledgerTotal,
  estimatedMicros: estimate,
  kind: CallKind.scheduled,
);
if (decision.allowed) {
  final result = await client.generateText(model: model, prompt: prompt, maxOutputTokens: 512);
  // Record result.usage in the ledger.
}
client.close();
```

## Smoke test

```sh
GEMINI_API_KEY=... dart run chairside_gemini:gemini_smoke [--model ID] [--month-to-date-usd N] [--list-models]
```

Exit codes: 0 success, 1 API or network error, 2 usage or config error, 3 refused by the spend guard.

## Tests

```sh
dart test
```

Tests use `MockClient` and never call the real API. See [docs/gemini-and-budget.md](../../docs/gemini-and-budget.md) for the budget rules.

## Batches

Inline batches are kept under 16 MiB (Google's guide asks for under 20 MB). Each request carries its key in the request metadata, and results are matched by that key, falling back to request order, which the API preserves. The pipeline's `BatchRunner` (in `tools/pipeline`) adds the spend guard, polling and the ledger.

Deduplication uses study identifiers in code, so there are no embedding calls. The ledger writer for the desk lives in the pipeline.
