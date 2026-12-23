# Verify an edition

Every edition is signed. Anyone can check that the file on the website is exactly the file that Chairside signed, without trusting the app or this project's code. You need a terminal with `curl`, `jq`, and OpenSSL 3.

1. **Get the edition** from the website and **the public keys** from GitHub. Two different places are better than one.
2. **Unpack both.** The edition is an envelope with the news and its signature inside.
3. **Let OpenSSL compare them.** It prints `Signature Verified Successfully` or a failure.
4. **Change one character and try again.** Now it has to fail. That shows that the check is real.

[Verify an edition yourself](../docs/verify-an-edition.md) has every command, ready to copy. No live edition exists yet, so the page starts with a signed sample. An automated test runs its commands.

## What it proves, and what it does not

A good signature proves that nobody changed the edition on its way to you. It does not prove that a story is right. For that, follow the link in the story and compare. [Rules explained](Rules-explained.md) shows what code has compared already.

The app does the same check with Apple's CryptoKit, before it reads a single word. If the check fails, it keeps the last good edition and says so.
