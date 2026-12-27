# Changelog

All notable changes to Chairside are documented in UTC using Keep a Changelog format.

## [Unreleased] - 2026-12-27

### Added

- Initial 5-package Dart 3.14, Flutter 3.50, Jaspr 0.23.5, and A2UI v1.0 workspace.
- `chairside_core` with 82 pass-and-fail-tested `RuleId`s, Ed25519/SHA-256 crypto, integer `micro_usd` spend calculators, WCAG 2.2 AAA math, and single canonical `ChairsideStateMachine`.
- `chairside_a2ui` 16-component catalog over `a2ui_core: ^0.12.0` with fail-closed URL allowlisting.
- `chairside_site` zero-JavaScript 9-route static site (`script-src 'none'; style-src 'self'`) with verbatim Amanda dedication on `/about`.
- `chairside_engine` with `SafeHttpClient`, 20 source and grant-watchdog adapters, D1 `SpendBudgetGuard`, cross-tier Gemini pipeline (`store: false`), `ffmpeg` `-16 LUFS` `.m4a` encoder, pure-Dart BLAKE3 Cloudflare Direct Upload (`observability.enabled = false`), and 12 blocking repo checks.
- `chairside_app` universal iOS/iPadOS Flutter 3.50 client (`com.readchairside.app`) with frozen zero-Pod `AppDelegate.swift` and `PrivacyInfo.xcprivacy` locked in `config/ios_host_lock.json`.
- Nine SHA-40-pinned GitHub Actions workflows, 24 reference docs, 3 setup guides, 13 ADRs, and 16 Git-backed Wiki pages.
