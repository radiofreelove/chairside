# Verify an edition

Every edition is one static JSON file at `https://readchairside.com/edition/v1/latest.json`, signed with Ed25519. The app checks the signature before showing anything, and you can run the same check with `curl`, `jq`, `base64` and OpenSSL 3, without trusting the app, the website or this repository's code.

In outline:

1. Download `latest.json` and the trusted public keys in [`config/edition_keys.json`](../config/edition_keys.json).
2. Pick the key named by the edition's `key_id`, and decode the base64 `payload` and `signature`.
3. Wrap the raw 32-byte public key in the fixed 12-byte Ed25519 header so OpenSSL can read it.
4. Run `openssl pkeyutl -verify -rawin`. It prints `Signature Verified Successfully` for a genuine edition and `Signature Verification Failure` if even one byte has changed.

The exact commands, tested on 16 December 2026, are in [verify-an-edition.md](../docs/verify-an-edition.md). The first public edition is not out yet; until it is, the same commands work on the signed sample edition in the tests.

A good signature proves the file was signed by the holder of Chairside's key and has not changed since. It does not prove a story is right: for that, every story links its primary source, and every correction is listed on the [corrections page](https://readchairside.com/corrections).
