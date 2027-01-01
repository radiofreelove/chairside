# Chairside Agent Constitution

This file governs autonomous maintenance by Google Antigravity and bounded polish runs by Stitch Loops (`google-labs-stitch[bot]`).

## Hard Safety and Scope Rules

1. Never commit secrets, `.pem` private keys, `.m4a` binaries, or local launch notes.
2. Never schedule recursive `resume_current_conversation: true` polling timers.
3. Never modify `apps/chairside_app/ios/**`, `.github/workflows/**`, `config/ai_models.json`, or `config/edition_keys.json` from any `stitch/*` branch.
4. Keep `apps/chairside_app` 100% iOS/iPadOS with zero `Podfile`, zero non-iOS platform folders, and zero third-party native iOS plugins.
5. Keep `packages/chairside_a2ui` pure Dart over `a2ui_core: ^0.12.0` (never import discontinued `genui` packages, `a2ui_flutter`, or `video_player`).
6. Keep `observability.enabled` set to `false` on both Cloudflare static-asset Workers.
7. Maintain house style across every tracked text file: straight ASCII quotes, zero en/em dashes, zero exclamation marks in Markdown prose or UI copy, zero emoji, zero task-marker stubs, and zero banned legacy terms.
8. Run `./tool/check_all.sh` locally on Linux before every push.

## Two-Lane Stitch Loops Governance

- Lane A (Dart, A2UI, Jaspr, Flutter UI, rules, and docs): consolidate 5 to 10 orthogonal PRs per wave with zero overlapping file edits. Never triggers macOS runners.
- Lane B (`pubspec.lock`, `assets/**`, or owner-approved `ios/**` and iOS CI config): runs `xcode-27` Xcode 27.2 simulator and `iphoneos` release packaging smoke via `ios-release.yml`. Manual TestFlight uploads run exclusively on `xcode-27` (Xcode 27.2, iOS 27.2 SDK) via `workflow_dispatch` from `main`.
