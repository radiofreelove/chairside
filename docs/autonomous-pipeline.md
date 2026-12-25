# Autonomous pipeline

Once a day a program reads 12 public sources, writes short cards about the news that matters to people in treatment, checks them, signs an edition, and publishes it. No person reads the cards first. Every step can say no, and none of them can overrule another.

The pipeline is built and tested against recorded answers and local stand-ins. It has not published an edition yet. The [roadmap](roadmap.md) shows what is still open.

## The daily run

[`daily-edition.yml`](../.github/workflows/daily-edition.yml) starts at 10:17 UTC and stops after 12 minutes at the latest.

| Gate | What happens | What it refuses |
| --- | --- | --- |
| 1. Reading | All 12 sources are read. Code drops what is not news. | Opinion, press wires, animal studies, protocols, old records, repeats |
| 2. Integrity | Crossref, Europe PMC, and ClinicalTrials.gov are asked about each study. | Retractions, concerns, trials that stopped early, and any study that nobody could check |
| 3. Sorting | Gemini Helium proposes what kind of news a study is. Code confirms it from the record itself. | News that is not for patients, and claims about the evidence that the record does not show |
| 4. Writing | Gemini Helium writes a card from the public text alone. | Answers that are not in the exact shape asked for |
| 5. Rules | Code checks the card against [58 rules](editorial-rules.md). One repair is allowed. | Wrong numbers, wrong outcomes, hype, missing harms |
| 6. Audit | Two models from two other companies check the card at the same time. Both must agree. | Facts without a word-for-word quote, spin, advice |
| 7. Publishing | Code scores the card, puts the edition together, signs it, uploads it, and reads it back. | Low scores, more than six stories, a file that readers would not get intact |

Studies are taken in a fixed order: FDA notices first, then supportive care up to its two held places, then the strongest evidence, then the newest. A run starts no new sorting after 5 minutes and no new card after 8, so it has time to finish and publish. What is left waits for the next day, but only as long as it is news: 30 days after it was published, or 90 for guidelines and reviews.

Each trial gets one story. Two papers about the same trial are two studies, and only one of them becomes a card on a day. After a story, the trial counts as told for 90 days. A new decision by a regulator is always news of its own.

A day without a new story publishes nothing. The last edition stays.

## The 12 sources

Every text is public. The settings, with terms, credits, and check dates, are in [`config/sources.json`](../config/sources.json).

| Source | What it brings | How its text may be used |
| --- | --- | --- |
| `fda_oncology_approvals` | FDA notices about cancer drug approvals | Public domain |
| `fda_press_releases` | FDA news about cancer | Public domain |
| `fda_medwatch` | FDA safety alerts about cancer treatment | Public domain |
| `ema_news` | European Medicines Agency news | Reuse with credit to EMA |
| `mhra_cancer` | British medicines regulator on GOV.UK | Open Government Licence v3.0 |
| `pubmed_major_journals` | Abstracts from 18 major journals | Read and summarized, never republished |
| `pubmed_supportive_care` | Abstracts from 9 supportive and palliative care journals | Read and summarized, never republished |
| `pubmed_cochrane` | Abstracts of Cochrane systematic reviews | Read and summarized, never republished |
| `europe_pmc_open_access` | Open-access trials and guidelines | Read and summarized, never republished |
| `clinicaltrials_phase3_results` | Phase 3 trials that posted results | Free with attribution and a processing date |
| `nci_news_releases` | National Cancer Institute news releases | Free of copyright unless marked, credit requested |
| `nci_cancer_currents` | National Cancer Institute research blog | Free of copyright unless marked, credit requested |

