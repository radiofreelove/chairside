# Edition format

The edition is the only thing the reader app downloads. It is a static JSON file, signed with Ed25519, served at:

```text
https://readchairside.com/edition/v1/latest.json
```

This page is the draft specification. Phase 2 freezes it as version 1 in `packages/chairside_model`, with a JSON Schema and golden test files. After that, any incompatible change needs a new path (`/edition/v2/`) and an app update that reads both.

## Envelope

The file at the URL is an envelope. The edition itself travels as base64-encoded bytes so the signature covers exactly what was signed, with no JSON canonicalization questions.

```json
{
  "format": "chairside.signed-edition",
  "version": 1,
  "key_id": "2026-12",
  "payload": "<base64 of the edition JSON bytes>",
  "signature": "<base64 of the 64-byte Ed25519 signature over the payload bytes>"
}
```

| Field | Rule |
| --- | --- |
| `format` | Exactly `chairside.signed-edition` |
| `version` | Exactly `1` |
| `key_id` | Names one of the public keys compiled into the app |
| `payload` | Standard base64 of UTF-8 JSON, at most 512 KB decoded |
| `signature` | Standard base64 of an Ed25519 signature over the decoded payload bytes |

The app checks the envelope fields, looks up the key by `key_id`, verifies the signature, and only then parses the payload. Any failure rejects the whole file.

## Payload

```json
{
  "format": "chairside.edition",
  "version": 1,
  "edition_date": "2026-12-15",
  "published_at": "2026-12-15T14:02:11Z",
  "stories": [
    {
      "id": "6f1c0a52-8e2b-4c47-9a53-0d6f3a1c2b7e",
      "cancer_tag": "Supportive Care",
      "evidence_stage": "phase3_trial",
      "jurisdiction": "us",
      "approval_pathway": "none",
      "is_supportive_care": true,
      "badge": "Phase 3 trial, nausea prevention",
      "headline": "An added medicine reduced nausea after chemotherapy in a large trial.",
      "why_it_matters": "...",
      "layer_two_body": "...",
      "study_context": "...",
      "glossary": [
        { "term": "Phase 3 trial", "definition": "..." }
      ],
      "primary_source": {
        "title": "...",
        "publisher": "...",
        "url": "https://...",
        "published_on": "2026-12-01",
        "identifiers": { "doi": "...", "nct": "...", "pmid": "..." }
      },
      "correction_note": null,
      "updated_at": "2026-12-15T14:02:11Z"
    }
  ],
  "retracted_ids": []
}
```

The example text is illustrative only.

### Field rules

| Field | Rule |
| --- | --- |
| `edition_date` | ISO date. The app never replaces a cached edition with one whose date is earlier |
| `published_at` | ISO date-time in UTC |
| `stories` | 0 to 6 items, in reading order |
| `id` | UUID, stable across corrections |
| `cancer_tag`, `evidence_stage`, `jurisdiction`, `approval_pathway` | One of the values in [editorial-rules.md](editorial-rules.md#fixed-vocabularies) |
| Text fields | Already passed every rule in [editorial-rules.md](editorial-rules.md); the app re-checks lengths defensively and drops a story that fails |
| `primary_source.url` | `https` only |
| `identifiers` | Each key optional; omitted rather than null |
| `correction_note` | Null, or text of at most 80 words |
| `retracted_ids` | IDs of stories retracted in the last 90 days, so apps can mark saved copies |

Unknown fields are ignored, so new optional fields can be added within version 1.

## Keys and signing

- The signing key is an Ed25519 private key held only as a GitHub Actions secret used by the publish job.
- The app compiles in the current public key and the next one, so a rotation needs no emergency release. The rotation procedure is in [operations.md](operations.md#rotating-the-signing-key).
- `key_id` values are the year and month the key was created, for example `2026-12`.

## Serving

- `Content-Type: application/json`, `Cache-Control: public, max-age=300`, no cookies.
- Older editions are not published at stable URLs; the app needs only the latest.
- The publish job uploads the new file and then reads it back from the public URL and verifies it before reporting success.
