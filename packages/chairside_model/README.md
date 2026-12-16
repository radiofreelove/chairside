# chairside_model

The shared vocabulary of Chairside: edition format version 1, the signed envelope, the fixed enums, the four app palettes, type and layout tokens, fixed app copy and the reader's comfort settings. It has no runtime dependencies, so the reader app, the Editor, the pipeline and the publish job can all use it, and it compiles to JavaScript for the Editor.

## What is here

| File | Purpose |
| --- | --- |
| `lib/src/edition.dart` | `Edition`, `Story`, `GlossaryEntry`, `PrimarySource`, `StudyIdentifiers`; strict reading from JSON or bytes, compact payload bytes and pretty JSON |
| `lib/src/envelope.dart` | `SignedEditionEnvelope`: shape checks for the file at `/edition/v1/latest.json` |
| `lib/src/verify.dart` | `EditionVerifier` and `EditionPublicKey`: pure-Dart Ed25519 signature verification |
| `lib/src/enums.dart` | `CancerTag` (13), `EvidenceStage`, `Jurisdiction`, `ApprovalPathway`, `EditorialStatus`, `RetractionStatus`, `SourceAuthority` |
| `lib/src/dates.dart` | `CalendarDate` and strict UTC timestamps (`YYYY-MM-DDTHH:MM:SSZ`) |
| `lib/src/format_exception.dart` | `EditionFormatException`, which names the JSON path of the first problem, such as `$.stories[0].cancer_tag` |
| `lib/src/palettes.dart` | `ChairsideColor` with WCAG contrast, the four `Palette`s, `PaletteId.resolve` for iOS Increase Contrast, and `PaletteRules.violations` |
| `lib/src/tokens.dart` | `TypeRole`, `FontFamily`, `ComfortScale`, `ThumbHand`, `TextScaling` and `Layout` |
| `lib/src/copy.dart` | `AppCopy`, every fixed string in the app, and `formatEditionDate` |
| `lib/src/preferences.dart` | `FeedFilter` (All Cancer Advances, Saved, or one tag) and `ComfortSettings`, stored under `chairside.comfort.v1` |
| `lib/src/reader_storage.dart` | `EditionWatermark`, `shouldAcceptEdition`, `isEditionStale`, `SavedStory`, `reconcileSavedStories`, `toggleNod`, `parseTrustedHttpsUrl` and local storage constants |
| `schema/` | JSON Schemas (draft 2020-12) for the envelope and the payload |
| `test/goldens/` | Golden editions, a signed golden and the test public key |
| `tool/make_signed_golden.dart` | Remakes the signed golden with a throwaway key (needs `openssl`) |

## Usage

```dart
import 'package:chairside_model/chairside_model.dart';

final envelope = SignedEditionEnvelope.fromJsonText(downloadedText);
final verifier = EditionVerifier([trustedPublicKey]);
final edition = verifier.verifyAndRead(envelope);
for (final story in edition.stories) {
  print('${story.cancerTag.label}: ${story.headline}');
}

final palette = PaletteId.resolve(PaletteBase.warmDark, increaseContrast: true).palette;
assert(PaletteRules.violations(palette).isEmpty);
```

Reading an edition or an envelope throws `EditionFormatException` on the first field that breaks the format, and ignores unknown fields. Reading `ComfortSettings` never throws: each setting that is missing or unreadable falls back to its default.

## Tests

```sh
dart test
```

The envelope tests verify the golden signature with `openssl`, which must be on the path. The tests check the code against the JSON Schemas with a small validator in `test/support/mini_schema.dart`, which refuses any keyword it does not implement rather than ignoring it.

See [docs/edition-format.md](../../docs/edition-format.md) for the format and [docs/design-system.md](../../docs/design-system.md) for the palettes, tokens and copy.

## Remaking the signed golden

Only needed if the full golden edition changes, which within version 1 happens only to show a new optional field:

```sh
dart run tool/make_signed_golden.dart
```

It makes a new Ed25519 key in a temporary folder, signs the payload, writes `test/goldens/signed_edition.json` and `test/goldens/test_public_key.json`, and deletes the folder with the private key. The key ID stays `2000-01`.
