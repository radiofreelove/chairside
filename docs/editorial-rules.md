# Editorial rules

Code checks every story card against 58 rules before readers see it. Each rule can only say no. A card that breaks one goes back to the writer once, and a card that still breaks one is dropped.

This page is the full list. [Rules explained](../wiki/Rules-explained.md) shows the most important ones with real sentences that pass and fail, and the checks run those sentences on every change.

Try a sentence yourself. This needs no key and no network:

```sh
dart run chairside_engine check-sentence --example
dart run chairside_engine check-sentence \
  --sentence "After 3 years, 84% of people were free of cancer." \
  --source-text "Disease-free survival at 3 years was 81% with the drug and 74% with placebo."
```

The rules live in [`packages/chairside_core/lib/src/rules/`](../packages/chairside_core/lib/src/rules). [`rule_coverage_test.dart`](../packages/chairside_core/test/rule_coverage_test.dart) reads the test files and fails when a rule has no passing case or no failing case.

## Labels that code writes

A model proposes what kind of news a study is. Code confirms it from the source's own words, its index terms, or the trial registry. Then code writes the label, so a model cannot talk up the evidence.

A study passes as a phase 3 trial only when three things hold:

- Chance decided who got what. The registry has the last word. A mention of somebody else's randomized trial does not count, and neither does a computer that sorts records at random.
- Nothing calls it an earlier phase. "A phase 3 trial is planned" says that this one was not phase 3.
- The record is not a subgroup-only, post-hoc, exploratory, unplanned, or early-cutoff (below 50 percent of planned events) analysis. A prespecified interim analysis that passes gets the label `Phase 3 interim analysis` (or `Phase 2/3 interim analysis`).

Many large trials of supportive care have no phase. They get the label `Randomized trial`. [`trial_design.dart`](../packages/chairside_core/lib/src/rules/trial_design.dart) holds the details.

| Kind of evidence | Label on the card | Steps on the evidence meter | Evidence score |
| --- | --- | --- | --- |
| Regular approval | `FDA approval` | 4, well-established evidence | 25 |
| Clinical guideline | `Clinical guideline` | 4, well-established evidence | 24 |
| Safety notice | `FDA safety notice` | 3, strong evidence | 23 |
| Phase 3 trial | `Phase 3 trial` or `Phase 3 interim analysis` | 3, strong evidence | 22 |
| Other regulatory decision | `FDA decision` | 3, strong evidence | 22 |
| Accelerated approval | `FDA accelerated approval` | 2, promising, more proof needed | 21 |
| Systematic review | `Systematic review` | 3, strong evidence | 20 |
| Phase 2 trial | `Phase 2 trial` | 1, early evidence | 16 when randomized, otherwise 12 |

Code reads the route of an approval in the regulator's own words, covering US accelerated approval, EU conditional marketing authorisation and authorisation under exceptional circumstances, UK and Australian provisional approval, Japanese conditional early approval, and Canadian Notice of Compliance with Conditions (`NOC/c`). A notice that names both routes gets the label for a full approval only when every early approval in it is an earlier one bound directly to a prior date or conversion verb, as in "received accelerated approval in 2021". In any other case the label says accelerated or conditional. [`approval_pathway.dart`](../packages/chairside_engine/lib/src/pipeline/approval_pathway.dart) holds the details.

Decisions from the European Medicines Agency, the British MHRA, and Health Canada carry that agency's name in place of FDA (`<Agency> approval`, `<Agency> conditional approval`, or `<Agency> decision`). Other regulators use `Regulator approval`, `Conditional approval`, or `Regulator decision`. Systematic reviews match pooled analyses of trials, systematic literature reviews, and unhyphenated meta analysis titles, exclude primary trials with a trailing background review clause, and refuse reviews that found no eligible trials. A phase 2 trial can never reach the evidence score of 20 that automatic publication needs, so no card about one goes out on its own.

Topics come from a fixed list of 13: breast, lung, colorectal and other digestive cancers, blood and marrow, prostate, gynecologic, melanoma, kidney and bladder, brain, head and neck, sarcoma, other or several cancers, and supportive care.

## Lengths

| Part of the card | Most words | Most sentences |
| --- | --- | --- |
| Badge | 12 | |
| Headline | 20 | 1 |
| Why it matters | 65 | 3 |
| Each takeaway | 4 for the label, 22 for the text | 1 |
| How it works | 140 | 5 |
| What we still don't know | 120 | 4 |
| Correction note | 80 | |

