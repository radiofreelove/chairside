# Privacy and Security

Six immutable privacy invariants govern Chairside (`Data Not Collected`):

1. Strictly two anonymous, cookieless GET patterns in the iOS app (`latest.json` <= 1 MiB, `/audio/v1/*.m4a` <= 1.6 MiB on explicit user tap).
2. Ed25519 signature and monotonic `published_at` check before decoding JSON; SHA-256 verification before opening `.m4a` audio.
3. All personal state (lens, filters, saves, 280-char questions, notes, nods capped at 500, triage, script tokens, comfort) stays strictly on device.
4. Local storage directories mark `URLResourceValues.isExcludedFromBackup = true`.
5. Zero tracking, analytics, ads, crash SDKs, Firebase, Google Fonts CDN, CocoaPods, or third-party native iOS plugins.
6. Zero user data ever touches AI. Workers deploy with `observability.enabled = false`.
