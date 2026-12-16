# Edition format

The edition is the only thing the reader app downloads. It is a static JSON file, signed with Ed25519, served at:

```text
https://readchairside.com/edition/v1/latest.json
```

Version 1 was frozen on 15 December 2026. The code in `packages/chairside_model` is the reference reader and writer, and these files pin the format down:

| File | What it is |
| --- | --- |
| `packages/chairside_model/schema/signed-edition.v1.schema.json` | JSON Schema (draft 2020-12) for the envelope |
| `packages/chairside_model/schema/edition.v1.schema.json` | JSON Schema (draft 2020-12) for the payload |
| `packages/chairside_model/test/goldens/edition_full.json` | A full edition: 6 invented stories, 2 of them supportive care, a correction note, every identifier variant and a retracted ID |
| `packages/chairside_model/test/goldens/edition_empty.json` | An edition with no stories |
| `packages/chairside_model/test/goldens/edition_credits.json` | The full edition with two story credits, the first optional field added within version 1 (15 December 2026) |
| `packages/chairside_model/test/goldens/signed_edition.json` | The full edition signed with a test key |
| `packages/chairside_model/test/goldens/test_public_key.json` | The test key's public half; the private half was deleted after signing |

The tests check that the code and both schemas accept every golden file and reject a shared list of broken variants, that the code also rejects what a schema cannot express (such as a story ID repeated, or listed in `retracted_ids` too), that every golden file reads and writes back byte for byte, and that the golden signature verifies with OpenSSL and fails when one payload byte changes. `readSignedEdition`, the app's reader, is tested the same way: it accepts the golden file with the test key and rejects a changed payload byte at any position, a story rewritten into another valid edition, a changed signature, another key's signature, an unknown `key_id`, and every file when given only the shipped keys, which never include the test key. The schemas use only core keywords (types, `const`, `enum`, `pattern`, lengths, `required` and local `$ref`), so any JSON Schema validator can check an edition.

Any incompatible change needs a new path (`/edition/v2/`) and an app update that reads both. Within version 1, the golden files change only to show a new optional field, and the app must still read every earlier one.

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
| `key_id` | `YYYY-MM`, naming one of the public keys compiled into the app |
| `payload` | Standard base64 with padding (no line breaks, no URL-safe alphabet) of UTF-8 JSON, 1 byte to 512 KB (524,288 bytes) decoded |
| `signature` | Standard base64 with padding of the 64-byte Ed25519 signature over the decoded payload bytes (88 characters) |

The app checks the envelope fields, looks up the key by `key_id`, verifies the signature, and only then parses the payload. Any failure rejects the whole file. `readSignedEdition` in `chairside_model` does all four steps; the reader app and the publish job both use it.

The signature check is plain Dart: SHA-512 (FIPS 180-4) and Ed25519 verification (RFC 8032, section 5.1.7), with no signing code. It is tested against the NIST SHA-512 examples, the RFC 8032 test vectors, signatures made by OpenSSL, and malformed keys and signatures (wrong lengths, non-canonical points, and S plus the group order). The hash and signature tests also run compiled to JavaScript in CI.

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
| `edition_date` | A real calendar date, `YYYY-MM-DD`. The app never replaces a cached edition with one whose date is earlier |
| `published_at`, `updated_at` | UTC, written exactly `YYYY-MM-DDTHH:MM:SSZ` (no fractions, no offsets) |
| `stories` | 0 to 6 items, in reading order; no ID twice |
| `id` | Lowercase UUID, stable across corrections |
| `cancer_tag`, `evidence_stage`, `jurisdiction`, `approval_pathway` | One of the values in [editorial-rules.md](editorial-rules.md#fixed-vocabularies) |
| `is_supportive_care` | `true` or `false` |
| Text fields | At least one character that is not a space. Already passed every rule in [editorial-rules.md](editorial-rules.md); the app re-checks lengths defensively and drops a story that fails |
| `glossary` | Required; may be empty. Each entry has a non-blank `term` and `definition` |
| `primary_source.url` | `https` only, with a host and no spaces |
| `primary_source.published_on` | A real calendar date, `YYYY-MM-DD` |
| `primary_source.credit` | Optional; omitted when there is none, never null. 1 to 400 characters of text, shown under the source link. Added within version 1 on 15 December 2026; editions written before it have no credits and still read |
| `identifiers` | Required object; each key optional and omitted rather than null. `doi` matches `10.` then 4 to 9 digits, `/` and the rest; `nct` is `NCT` and 8 digits; `pmid` is 1 to 9 digits with no leading zero |
| `correction_note` | Required key. Null, or text of at most 80 words |
| `retracted_ids` | Lowercase UUIDs of stories retracted in the last 90 days, so apps can mark saved copies. No ID twice, and none that is also in `stories` |

Every field shown is required unless the table says otherwise. Unknown fields are ignored when reading and dropped when writing, so new optional fields can be added within version 1 and old apps keep working.

The payload bytes are compact UTF-8 JSON as written by `Edition.toPayloadBytes`. The golden files are the same JSON pretty-printed with a 2-space indent and a final newline, for review.

## Keys and signing

- The signing key is an Ed25519 private key held only as a GitHub Actions secret used by the publish job.
- The app compiles in the current public key and the next one, so a rotation needs no emergency release. They live in `trustedEditionKeys` (`packages/chairside_model/lib/src/verify.dart`) and in `config/edition_keys.json`, which a test keeps equal. The first key, `2026-12`, was added on 16 December 2026. It is the only one so far: the next key must be made and added before the app's first release (Phase 6), or replacing `2026-12` would need an app update. The rotation procedure is in [operations.md](operations.md#rotating-the-signing-key).
- `key_id` values are the year and month the key was created, for example `2026-12`. The test key uses `2000-01`, a month no real key can have, so a test signature can never be mistaken for a real one.

## Serving

- `Content-Type: application/json`, `Cache-Control: public, max-age=300`, no cookies.
- Older editions are not published at stable URLs; the app needs only the latest.
- The publish job uploads the new file and then reads it back from the public URL and verifies it before reporting success.
