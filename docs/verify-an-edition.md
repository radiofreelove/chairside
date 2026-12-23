# Verify an edition yourself

Every edition is signed. With OpenSSL you can check in a minute that the file you downloaded is exactly the file that Chairside signed. You do not have to trust the app, the website, or this repository's code.

There is no live edition yet, so practice with the sample first. Its commands are run by [an automated test](../packages/chairside_engine/test/docs/verify_an_edition_test.dart), so they work as written.

You need `jq`, `base64`, and OpenSSL 3. Run `openssl version` first: some systems, Macs among them, come with LibreSSL instead, which may not know the options used here.

## Practice with the sample

Run this in the top folder of the repository, or in any folder that has a copy of `test_vectors`. It takes the signed sample and its public key out of the test file:

```sh
jq .envelope test_vectors/edition_valid_full.json > latest.json
jq '{keys: .trusted_keys}' test_vectors/edition_valid_full.json > edition_keys.json
```

Now check it:

```sh
KEY_ID=$(jq -r .key_id latest.json)
KEY=$(jq -r --arg id "$KEY_ID" '.keys[$id]' edition_keys.json)
jq -r .payload latest.json | base64 -d > payload.json
jq -r .signature latest.json | base64 -d > signature.bin

# An Ed25519 public key is 32 bytes. These 12 bytes in front of it
# turn it into the format that OpenSSL reads (RFC 8410).
{ printf '\060\052\060\005\006\003\053\145\160\003\041\000'; printf '%s' "$KEY" | base64 -d; } > key.der
openssl pkey -pubin -inform DER -in key.der -out key.pem

openssl pkeyutl -verify -pubin -inkey key.pem -rawin -in payload.json -sigfile signature.bin
```

The last line prints `Signature Verified Successfully`.

Then change one digit and see the check fail:

```sh
sed 's/2027-01-15/2027-01-16/' payload.json > changed.json
openssl pkeyutl -verify -pubin -inkey key.pem -rawin -in changed.json -sigfile signature.bin
```

This prints `Signature Verification Failure` and ends with an error code.

## Check the live edition

Download the edition from the website and the public keys from GitHub, then run the same check as above:

```sh
curl -sSfo latest.json https://readchairside.com/edition/v1/latest.json
curl -sSfo edition_keys.json https://raw.githubusercontent.com/radiofreelove/chairside/main/config/edition_keys.json
```

Two places are better than one. Someone who breaks into the website cannot change the keys on GitHub.

To read what you just checked, run `jq . payload.json`.

## What this proves

A good signature proves that the holder of the private key signed these exact bytes and that nobody changed them on the way.

It does not prove that a story is right. For that, open the source link in the story and compare. [Editorial rules](editorial-rules.md) lists what code checks before anything is signed, and what it cannot check.

It also does not prove that the edition is the newest one. The app remembers the newest edition it has accepted and refuses anything older. [Edition format](edition-format.md#what-a-reader-has-to-check) has the full list of what an app checks.

## If the check fails

Download both files again first, because a broken download looks the same. If it fails again, please [report it privately](../SECURITY.md). Do not use that edition.
