# Design token pipeline

Colors, sizes, words, limits, and keys are written down once and copied by a program. No one types a color into CSS, Dart, or Swift.

## From settings to files

| You edit | What it holds |
| --- | --- |
| [`config/design_tokens.json`](../config/design_tokens.json) | Colors, type, spacing, targets, motion, fonts, and the drawings of the icons |
| [`config/edition_keys.json`](../config/edition_keys.json) | The public keys that may sign an edition |
| [`app_copy.dart`](../packages/chairside_core/lib/src/design/app_copy.dart) | Every fixed word in the app |
| Limits and vocabularies in [`chairside_core`](../packages/chairside_core/lib) | Word limits, topics, evidence labels, times |

Then run:

```sh
dart run chairside_engine codegen
```

It writes 21 files:

| File | Used by |
| --- | --- |
| [`tokens.g.css`](../apps/chairside_site/web/styles/tokens.g.css) and `favicon.svg` | Website |
| [`design_tokens.g.dart`](../apps/chairside_flutter/lib/generated/design_tokens.g.dart) | Design twin |
| [`ChairsideContract.swift`](../ios/Chairside/Generated/ChairsideContract.swift) and the launch color | iOS app |
| [`trusted_keys.g.dart`](../packages/chairside_core/lib/src/crypto/trusted_keys.g.dart) | Dart code that checks editions |
| Six files in [`test_vectors/`](../test_vectors) | Tests in Dart and Swift |
| Nine font files in the three apps, copied from [`assets/fonts/`](../assets/fonts) | Website, twin, iOS app |

The generated files are committed. A reviewer sees in the pull request what a change of one number does everywhere.

## What cannot go wrong quietly

- **A color with too little contrast, a target that is too small, or a surface that is too blue** stops code generation. The floors are in [`token_validator.dart`](../packages/chairside_core/lib/src/design/token_validator.dart) and are explained in [Design system](design-system.md#floors-that-every-palette-meets).
- **A generated file that was edited by hand** fails `dart run chairside_engine codegen --check`, which compares every byte. CI runs it.
- **A file that is not generated any more** is reported until someone deletes it.
- **A placeholder key** never gets into an app. It is left out, so nothing can be checked against it.
- **The public test key** `2000-01` is refused as a trusted key.
- **A page of documentation with an old color or word** fails `dart run chairside_engine check config_and_doc_parity`.

## Changing a color

1. Edit `config/design_tokens.json`.
2. Run `dart run chairside_engine codegen`. If a floor is broken, it says which one and by how much.
3. Make new pictures of the twin and look at each one, as [its guide](../apps/chairside_flutter/README.md) says.
4. Build the website with `dart run chairside_site` and look at it.
5. Update the tables in [Design system](design-system.md). The check tells you which rows are old.
6. Write down why in a decision record if the change is more than a small correction.

The guide for agents is [`chairside-design-sync`](../.agents/skills/chairside-design-sync/SKILL.md).

## Changing a word in the app

Edit `app_copy.dart`, run `codegen`, and update the table of words in [Design system](design-system.md#words). The Swift and Flutter apps then use the new text, and tests that look for a button by its name follow by themselves.
