# Edition format

Readers get one file, at one address, for everyone:

```text
https://readchairside.com/edition/v1/latest.json
```

It is a signed envelope with the edition inside. Version 1 is frozen. Apps in the App Store read it, so a field can be added but never renamed, removed, or given a new meaning.

A complete example is in [`test_vectors/edition_valid_full.json`](../test_vectors/edition_valid_full.json). The same file is tested in [Dart](../packages/chairside_core/test) and in [Swift](../ios/Chairside/Tests/ChairsideCoreParityTests.swift).

## The envelope

```json
{
  "format": "chairside.signed-edition",
  "version": 1,
  "key_id": "2027-01",
  "payload": "eyJmb3JtYXQiOiJjaGFpcnNpZGUuZWRpdGlvbiIs...",
  "signature": "LBM3TRAZbe7do3AtvgOCR0AFFjKHta0n..."
}
```

| Field | Meaning |
| --- | --- |
| `key_id` | The public key to check with, named after the year and month it was planned for |
| `payload` | The edition as compact UTF-8 JSON, in standard base64 with padding and without line breaks. At most 524,288 bytes after decoding. |
| `signature` | 64 bytes of Ed25519 (RFC 8032) over the decoded payload, in the same base64 |

The signature covers the exact bytes. A reader never has to sort keys or rebuild the JSON before it checks. The whole file is at most 1,048,576 bytes.

## The edition

| Field | Meaning |
| --- | --- |
| `format`, `version` | `chairside.edition` and `1` |
| `edition_date` | The day of the edition, such as `2027-01-15` |
| `published_at` | When this file was signed, in UTC with whole seconds, such as `2027-01-15T08:21:04Z` |
| `stories` | The stories in reading order, six at most |
| `retracted_ids` | The id of every story that was ever published and later withdrawn |

An edition may have no stories. That happens when the only story of a day has to be withdrawn.

## A story

| Field | Meaning |
| --- | --- |
| `id` | A lowercase UUID that never changes, even after a correction |
| `cancer_tag` | One of 13 topics that readers can filter by |
| `evidence_stage` | `regulatory_decision`, `clinical_guideline`, `phase3_trial`, `phase2_trial`, `systematic_review`, or `safety_notice` |
| `jurisdiction` | `us`, `eu`, `uk`, `canada`, or `international` |
| `approval_pathway` | `regular`, `accelerated`, or `none` |
| `is_supportive_care` | Whether the main finding is about comfort, symptoms, or daily life |
| `badge` | The evidence label and a topic, such as `Phase 3 trial · Nausea prevention` |
| `headline`, `why_it_matters`, `key_takeaways` | The first layer. Each takeaway has a `label` and a `text`. |
| `how_it_works`, `whats_missing`, `glossary` | The study notes. Each glossary entry has a `term` and a `definition`. |
| `primary_source` | `title`, `publisher`, `url`, `published_on`, `credit`, and `identifiers` with `doi`, `nct`, and `pmid` |
| `audit` | `rules_passed`, `composite_score`, `verified_claims`, `drafter_model`, and `auditor_models` |
| `correction_note` | What was corrected, or `null` |
| `updated_at` | When the story last changed, in the same form as `published_at` |

`credit`, `doi`, `nct`, `pmid`, and `correction_note` may be `null` or missing. Everything else is required.

The topics are Breast, Lung, Colorectal & GI, Blood & Marrow, Prostate, Gynecologic, Melanoma, Kidney & Bladder, Brain & CNS, Head & Neck, Sarcoma, Other & Multi-Cancer, and Supportive Care.

## What a reader has to check

The order matters. Nothing in the payload is read as JSON before its signature is good.

| Step | Refused as |
| --- | --- |
| The file is at most 1,048,576 bytes and is a valid envelope | `malformed_envelope` |
| The app trusts a key with this `key_id` | `unknown_key` |
| Payload and signature are strict base64 | `bad_base64` |
| The payload is at most 524,288 bytes | `payload_too_large` |
| The signature matches | `bad_signature` |
| The edition and every story follow the format. No id appears twice, no story is also listed as retracted, and every link is plain `https`. | `malformed_payload` |
| The edition is dated at most 48 hours ahead of the clock | `future_dated` |
| It is not older than the newest edition that this device has accepted | `rolled_back` |

The last two steps belong together. Without the 48-hour limit, one edition dated far in the future would make every later one look old.

A refused file changes nothing. The app keeps the last good edition and says that it could not update. [`edition_invalid_cases.json`](../test_vectors/edition_invalid_cases.json) holds 59 files, good and bad, with the answer that both the Dart code and the Swift code must give.

## New fields

A reader ignores fields that it does not know, so a later release can add optional ones. A new value for `cancer_tag` or `evidence_stage` is not optional: old apps would refuse the whole edition. Such a change needs a version 2 at a new address, with version 1 kept alive for old apps.

## Keys

[`config/edition_keys.json`](../config/edition_keys.json) lists the public keys. Two are planned from the start, `2027-01` and `2027-02`, and every app trusts both. If the first private key is ever lost or leaked, editions can be signed with the second one the same day, and no reader needs an update first.

The file holds marked placeholders until the owner has made the real keys. Code generation leaves placeholders out of the app, so nothing can verify against them.

To change keys:

1. Put the second private key into the `publish` environment as `EDITION_SIGNING_KEY`. The engine sees which public key belongs to it and writes that id into the file.
2. In `config/edition_keys.json`, make the second key the `active_key_id`, add a new third key as the `next_key_id`, and remove a leaked key.
3. Release an app with the new list. Until readers have it, their app still trusts a leaked key, so do this at once.

The key id `2000-01` belongs to the test files. Its private key is printed in this repository on purpose, and code generation refuses to trust it.

## Delivery

The file is served as `application/json` and may be cached for 300 seconds. The other headers are in [`edge/edition_headers`](../edge/edition_headers). There are no cookies, no redirects, and no variants for different readers.

To check a file by hand, see [Verify an edition](verify-an-edition.md).
