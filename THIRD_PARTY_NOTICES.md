# Third-Party Notices and Font Licenses

Chairside bundles all reader typography and its SIL Open Font License text inside the client application (`app/assets/fonts/`) so the app makes zero runtime network calls to external font servers and renders complete font license notices in-app.

## 1. Bundled Offline Fonts (SIL Open Font License 1.1)

Full unmodified license text and upstream copyright notices are bundled in [`app/assets/fonts/OFL.txt`](app/assets/fonts/OFL.txt) and packaged inside the compiled mobile app via [`app/pubspec.yaml`](app/pubspec.yaml).

| Font Family | Bundled Asset & Version | Exact Upstream Copyright Notice & Reserved Font Name | License |
| --- | --- | --- | --- |
| Source Serif 4 | `app/assets/fonts/SourceSerif4.ttf` (`Version 4.004`) | `© 2014 - 2021 Adobe Systems Incorporated (http://www.adobe.com/), with Reserved Font Name ‘Source’.` | SIL Open Font License 1.1 (`OFL-1.1`) |
| Atkinson Hyperlegible Next | `app/assets/fonts/AtkinsonHyperlegibleNext.ttf` (`Version 2.001`) | `Copyright 2020-2024 The Atkinson Hyperlegible Next Project Authors (https://github.com/googlefonts/atkinson-hyperlegible-next)` (Braille Institute of America, Inc.) | SIL Open Font License 1.1 (`OFL-1.1`) |
| Atkinson Hyperlegible Mono | `app/assets/fonts/AtkinsonHyperlegibleMono.ttf` (`Version 2.001`) | `Copyright 2020-2024 The Atkinson Hyperlegible Mono Project Authors (https://github.com/googlefonts/atkinson-hyperlegible-next-mono)` (Braille Institute of America, Inc.) | SIL Open Font License 1.1 (`OFL-1.1`) |

### SIL Open Font License 1.1 Terms

See [`app/assets/fonts/OFL.txt`](app/assets/fonts/OFL.txt) (or `https://openfontlicense.org/` / `http://scripts.sil.org/OFL`) for the full unmodified text of the SIL Open Font License Version 1.1 (26 February 2007). In summary:

- Font files may be used, studied, modified, and redistributed freely alongside Chairside builds and source archives.
- Neither the Font Software nor any of its individual components may be sold by itself.
- Modified versions may not use the Reserved Font Name (`Source` for Source Serif 4) without explicit written permission from the Copyright Holder, and must remain under SIL OFL 1.1.
- Redistribution must retain the exact upstream copyright notices above and the full SIL OFL 1.1 license text (`app/assets/fonts/OFL.txt`).

---

## 2. Dart & Flutter Package Dependencies (`app/pubspec.yaml`)

| Package | Version Constraint | Copyright Holder / Authors | Usage in Chairside | License (`SPDX`) |
| --- | --- | --- | --- | --- |
| `flutter` | SDK `>=3.47.0` (CI `3.50.0`) | The Flutter Authors / Google LLC | Cross-platform mobile UI framework and engine | `BSD-3-Clause` |
| `flutter_test` | SDK | The Flutter Authors / Google LLC | Widget, accessibility, and unit test harness (`dev_dependencies`) | `BSD-3-Clause` |
| `material_ui` | `^1.13.0` | The Flutter Authors / Google LLC | Adaptive Material UI components (`package:material_ui/material_ui.dart`) | `BSD-3-Clause` |
| `cupertino_ui` | `^1.1.8` | The Flutter Authors / Google LLC | Adaptive Cupertino UI components (`package:cupertino_ui/cupertino_ui.dart`) | `BSD-3-Clause` |
| `flutter_riverpod` | `^2.6.1` | Remi Rousselet and Riverpod Contributors | Deterministic client state management | `MIT` |
| `shared_preferences` | `^2.3.2` | The Flutter Authors | 100% on-device storage (`UserDefaults` / `SharedPreferences`) for filters, comfort settings, bookmarks, local Quiet Nods, and offline cache | `BSD-3-Clause` |
| `http` | `^1.2.2` | The Dart Project Authors | Unparameterized read-only HTTPS REST feed client | `BSD-3-Clause` |
| `url_launcher` | `^6.3.0` | The Flutter Authors | Opening outbound `https://` primary-source links and `mailto:` editorial support in the system browser/mail client | `BSD-3-Clause` |
| `flutter_lints` | `^4.0.0` | The Flutter Authors | Static Dart lint rules (`app/analysis_options.yaml`, `dev_dependencies`) | `BSD-3-Clause` |

Transitive Dart/Flutter SDK dependencies resolved at build time in `app/pubspec.lock` retain their respective BSD-3-Clause, MIT, and Apache-2.0 notices as published on `pub.dev`.

---

## 3. Backend, Database, and Build Toolchain

| Component | Usage in Chairside | License (`SPDX`) |
| --- | --- | --- |
| Deno (`v2.x`) | Supabase Edge Function runtime and test runner (`supabase/functions/`) | `MIT` |
| PostgreSQL (`15+` via Supabase) | Relational storage and Row Level Security (`supabase/migrations/`) | `PostgreSQL` |
| Pillow (Python) | Offline brand icon generation helper (`tools/generate_brand_icons.py`) | `MIT-CMU` |
