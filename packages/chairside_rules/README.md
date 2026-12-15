# chairside_rules

Every editorial rule in [docs/editorial-rules.md](../../docs/editorial-rules.md), as plain Dart functions with no I/O. The pipeline, the Editor (compiled to JavaScript) and the publish job run the same code, and the reader app uses `readerCheck` as a defensive length check. It depends only on `chairside_model`.

## What is here

| File | Purpose |
| --- | --- |
| `lib/src/findings.dart` | `RuleId` (every rule, with a stable ID; all blocking) and `Finding` |
| `lib/src/text.dart` | `countWords`, `countCharacters`, `splitSentences` |
| `lib/src/limits.dart` | `DraftField` with word and sentence limits, `checkFieldLimits`, `checkReaderQuestion` |
| `lib/src/language.dart` | The 12 banned stems with their allowed clinical phrases, punctuation, placeholders, `checkOmnibusHeadline` |
| `lib/src/prefilter.dart` | `prefilter` and `PrefilterReason`: drops candidates that are not human-study patient news |
| `lib/src/freshness.dart` | `freshnessWindowDays` (30 or 90) and `isFresh` |
| `lib/src/dedupe.dart` | `normalizeUrl`, `canonicalUrlKey`, `identifierKeys`, and `deduplicate` into clusters with a primary source |
| `lib/src/sha256.dart` | `sha256Hex`, a small SHA-256 that gives the same result in the VM and in JavaScript |
| `lib/src/numbers.dart` | `findNumbers` with units, endpoint families and normalization; `hazardComplement` |
| `lib/src/endpoints.dart` | `EndpointFamily` and where a sentence mentions each |
| `lib/src/grounding.dart` | `checkGrounding`: numbers, hazard ratio framing, absolute measures, endpoints, comparators, superiority and survival claims |
| `lib/src/scoring.dart` | `analyzeStory`, `codeSubscores` (with the surrogate-endpoint cap), `Subscores.lowerOf` and `checkGate` |
| `lib/src/editions.dart` | `assembleEdition` (6-story cap, 2-slot supportive-care reserve) and `checkEdition` |
| `lib/src/draft.dart` | `Draft`, `SourceRecord`, `validateDraft`, `validateCorrectionNote`, `readerCheck` |

## Usage

```dart
import 'package:chairside_rules/chairside_rules.dart';

final findings = validateDraft(draft, source);
final facts = analyzeStory(
  draft: draft.text,
  source: source.groundingText,
  stage: EvidenceStage.phase3Trial,
  pathway: ApprovalPathway.none,
  jurisdiction: Jurisdiction.us,
  isSupportiveCare: false,
);
final scores = codeSubscores(facts, draft.text).lowerOf(modelScores);
final gate = checkGate(scores, findingCount: findings.length);
if (!gate.passes) {
  // Show gate.reasons and each finding's rule, field, message and excerpt.
}
```

## Tests

```sh
dart test
```

`test/rule_coverage_test.dart` holds a passing and a failing case for every `RuleId` and fails if a new rule is added without both. The source texts in `test/support/fixtures.dart` are invented for the tests and describe no real study.
