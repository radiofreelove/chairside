# Fonts

Three font families, bundled so that no font is ever fetched at runtime. Each folder holds the variable font file and its SIL Open Font License text.

| Folder | Family | Role |
| --- | --- | --- |
| `source-serif-4/` | Source Serif 4 | Masthead and headlines |
| `atkinson-hyperlegible-next/` | Atkinson Hyperlegible Next | Body text and labels |
| `atkinson-hyperlegible-mono/` | Atkinson Hyperlegible Mono | Badges and dates |

This folder is also the `chairside_fonts` Flutter package (`pubspec.yaml` here), so every Flutter app in the workspace bundles these same files. An app depends on `chairside_fonts` and names a family with the package prefix, for example `packages/chairside_fonts/Atkinson Hyperlegible Next`. The Editor (`apps/editor`) does this; the reader app will too.

`fonts.json` lists every font file with its SHA-256 checksum, license, source URL and retrieval date. `tools/repo_check` fails CI if a file changes, a listed file goes missing, or an unlisted font appears anywhere in the repository.

To add or update a font: download it from its publisher or the Google Fonts repository, place it here with its license text, record both checksums (`sha256sum`) in `fonts.json`, and update [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) and [docs/design-system.md](../../docs/design-system.md).
