# Third-party notices

Chairside is under the [MIT License](LICENSE). The work below belongs to other people and keeps its own license.

## Fonts

Three variable fonts ship with the website, the Flutter design twin, and the iOS app. All are under the SIL Open Font License, Version 1.1. Each folder in `assets/fonts/` holds the full license text.

Every file is a changed copy: fewer weights, fewer characters, and a new name. The license lets a font author reserve a name, and a changed copy may not use a reserved name. The check was made against each license text on 2026-12-23.

### Chairside Display, made from Piazzolla

- Copyright notice: Copyright 2018 The Piazzolla Project Authors (https://github.com/huertatipografica/piazzolla)
- Upstream project: <https://github.com/huertatipografica/piazzolla>
- Source used: <https://registry.npmjs.org/@fontsource-variable/piazzolla/-/piazzolla-5.3.1.tgz>. Fontsource repackages the Google Fonts release of the upstream project.
- Reserved font names: none
- Changes: Fixed the optical size at 28, limited weight to 400 through 700, kept Latin letters and symbols, set lines closer together, removed hinting, and renamed.
- License text: [`assets/fonts/display/OFL.txt`](assets/fonts/display/OFL.txt)

| File | SHA-256 |
| --- | --- |
| `assets/fonts/display/ChairsideDisplay-Variable.ttf` | `0a6763e9e4c378aa6daa40ae5ae7d892e28e0a8480d15191e2ae839e40b774b5` |
| `assets/fonts/display/ChairsideDisplay-Variable.woff2` | `63fd64dab9563fcedbc5a4d892b6c4dc4e1726c6369b3789869a7fe48bba50f6` |

### Chairside Text, made from IBM Plex Sans

- Copyright notice: Copyright © 2017 IBM Corp. with Reserved Font Name "Plex"
- Upstream project: <https://github.com/IBM/plex>
- Source used: <https://registry.npmjs.org/@ibm/plex-sans-variable/-/plex-sans-variable-1.0.0.tgz>. IBM publishes this package from the upstream repository.
- Reserved font names: `Plex`
- Changes: Fixed the width at 100, limited weight to 400 through 700, kept Latin letters and symbols, removed hinting, and renamed.
- License text: [`assets/fonts/body/OFL.txt`](assets/fonts/body/OFL.txt)

| File | SHA-256 |
| --- | --- |
| `assets/fonts/body/ChairsideText-Variable.ttf` | `c19de9a9b254ff0b90501653e934d4c079b889e5b691f7978883fd97d72dbf18` |
| `assets/fonts/body/ChairsideText-Variable.woff2` | `159350b5b3731d2936bcb8ce5329d64a4e09ac2947e277346c41a384777c27ab` |

### Chairside Figures, made from Red Hat Mono

- Copyright notice: Copyright 2021 Red Hat, Inc., with Reserved Font Name Red Hat.
- Upstream project: <https://github.com/RedHatOfficial/RedHatFont>
- Source used: <https://github.com/RedHatOfficial/RedHatFont/raw/6bb1048a6402b0076ea04f42951ec66263cd1437/fonts/Mono/RedHatMono/variable/RedHatMono-VF.ttf>. Taken from the upstream repository at the pinned commit.
- Reserved font names: `Red Hat`
- Changes: Limited weight to 400 through 700, kept Latin letters and symbols, removed hinting, and renamed.
- License text: [`assets/fonts/mono/OFL.txt`](assets/fonts/mono/OFL.txt)

| File | SHA-256 |
| --- | --- |
| `assets/fonts/mono/ChairsideFigures-Variable.ttf` | `31ef62da063982be48d7699cee08fdfe661f916d1b640246915d741ee18753f9` |
| `assets/fonts/mono/ChairsideFigures-Variable.woff2` | `2f5dc105769eb825e7a3643791360e7b06a28239c303d7302617866303792e6c` |

## Dart packages

These packages run on the computers that build and publish Chairside. None of them is in the iPhone and iPad app, and none reaches a reader's browser, because the website ships no scripts. Each license was read in the package's own license file on 2026-12-23. [`pubspec.lock`](pubspec.lock) holds the exact versions and digests.

Three licenses appear: BSD-3-Clause, MIT, and Apache-2.0. The full text of each comes with the package, in the folder that `dart pub get` fills.

| Package | License | Copyright | Used by |
| --- | --- | --- | --- |
| `_fe_analyzer_shared` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `analyzer` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `args` | BSD-3-Clause | The Dart project authors | Engine |
| `async` | BSD-3-Clause | The Dart project authors | Engine, website builder |
| `boolean_selector` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `characters` | BSD-3-Clause | The Dart project authors | Design twin |
| `cli_config` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `cli_util` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `clock` | Apache-2.0 | Google Inc. | Design twin |
| `collection` | BSD-3-Clause | The Dart project authors | Engine, website builder, design twin |
| `convert` | BSD-3-Clause | The Dart project authors | Website builder |
| `convertlib` | BSD-3-Clause | Sudipto Chandra | Engine |
| `coverage` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `crypto` | BSD-3-Clause | The Dart project authors | Engine, website builder, design twin |
| `cryptography` | Apache-2.0 | Gohilla | Engine, website builder, design twin |
| `csslib` | BSD-3-Clause | The Dart project authors | Engine, website builder |
| `cupertino_ui` | BSD-3-Clause | The Flutter Authors | Design twin |
| `fake_async` | Apache-2.0 | Google Inc. | Tests and tools |
| `ffi` | BSD-3-Clause | The Dart project authors | Engine, website builder, design twin |
| `file` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `frontend_server_client` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `glob` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `hashlib` | BSD-3-Clause | Sudipto Chandra | Engine |
| `hotreloader` | Apache-2.0 | Vegard IT GmbH, RightbrainPro, and contributors | Website builder |
| `html` | MIT | James Graham and other contributors | Engine, website builder |
| `http` | BSD-3-Clause | The Dart project authors | Engine, website builder |
| `http_multi_server` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `http_parser` | BSD-3-Clause | The Dart project authors | Engine, website builder |
| `intl` | BSD-3-Clause | The Dart project authors | Design twin |
| `io` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `jaspr` | MIT | The Jaspr Authors | Website builder |
| `leak_tracker` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `leak_tracker_flutter_testing` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `leak_tracker_testing` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `lints` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `listen` | BSD-3-Clause | The Flutter Authors | Design twin |
| `logging` | BSD-3-Clause | The Dart project authors | Website builder |
| `matcher` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `material_color_utilities` | Apache-2.0 | Google LLC | Design twin |
| `meta` | BSD-3-Clause | The Dart project authors | Engine, website builder, design twin |
| `mime` | BSD-3-Clause | The Dart project authors | Website builder |
| `node_preamble` | MIT | Michael Bullington | Tests and tools |
| `package_config` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `path` | BSD-3-Clause | The Dart project authors | Engine, website builder, design twin |
| `petitparser` | MIT | Lukas Renggli | Engine |
| `pool` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `pub_semver` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `shelf` | BSD-3-Clause | The Dart project authors | Website builder |
| `shelf_gzip` | BSD-3-Clause | John Ryan | Website builder |
| `shelf_packages_handler` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `shelf_proxy` | BSD-3-Clause | The Dart project authors | Website builder |
| `shelf_static` | BSD-3-Clause | The Dart project authors | Website builder |
| `shelf_web_socket` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `source_map_stack_trace` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `source_maps` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `source_span` | BSD-3-Clause | The Dart project authors | Engine, website builder |
| `sqlite3` | MIT | Simon Binder | Tests and tools |
| `stack_trace` | BSD-3-Clause | The Dart project authors | Website builder |
| `stream_channel` | BSD-3-Clause | The Dart project authors | Website builder |
| `stream_transform` | BSD-3-Clause | The Dart project authors | Website builder |
| `string_scanner` | BSD-3-Clause | The Dart project authors | Engine, website builder |
| `term_glyph` | BSD-3-Clause | The Dart project authors | Engine, website builder |
| `test` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `test_api` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `test_core` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `typed_data` | BSD-3-Clause | The Dart project authors | Engine, website builder, design twin |
| `universal_web` | MIT | Kilian Schulte | Website builder |
| `vector_math` | BSD-3-Clause | The Flutter Authors | Design twin |
| `vm_service` | BSD-3-Clause | The Dart project authors | Website builder |
| `watcher` | BSD-3-Clause | The Dart project authors | Website builder |
| `web` | BSD-3-Clause | The Dart project authors | Engine, website builder |
| `web_socket` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `web_socket_channel` | BSD-3-Clause | The Dart project authors | Tests and tools |
| `webkit_inspection_protocol` | BSD-3-Clause | Google Inc | Tests and tools |
| `xml` | MIT | Lukas Renggli | Engine |
| `yaml` | MIT | The Dart project authors | Engine |

The design twin is built with the Flutter SDK, which is under the BSD-3-Clause license and belongs to the Flutter authors.

## Swift packages

There are none. The iPhone and iPad app in [`ios/Chairside`](ios/Chairside) uses only frameworks that Apple ships with iOS: SwiftUI, Foundation, CryptoKit, AVFoundation, UIKit, and StoreKit. The `check` command refuses anything else.
