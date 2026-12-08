# Third-Party Notices and Font Licenses

Chairside bundles all reader typography inside the client application (`app/assets/fonts/`) so the app makes zero runtime network calls to external font servers.

## 1. Bundled Offline Fonts

| Font Family | Bundled Asset | Rights Holder | License |
| --- | --- | --- | --- |
| Source Serif 4 | `app/assets/fonts/SourceSerif4.ttf` | Adobe Systems Incorporated | SIL Open Font License 1.1 (`OFL-1.1`) |
| Atkinson Hyperlegible Next | `app/assets/fonts/AtkinsonHyperlegibleNext.ttf` | Braille Institute of America, Inc. | SIL Open Font License 1.1 (`OFL-1.1`) |
| Atkinson Hyperlegible Mono | `app/assets/fonts/AtkinsonHyperlegibleMono.ttf` | Braille Institute of America, Inc. | SIL Open Font License 1.1 (`OFL-1.1`) |

### SIL Open Font License 1.1 Summary

Full license text: https://openfontlicense.org/

Under the SIL Open Font License 1.1:

- Font files may be used, studied, modified, and redistributed freely alongside Chairside builds and source archives.
- Bundled font files may not be sold by themselves as standalone commercial products.
- Modified versions may not use Reserved Font Names unless explicit written permission is granted by the respective copyright holder, and must remain under the SIL Open Font License 1.1.
- Redistribution must retain the copyright notice and license terms above.

---

## 2. Core Open-Source Dependencies and Toolchain

| Component | Usage in Chairside | License |
| --- | --- | --- |
| Flutter SDK (`>=3.47.0`, CI `3.50.0`) | Cross-platform native UI framework (`app/`) | BSD-3-Clause |
| `material_ui` (`^1.13.0`) | Adaptive Material UI controls (`app/pubspec.yaml`) | BSD-3-Clause |
| `cupertino_ui` (`^1.1.8`) | Adaptive Cupertino controls (`app/pubspec.yaml`) | BSD-3-Clause |
| `flutter_riverpod` (`^2.6.1`) | Deterministic client state management | MIT |
| `shared_preferences` (`^2.3.2`) | Local-only on-device storage for filters, comfort settings, bookmarks, nods, and offline cache | BSD-3-Clause |
| `http` (`^1.2.2`) | Unparameterized REST feed client | BSD-3-Clause |
| `url_launcher` (`^6.3.0`) | Outbound `https://` primary-source links and `mailto:` issue reporting | BSD-3-Clause |
| `flutter_lints` (`^4.0.0`) | Static Dart lint configuration (`app/analysis_options.yaml`) | BSD-3-Clause |
| Deno (`v2.x`) | Edge Function runtime and test runner (`supabase/functions/`) | MIT |
| PostgreSQL (`15+` via Supabase) | Relational storage and Row Level Security (`supabase/migrations/`) | PostgreSQL License |
| Pillow (Python) | Offline icon generation helper (`tools/generate_brand_icons.py`) | MIT-CMU |
