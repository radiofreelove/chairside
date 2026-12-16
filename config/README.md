# Configuration

| File | Read by | Purpose |
| --- | --- | --- |
| `gemini_models.json` | `packages/chairside_gemini` | Which Gemini model does each job, list prices per million tokens, the batch discount, and the monthly spend limits |
| `edition_keys.json` | `chairside_model` (a test keeps `trustedEditionKeys` equal to it) and the publish job | The public Ed25519 keys the reader app trusts for signed editions, by key ID. Public keys only; see [docs/edition-format.md](../docs/edition-format.md#keys-and-signing) |
| `sources.json` | `tools/pipeline` | Every source the pipeline may read, with its terms of use, authority, license tier and query |
| `app_store_listing.json` | `site/test/app_store_listing_test.dart` | The App Store listing, staged and not yet submitted: name, subtitle, keywords, promotional text, description, screenshot captions, review notes and accessibility labels. Checked against Apple's limits and the language rules on every push; see [docs/app-store.md](../docs/app-store.md#the-listing) |

Change these files only through a reviewed pull request. Update [docs/gemini-and-budget.md](../docs/gemini-and-budget.md) with any change to `gemini_models.json`, and [docs/editorial-pipeline.md](../docs/editorial-pipeline.md#sources) with any change to `sources.json`. When prices are confirmed on Google's pricing page, set `"verified": true` and update `"checked_on"`.

## sources.json

The top level has `checked_on` (the day the list was last reviewed), `contact` (the tool name, the project's editorial address and the user agent sent with every request) and `sources`.

| Field | Required | Meaning |
| --- | --- | --- |
| `id` | Yes | A lowercase slug such as `fda_medwatch`. It is the key in the desk's `sources` table, so never reuse one for a different source |
| `name` | Yes | A plain name for the desk |
| `lane` | Yes | `regulators`, `literature`, `trial_registry` or `institutes` |
| `authority` | Yes | `us_fda`, `peer_reviewed_journal`, `nci_society` or `secondary`; decides which item wins when several describe the same study |
| `license_tier` | Yes | `public_domain`, `open_access` or `abstract_only`; decides what text may be sent to a model (decision 0008) |
| `adapter` | Yes | `feed` (RSS, RDF or Atom), `fda_approvals_table`, `pubmed`, `europe_pmc`, `clinical_trials` or `govuk_search` |
| `url` | Yes | The https address the adapter reads. For `pubmed` it is the E-utilities base and must end in `/` |
| `terms_url` | Yes | The page the terms were read from |
| `terms_summary` | Yes | One or two sentences on what the terms allow |
| `terms_checked_on` | Yes | The day the terms were read, `YYYY-MM-DD` |
| `enabled` | Yes | `true` or `false` |
| `disabled_reason` | Only when disabled | Why the source is off. An enabled source must not have one |
| `max_items` | No, default 25 | The most items read per run, 1 to 200 |
| `fetch_item_pages` | No, default false | Fetch each item's own page for its full text. Not allowed for `abstract_only` sources |
| `require_oncology_terms` | No, default false | Drop items that mention no cancer words, for feeds that cover all of medicine |
| `jurisdiction` | No | For a regulator that acts in one place: `us`, `eu`, `uk` or `canada`. Code sets each story's jurisdiction from it instead of asking the model |
| `credit` | When the terms ask for attribution | Plain ASCII text of at most 300 characters, printed under the source link of every story from this source. Loading fails when `terms_summary` mentions attribution, acknowledgement or credit and this is missing. ClinicalTrials.gov stories get a credit naming the record and the date it was read instead (see [docs/editorial-pipeline.md](../docs/editorial-pipeline.md)) |
| `query` | Depends on the adapter | `term` for `pubmed` and `europe_pmc`; `condition` (and optional `phases`) for `clinical_trials`; `organisation` (and optional `term`) for `govuk_search`; optional `days` (1 to 120) for how far back to look |

`cd tools/pipeline && dart test` parses the real file and fails on any rule above. `dart run chairside_pipeline:pipeline sources` prints the list.

Before enabling a new source, read its terms page yourself, quote what it allows in `terms_summary`, set `terms_checked_on`, and write the `credit` its terms ask for. If the terms cannot be read, the source stays disabled or `abstract_only`.