A card has two or three takeaways. The first layer (headline, why it matters, takeaways) may not read above grade 9.0 on the [Flesch-Kincaid scale](https://en.wikipedia.org/wiki/Flesch%E2%80%93Kincaid_readability_tests). Names that the reader cannot avoid, such as a medicine name (including four-letter biologic suffixes and oncology enzyme names) from the source, do not count toward the grade.

## The 58 rules

### Before drafting

These run before any model sees a record. When an approved story waits overnight, its age and its integrity are checked again before it goes out.

| Rule | What it refuses |
| --- | --- |
| `prefilterErratumOrCorrection` | An erratum, a correction, or a retraction notice |
| `prefilterCommentaryOrOpinion` | An editorial, a letter, or another opinion piece |
| `prefilterPressRelease` | Commercial press-wire copy |
| `prefilterHubOrRoundup` | An index page, or a page that covers several findings |
| `prefilterAdministrative` | News about staffing, meetings, money, or process |
| `prefilterHospitalPromotion` | Promotion of a hospital or clinic |
| `prefilterEpidemiologyScare` | A study about what might cause cancer |
| `prefilterProtocolWithoutResults` | A study that has no results yet |
| `prefilterAnimalOrCellLineOnly` | A study done only in animals or in a laboratory |
| `prefilterPaywallTeaser` | A public text of fewer than 40 words, or one that asks for a subscription |
| `freshnessStale` | A record older than 30 days, or 90 days for guidelines and systematic reviews |
| `freshnessFutureDate` | A record dated more than 1 day ahead |
| `dedupeUrlSeen` | A page that an earlier run already read |
| `dedupeStudySeen` | A paper that an earlier run already covered, or a trial that had a story in the past 90 days |
| `integrityRetractedOrTerminated` | A paper or trial with a retraction, a withdrawal, a concern, or an early stop, and any study that could not be checked |

### Structure, link, and length

| Rule | What it refuses |
| --- | --- |
| `requiredField` | A blank field |
| `sourceUrlHttps` | A source link that is not https |
| `sourceUrlMatches` | A source link that differs from the source record |
| `wordLimit` | Too many words in a field |
| `sentenceLimit` | Too many sentences in a field |
| `takeawayCount` | Fewer than two or more than three takeaways |
| `readabilityCeiling` | A first layer above grade 9.0 |
| `unexplainedJargonInLayerOne` | An abbreviation in the first layer that nobody explained. FDA, US, UK, EU, and NHS are fine. |
| `questionLength` | A private question of more than 280 characters, checked on the reader's own device |

### Language and house style

| Rule | What it refuses |
| --- | --- |
| `directMedicalAdvice` | Direct treatment or dosing instructions addressed to readers |
| `hypeCure` | The word cure in any form, and unqualified promises that cancer will not return |
| `hypeMiracle` | The word miracle in any form |
| `hypeBreakthrough` | The word breakthrough in any spelling, except for symptoms such as breakthrough pain and for the FDA's Breakthrough Therapy designation |
| `hypeGameChanger` | Game changer |
| `hypeMagicBullet` | Magic bullet |
| `hypeSilverBullet` | Silver bullet |
| `hypeWarOnCancer` | War on, against, or with |
| `hypeFighting` | Fighting language about people. Infection-fighting white blood cells are fine. |
| `hypeBattling` | Battle language about people, and beating, defeating, or conquering a cancer |
| `hypeWarrior` | Warrior |
| `hypeLoseTheBattle` | Any version of losing the battle |
| `hypeRevolutionary` | Revolutionary and its relatives, except in the name of the company Revolution Medicines |
| `formExclamationMark` | An exclamation mark |
| `formLongDash` | A dash longer than a hyphen |
| `formCurlyQuote` | A curly quotation mark |
| `formPlaceholder` | Leftover template text |
| `formOmnibusHeadline` | A headline that covers more than one finding |

### Grounding in the source

| Rule | What it refuses |
| --- | --- |
| `numberNotInSource` | A number that the source does not contain with the same unit |
| `hrComplementFraming` | Hazard ratio arithmetic that reads like a share of people, such as "helped 30 percent of people" |
| `absoluteMeasureMissing` | A relative number with no plain group number beside it |
| `endpointMismatch` | A number attached to the wrong outcome |
| `comparatorNotInSource` | A comparison that the source did not make |
| `superiorityDirection` | Better, worse, or equal where the source says something else |
| `survivalClaimUnsupported` | A claim that people lived longer without mature, statistically significant overall survival |
| `verbatimQuoteUnmatched` | A supported source claim with no matching quote, or any non-empty auditor quote that is not in the source word for word |
| `spendOrPrivacyContractViolated` | A request to a model that breaks the privacy or spending contract |

### Balance, scoring, and assembly

| Rule | What it refuses |
| --- | --- |
| `missingHarmsOrLimits` | A card that names no side effect, limit, or open question. When the source names one, a takeaway has to carry it. |
| `auditorConsensusFailed` | A card that either independent auditor did not pass. A wrong "this was not reported" counts as much as a wrong number. |
| `surrogateHopeCap` | A high hope score for a small gain on a stand-in outcome |
| `autonomousScoreGate` | Scores that are too low for automatic publication |
| `editionStoryCap` | An edition with more than six stories |
| `editionDuplicateOrRetraction` | A repeated story, or one that was retracted |
| `editionSupportiveReserve` | An edition that left out supportive care stories that were waiting |

## How numbers and outcomes are checked

Journals print the same value in many ways: `0.49`, `0·49`, `.49`, `49%`, `49 percent`. Code first rewrites the card and the source into one spelling. Then it checks four things.

1. **The number and its unit.** `12.4 months` in the card needs `12.4 months` in the source. A converted, rounded, or added number fails. "Half of the people" needs 50 percent, a median in the same sentence, or two groups of equal size.
2. **The outcome.** Code links each number to the outcome that is named beside it: overall survival, time before the cancer grew, time before it came back, tumors shrinking, no cancer seen on tests, or side effects. Moving a number from one outcome to another fails.
3. **The comparison and its direction.** The card may compare only the groups that the source compared, and it keeps the direction. "Not worse than" does not become "better than".
4. **Longer life.** "People lived longer" needs a clause in the source that names overall survival, reports a gain, and is statistically significant. Early, exploratory, or subgroup results do not count. Other ways to say it are held to the same proof, such as "survival improved", "fewer people died", or "it added 2.4 months of life".

## Scores

Four scores run from 0 to 25. Code gives its own scores, the writer scores its own card, and the editorial auditor scores it again. The lowest of them counts on each line.

| Score | Lowest value for automatic publication | What code looks at |
| --- | --- | --- |
| Evidence | 20 | The kind of evidence, from the table above |
| Relevance | none on its own | Nothing. Code starts at 25, and the models can only lower it. |
| Clarity | 20 | 25 up to reading grade 8.0, 22 up to 9.0, otherwise 0 |
| Earned hope | 18 | 25, or 14 under the hope cap |
| Total | 80 of 100 | |

**The hope cap.** Slower tumor growth and shrinking tumors are stand-ins. They do not prove that people live longer or feel better. When a headline rests on such an outcome, the gain is under 3.0 months, and the hazard ratio is 0.78 or higher, the hope score drops to 14 and the story does not go out. A number that the source leaves out counts as small. Regulatory decisions, guidelines, safety notices, supportive care, and studies that prove longer survival are exempt.

An edition holds six stories at most. Two places are held for supportive care, and a held place that nobody needs goes to the next best story.

## What code cannot check

These gaps are known. The editorial auditor and the owner's spot checks are the only guards here.

- Whether a true sentence still leaves a wrong impression
- Whether the most important finding became the headline
- Direct advice in unusual words. `directMedicalAdvice` catches common dosing and treatment instructions, but subtler suggestions rely on the editorial auditor.
- Loose wording such as "fully approved" for an accelerated approval. The label on the card is written by code and stays right.
- Mistakes that are already in the source

A card is a summary of one public record. It is not a reported story: nobody was interviewed, and no second expert was asked.

## How this compares with health journalism standards

Two lists shaped these rules: the ten review criteria of HealthNewsReview.org and the [statement of principles](https://healthjournalism.org/about/statement-of-principles/) of the Association of Health Care Journalists. Neither site could be opened from the build environment on 2026-12-23, so the topics below are named from general knowledge (unverified). Neither organization has reviewed Chairside.

| Topic | What Chairside does |
| --- | --- |
| Costs of the treatment | **Not covered.** Cards say nothing about price or insurance. |
| Benefits in plain numbers | `absoluteMeasureMissing`, `hrComplementFraming` |
| Harms | `missingHarmsOrLimits`, and a separate question to the editorial auditor |
| Quality of the evidence | Labels written by code, `surrogateHopeCap`, `autonomousScoreGate` |
| Making people worry about normal life | `prefilterEpidemiologyScare`. Chairside does not report on what might cause cancer. |
| Independent sources and conflicts of interest | **Partly.** Each card links its one primary source. It names who paid for a study when the public text says so, and no rule enforces that. |
| Comparison with existing choices | `comparatorNotInSource`, `superiorityDirection` |
| Whether people can get the treatment | **Partly.** The label says whether a regulator decided. It does not say where a treatment is offered. |
| Whether it is truly new | `dedupeStudySeen`, `freshnessStale`, and the rules against hype |
| Reliance on news releases | `prefilterPressRelease` blocks paid press wires. A regulator's own notice about its own decision is a primary source. |

## Changing a rule

Every rule needs a sentence that passes and one that fails. A fix starts with a failing test. The page [Rules explained](../wiki/Rules-explained.md) and this page change in the same pull request. The skill [`chairside-rule-tuning`](../.agents/skills/chairside-rule-tuning/SKILL.md) lists the steps.
