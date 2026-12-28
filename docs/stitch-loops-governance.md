# Stitch Loops Governance

Stitch Loops (`google-labs-stitch[bot]`) executes inside bounded waves:
- Lane A: Dart, A2UI, Jaspr, Flutter UI, rules, and docs (5 to 10 orthogonal PRs max per wave, zero overlapping file edits).
- Lane B: `pubspec.lock`, `assets/**`, or owner-approved `ios/**` edits triggering `macos-15-intel` packaging smoke.
`chairside_engine check` Check #11 rejects any `stitch/*` branch modifying `apps/chairside_app/ios/**`, `.github/workflows/**`, `config/ai_models.json`, or `config/edition_keys.json`.