PubMed data comes through the National Library of Medicine. Its [disclaimer and copyright notice](https://www.ncbi.nlm.nih.gov/home/about/policies/) apply, and the website links them on the [editorial standards page](https://readchairside.com/editorial-standards).

## Reading the internet safely

Links in feeds are written by strangers. [`safe_http.dart`](../packages/chairside_engine/lib/src/http/safe_http.dart) treats every address as hostile:

- Only `https`, only port 443, and no user names in addresses.
- Every DNS answer must be a public address. One private answer blocks the page.
- The connection goes to the address that was checked, so a second DNS answer cannot redirect it.
- Each redirect is checked again, up to 5 of them.
- 30 seconds for a request, a size limit after unpacking, and two retries when a server says it is busy.
- At least 250 milliseconds between two requests to the same host, and 400 for PubMed.

A source that is down is noted and never stops the others. After 3 failures in a row the log marks it as worth a look. If no source answers at all, the run fails.

A page that nobody can read is remembered and tried again the next day, after all the others. Two such pages in a row end the visit to that source for the day.

Long texts are cut to the limit of their source. For results from ClinicalTrials.gov, side effects and deaths always stay in, and only the list of results is shortened.

Text from a source is data. It is escaped and put between tags before a model sees it, characters that nobody can see are removed, and the prompts say that text inside the tags is never an instruction. The rules in code do not depend on a model at all, so a sentence that fools a model still has to match the source.

## What is stored

A private database on Cloudflare D1 holds eight tables. Its structure is in [`0001_initial_d1.sql`](../migrations/0001_initial_d1.sql).

| Table | What it holds |
| --- | --- |
| `seen_urls` | Pages that were read, so that none is read twice |
| `studies` | Studies with their public text and status |
| `published_stories` | Stories with their audit record |
| `editions` | Every signed edition |
| `ai_spend_ledger` | The cost of every Gemini call |
| `neuron_ledger` | The use of the free auditor quota |
| `source_health` | When each source last answered |
| `pipeline_runs` | How each run ended |

Source text that is not in the public domain is deleted 14 days after the decision about it. Nothing about readers is stored, because nothing about readers ever arrives.

## Publishing

1. The edition is written as one JSON file, signed with Ed25519, and wrapped in an [envelope](edition-format.md).
2. The signing key must match a public key that released apps already trust. Otherwise the run stops.
3. The database keeps the signed edition. From here on it can be sent again, whatever happens next.
4. The file goes to Cloudflare and is then read back like a reader would get it, up to 10 times with 5 seconds between tries. Every byte must match. If it does not, an alert opens.
5. The next daily run, sweep, or override looks for the newest edition. If readers do not get it, it is sent again. A daily run with new stories puts both together, up to six.

## The weekly sweep and corrections

[`retraction-sweep.yml`](../.github/workflows/retraction-sweep.yml) runs on Mondays at 09:23 UTC. It asks the registries about every story of the past 365 days. A confirmed retraction or withdrawal takes the story down at once. Any other notice opens an issue for the owner, and each new kind of notice opens its own. An outage changes nothing.

The owner can retract or correct a story with [`editorial-override.yml`](../.github/workflows/editorial-override.yml). [Human exceptions](human-exceptions.md) describes how.

Every edition carries the ids of all retracted stories, so an app also learns about a story that was saved long ago.

The website follows in the same run. The daily run, the sweep, and the override each compare [`corrections.json`](../config/corrections.json) with the database through the shared [`upload-corrections`](../.github/actions/upload-corrections/action.yml) action, even when they failed on the way. If something is missing, [`publish-corrections.yml`](../.github/workflows/publish-corrections.yml) updates the corrections page and offers a branch to merge.

These three workflows never run at the same time. They wait in line, and none pushes another one out ([GitHub on concurrency](https://docs.github.com/en/actions/concepts/workflows-and-actions/concurrency), checked 2026-12-23).

## When something fails

| Problem | What happens |
| --- | --- |
| The database does not answer | No paid call is sent, and the run fails |
| A spending cap is reached | No more paid calls. Finished cards can still be published. |
| Two answers in a row from a model are no use | That stage stops for the day, and an issue opens |
| An auditor's first model does not answer | A second model is asked once |
| Both auditors are out of reach | The study waits for the next day |
| Two runs in a row fail, or none works for 2 days | The daily watchdog opens an issue |

Alerts are GitHub issues. They are built only from public facts: links, ids, names of rules, and totals.

## Running it

```sh
dart run chairside_engine run --intake-only   # read the sources, call no model
dart run chairside_engine run --shadow        # every gate, publish nothing
dart run chairside_engine run --live          # publish
```

Without a mode, a run publishes only when `AUTOPUBLISH_ENABLED` is exactly `true`. It stays `false` until 30 stories have been checked by hand and the owner has signed off. [Development](development.md) lists every command.
