# Third-party notices

Chairside bundles or depends on the following third-party work. Each keeps its own license.

## Fonts

All three font families are licensed under the SIL Open Font License, Version 1.1. The full license text for each is stored beside the font file, and `assets/fonts/fonts.json` records each file's SHA-256 checksum, source URL and retrieval date. CI fails if a font file changes or an unlisted font appears.

| Family | File | License text | Upstream project |
| --- | --- | --- | --- |
| Source Serif 4 | `assets/fonts/source-serif-4/SourceSerif4-Variable.ttf` | [OFL.txt](assets/fonts/source-serif-4/OFL.txt) | https://github.com/adobe-fonts/source-serif |
| Atkinson Hyperlegible Next | `assets/fonts/atkinson-hyperlegible-next/AtkinsonHyperlegibleNext-Variable.ttf` | [OFL.txt](assets/fonts/atkinson-hyperlegible-next/OFL.txt) | https://github.com/googlefonts/atkinson-hyperlegible-next |
| Atkinson Hyperlegible Mono | `assets/fonts/atkinson-hyperlegible-mono/AtkinsonHyperlegibleMono-Variable.ttf` | [OFL.txt](assets/fonts/atkinson-hyperlegible-mono/OFL.txt) | https://github.com/googlefonts/atkinson-hyperlegible-next-mono |

The files were retrieved on 15 December 2026 from the Google Fonts repository (`github.com/google/fonts`, `ofl/` directory) and renamed to drop the axis tags from their file names. Their contents are unchanged.

The website serves Latin subsets of the same three fonts as WOFF2 files under `site/web/fonts/`, made from the bundled files by `site/tool/make_web_fonts.sh` (fontTools `pyftsubset`). Subsetting is allowed by the OFL; none of the three licenses declares a Reserved Font Name. `fonts.json` lists each web file with its checksum and the bundled file it was derived from.

The OFL permits bundling the fonts with software. It does not permit selling the fonts by themselves, and modified versions may not use the reserved font names. See each license file for the exact terms.

## Dart and Flutter packages

Dart packages are fetched by `dart pub get` and are not stored in this repository. The exact versions are recorded in `pubspec.lock`. The packages used in Phase 0 (`args`, `crypto`, `http`, `path`, `lints`, `test` and their dependencies) are published by the Dart team under BSD-style licenses.

The website (`site`) adds `jaspr` (MIT), `html` (MIT, used only in tests) and their dependencies. Jaspr is used only at build time; the pages it generates contain no code from it.

The pipeline (`tools/pipeline`) adds `html` (MIT) and `xml` (MIT) for reading source pages and feeds, and `postgres` (BSD 3-Clause) for writing to the desk, with their dependencies. The pipeline runs only in GitHub Actions; nothing from it ships to readers.

The Editor (`apps/editor`) adds `material_ui` (BSD 3-Clause, the Flutter authors) for its widgets; `supabase` (MIT) with `gotrue`, `postgrest`, `realtime_client`, `storage_client`, `functions_client`, `supabase_common` and `yet_another_json_isolate` (all MIT) for the desk; `qr` (BSD 3-Clause) to draw the authenticator setup code; `web` (BSD 3-Clause) for the browser tab's storage; and their dependencies. Flutter writes the licenses of these packages and of its engine into the web build's `NOTICES` file. The build also carries the engine's Roboto fallback font (version 2.137, Apache-2.0, as its own name table states), which that file does not list, so it is recorded here. The Editor is used only by the desk's editors; nothing from it ships to readers.

The fonts are also packaged as `chairside_fonts` (`assets/fonts/pubspec.yaml`) so Flutter builds bundle them; the files and licenses are the ones listed above.

## Test and deploy tools (not shipped)

These Node packages run only in CI or on a maintainer's machine. Nothing from them reaches readers. Versions are pinned in each folder's `package-lock.json`.

| Package | Used for | License |
| --- | --- | --- |
| `axe-core` | Accessibility rules in `tools/site_a11y` | MPL-2.0 |
| `playwright` | Runs Chromium for the accessibility checks | Apache-2.0 |
| `wrangler` | Deploys the website, the edition and the Editor to Cloudflare from `edge/` | MIT or Apache-2.0 |

When the reader app ships, its About sheet will show every bundled license through Flutter's license registry, so the full notices travel with the app.
