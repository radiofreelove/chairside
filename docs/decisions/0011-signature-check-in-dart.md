# 0011: The edition signature is checked in Dart

- Status: accepted
- Date: 2026-12-15

## Context

The app must reject any edition that was not signed by the publish job (decision 0002). The first plan checked the signature in the app's Swift bridge with Apple's CryptoKit. That code could only be tested on macOS, which costs more runner time than Linux while the repository is private, and the Phase 4 gate asks for a test showing that the app's verification code rejects a tampered edition before the app exists. The publish job also needs the same check after it uploads.

## Decision

`chairside_model` holds the check: SHA-512 and Ed25519 verification in plain Dart (RFC 8032, section 5.1.7), and `readSignedEdition`, which checks the envelope, finds the key by `key_id` in `trustedEditionKeys`, verifies, and only then parses the payload. The reader app and the publish job both call it. Signing stays out of the package: the publish job signs with OpenSSL.

## Consequences

- One implementation, tested on every push on Linux, and in JavaScript for the parts the Editor can use.
- Verification works only on public data, so it needs no defence against timing attacks. It rejects non-canonical encodings and S at or above the group order.
- Hand-written cryptography carries a risk of a subtle bug. The tests cover the RFC 8032 vectors, OpenSSL signatures over many lengths, single-bit changes, wrong keys and malformed input. A bug is more likely to reject good editions than to accept forged ones, because acceptance needs the curve equation to hold for the decoded points (inference).
- The Swift bridge shrinks to speech, sharing and printing.

## Alternatives considered

- CryptoKit in the Swift bridge: Apple's audited code, but testable only on macOS runners, and the publish job would still need a second implementation.
- A third-party Dart package such as `cryptography` or `pinenacl`: well used, but adds a non-Flutter-team dependency to the reader app, which the app's dependency rules avoid.
