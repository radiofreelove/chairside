# Verify an edition yourself

Every Chairside edition is one static file, signed with Ed25519. The reader app checks the signature before it shows anything. You can run the same check yourself with standard tools, without trusting the app, the website or this repository's code.

The first public edition has not been published yet (16 December 2026). Until it is, `latest.json` answers 404, and you can practice on the signed sample edition in the tests (see [Practice on the sample](#practice-on-the-sample)).

## What you need

- `curl` and `jq`
- `base64` (GNU coreutils, or the macOS version)
- OpenSSL 3. The LibreSSL that ships with macOS may not support Ed25519 verification of raw input; `brew install openssl@3` gives you a version that does (inference: not tested on LibreSSL).

## The steps

1. Download the edition and the list of trusted public keys:

   ```sh
   curl -sSfo latest.json https://readchairside.com/edition/v1/latest.json
   curl -sSfo edition_keys.json https://raw.githubusercontent.com/radiofreelove/chairside/main/config/edition_keys.json
   ```

2. Find the key that signed this edition, and split the envelope into the signed bytes and the signature:

   ```sh
   KEY_ID=$(jq -r .key_id latest.json)
   KEY=$(jq -r --arg id "$KEY_ID" '.keys[$id]' edition_keys.json)
   jq -r .payload latest.json | base64 -d > payload.json
   jq -r .signature latest.json | base64 -d > signature.bin
   ```

   If `KEY` is `null`, the edition names a key that is not in the list, and the app would reject it.

3. Turn the raw 32-byte public key into a form OpenSSL reads. The twelve bytes in front are the fixed DER header for an Ed25519 public key (RFC 8410):

   ```sh
   { printf '\060\052\060\005\006\003\053\145\160\003\041\000'; printf '%s' "$KEY" | base64 -d; } > key.der
   openssl pkey -pubin -inform DER -in key.der -out key.pem
   ```

4. Verify:

   ```sh
   openssl pkeyutl -verify -pubin -inkey key.pem -rawin -in payload.json -sigfile signature.bin
   ```

   OpenSSL prints `Signature Verified Successfully` and exits with 0 for a genuine edition, and prints `Signature Verification Failure` and exits with 1 if even one byte of the payload has changed.

5. Read what you verified:

   ```sh
   jq '{edition_date, published_at, stories: [.stories[] | {headline, primary_source_url: .primary_source.url}]}' payload.json
   ```

## What this proves, and what it does not

A good signature proves that the payload was signed by whoever holds the private key for that key ID, and that not one byte changed after signing. It does not prove that a story is right. For that, each story links its primary source, and the [corrections log](https://readchairside.com/corrections) lists every correction and retraction.

The private key exists only as a GitHub Actions secret used by the publish job (see [privacy-and-security.md](privacy-and-security.md#secrets-inventory)). The public keys in [`config/edition_keys.json`](../config/edition_keys.json) must equal the keys compiled into the app (`trustedEditionKeys` in `packages/chairside_model/lib/src/verify.dart`), and a test fails if they differ. Key rotation is described in [operations.md](operations.md#rotating-the-signing-key).

The app does a little more than these steps: it also checks the envelope's `format` and `version` fields, the payload size limit and every field of the payload against format version 1. The full format is in [edition-format.md](edition-format.md).

## Practice on the sample

The tests include an edition signed with a throwaway key whose private half was deleted after signing. From a checkout of this repository:

```sh
cp packages/chairside_model/test/goldens/signed_edition.json latest.json
jq '{keys: {(.key_id): .public_key}}' packages/chairside_model/test/goldens/test_public_key.json > edition_keys.json
```

Then run steps 2 to 5. To see a failure, change one character of the `payload` string in `latest.json` and run steps 2 and 4 again.

These commands were run on 16 December 2026 with OpenSSL 3.0.13 against the sample: the untouched file verified, and the same file with one payload byte changed failed.

## Check it in Dart instead

`readSignedEdition` in [`packages/chairside_model`](../packages/chairside_model) is the reader the app and the publish job both use. Its signature check is plain Dart with no signing code, tested against the RFC 8032 test vectors, signatures made by OpenSSL, and malformed keys and signatures. See [edition-format.md](edition-format.md#envelope).
