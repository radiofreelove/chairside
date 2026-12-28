# Signed Edition Format

`/edition/v1/latest.json` wraps base64-encoded UTF-8 JSON bytes of `EditionPayload` alongside `key_id` (`2027-01` active, `2027-02` backup in `config/edition_keys.json`) and a 64-byte raw Ed25519 `signature`. Clients verify the signature and monotonic `published_at` watermark before decoding JSON.
