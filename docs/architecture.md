# Architecture

Unified 5-package Dart 3.14 / Flutter 3.50 / Jaspr 0.23.5 / A2UI v1.0 workspace:

- `packages/chairside_core`: models, crypto, WCAG math, integer spend math, 82 `RuleId`s, and canonical `ChairsideStateMachine`.
- `packages/chairside_a2ui`: 16-component A2UI v1.0 catalog over `a2ui_core: ^0.12.0` + surface compiler/hydrator.
- `packages/chairside_engine`: `SafeHttpClient`, 17 discovery sources, D1 client, Gemini pipeline, `ffmpeg` `-16 LUFS` studio, BLAKE3 Cloudflare uploader, and 12 blocking repo checks.
- `apps/chairside_site`: zero-JS 9-route Jaspr static site.
- `apps/chairside_app`: universal iOS/iPadOS Flutter 3.50 app over frozen zero-Pod `AppDelegate.swift`.
