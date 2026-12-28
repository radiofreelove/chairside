# Verify an Edition with OpenSSL 3

Every edition published at `https://readchairside.com/edition/v1/latest.json` is signed with Ed25519. Verify it locally using OpenSSL 3 and `jq`:

```sh
curl -sSfo latest.json https://readchairside.com/edition/v1/latest.json
curl -sSfo edition_keys.json https://raw.githubusercontent.com/radiofreelove/chairside/main/config/edition_keys.json

KEY_ID=$(jq -r .key_id latest.json)
KEY=$(jq -r --arg id "$KEY_ID" '.keys[$id]' edition_keys.json)
jq -r .payload latest.json | base64 -d > payload.json
jq -r .signature latest.json | base64 -d > signature.bin

{ printf '\060\052\060\005\006\003\053\145\160\003\041\000'; printf '%s' "$KEY" | base64 -d; } > key.der
openssl pkey -pubin -inform DER -in key.der -out key.pem
openssl pkeyutl -verify -pubin -inkey key.pem -rawin -in payload.json -sigfile signature.bin

AUDIO_URL=$(jq -r '.resets[0].audio.url // empty' payload.json)
if [ -n "$AUDIO_URL" ]; then
  EXPECTED_SHA=$(jq -r '.resets[0].audio.sha256' payload.json)
  curl -sSfo clip.m4a "$AUDIO_URL"
  printf '%s  clip.m4a\n' "$EXPECTED_SHA" | sha256sum -c -
fi
```
