# Stitch Loops Governance

Stitch Loops (`google-labs-stitch[bot]`) executes inside bounded waves:
- Lane A: Dart, A2UI, Jaspr, Flutter UI, rules, and docs (5 to 10 orthogonal PRs max per wave, zero overlapping file edits).
- Lane B: `pubspec.lock` or `assets/**` updates on `stitch/*` branches, or `ios/**` edits restricted strictly to owner branches (never `stitch/*`), triggering `macos-15-intel` packaging smoke.
`chairside_engine check` Check #11 fails closed on any `stitch/*` branch modifying `apps/chairside_app/ios/**`, `.github/workflows/**`, `config/ai_models.json`, or `config/edition_keys.json` (and fails closed if `git diff` cannot verify branch history).
