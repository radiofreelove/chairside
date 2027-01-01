# Stitch Loops Governance

Stitch Loops (`google-labs-stitch[bot]`) executes inside bounded waves:
- Lane A: Dart, A2UI, Jaspr, Flutter UI, rules, and docs (5 to 10 orthogonal PRs max per wave, zero overlapping file edits).
- Lane B: `pubspec.lock` or `assets/**` updates, or owner-branch edits to `ios/**`, `.github/workflows/ios-release.yml`, `tool/ios_scope.sh`, or `config/ios_host_lock.json` (never `stitch/*`), triggering `xcode-27` (Xcode 27.2) non-booted simulator and `iphoneos` release packaging smoke on non-`stitch/*` PRs.
`chairside_engine check` Check #11 fails closed on any `stitch/*` branch modifying `apps/chairside_app/ios/**`, `.github/workflows/**`, `config/ai_models.json`, or `config/edition_keys.json` (and fails closed if `git diff` cannot verify branch history).
