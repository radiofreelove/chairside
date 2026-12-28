# Signed Edition Format

`/edition/v1/latest.json` and `/edition/v1/archive/YYYY-MM-DD.json` wrap base64-encoded UTF-8 JSON bytes of `EditionPayload` (`edition_date`, `published_at`, `summary`, `stories`, `drops`, `lifelines`, `resets`, `corrections`, and compiled `a2ui_surfaces`) alongside `key_id` (`2027-01` active, `2027-02` backup in `config/edition_keys.json`) and a 64-byte raw Ed25519 `signature`.

Active edition stories and practical drops stay inside a 14-day freshness window. When an item is retracted via `editorial-override.yml`, its body fields (`why_it_matters`, `takeaways`, `how_it_works`, `whats_missing`, `glossary` on stories; `body` and `skeptic_note` on drops) are replaced with the retraction notice or emptied in both `latest.json` and affected re-signed archives. Clients verify the Ed25519 signature and enforce a monotonic `published_at` anti-rollback watermark before decoding JSON.
