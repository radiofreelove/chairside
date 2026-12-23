# Security

## Report a problem in private

Please do not open a public issue. Use one of these:

- [Report it on GitHub](https://github.com/radiofreelove/chairside/security/advisories/new), where only the maintainers can read it
- Write to `editorial@readchairside.com` with "Security" at the start of the subject

You get an answer within 5 working days. Tell us what you found, how to repeat it, and what someone could do with it. Please leave out health information, yours and anyone else's.

We do not pay rewards. We are glad to thank you by name in the [changelog](CHANGELOG.md) if you like. Good-faith research is welcome. Please test on your own copy, and do not send load to `readchairside.com`.

## What counts

Chairside has no accounts and collects nothing about readers, so there is no reader data to steal. These are the things worth protecting:

| What | Why |
| --- | --- |
| The signature of an edition | A forged edition could give sick people false news |
| The signing key | Whoever has it can sign an edition that apps accept |
| `GEMINI_API_KEY` and the spending caps | A leak or a bypass costs money |
| The Cloudflare tokens | They can change the website |
| The line between text and instructions | A source could try to steer a model |
| The rules | A way around them lets a false claim through |

[Privacy and security](docs/privacy-and-security.md#threats) lists each threat, what stops it, and what is left.

## What is in place

- **Signed editions.** The app checks an Ed25519 signature with Apple's CryptoKit before it reads a word, and refuses anything older than what it has already accepted. [Anyone can check it](docs/verify-an-edition.md) with OpenSSL.
- **Models without power.** They get public text and return text. They have no tools, no keys, and no way to publish.
- **Nothing stored on request.** Every call to Gemini sends `"store": false`, and the ledger refuses a row for a call without it.
- **Four spending caps.** They work separately, and a ledger that does not answer means no call. See [Spending caps](docs/spending-caps.md).
- **Keys in one place.** Secrets exist only in GitHub environments that `main` alone can use. Each reaches the one step that needs it.
- **Pinned parts.** Every GitHub Action is pinned to a commit of 40 digits, every Dart package to a hash. The iOS app uses no packages.
- **Read-only by default.** Every workflow starts with `contents: read`. The few jobs that may write are listed in [code](packages/chairside_engine/lib/src/docs/safety_checks.dart).
- **A check on every change.** `dart run chairside_engine check` looks for keys, trackers, scripts, unpinned actions, and calls that would store data.

## Supported versions

The newest version of the app, the website as it is live, and `main`. The app is not in the App Store yet.
