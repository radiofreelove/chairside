# Rules explained

Every rule blocks a story until it is fixed, and every rule has passing and failing test cases in [`packages/chairside_rules`](../packages/chairside_rules). This page shows what the most important ones do, with invented examples. Each example gives the result shown, and a test in [`packages/chairside_rules/test/passage_test.dart`](../packages/chairside_rules/test/passage_test.dart) fails if that ever changes. You can run them yourself with `dart run packages/chairside_rules/bin/check.dart --example` (see [Try it yourself](#try-it-yourself)). The precise definitions, including every word list, are in [editorial-rules.md](../docs/editorial-rules.md).

All the examples below check a draft against this invented source:

> Median progression-free survival was 11.2 months with osimertinib and 7.9 months with placebo (hazard ratio 0.72). Overall survival data were immature at the time of analysis. Osimertinib was worse than placebo on quality of life.

## Numbers must come from the source

**Refused:** "Osimertinib cut the risk of progression by 30 percent."

There is no 30 in the source. (It also fails the next rule.) Every number in a draft must appear in the source with the same value and the same unit (`number_not_in_source`). Numbers are normalized first, so ".5" matches "0.5", "twelve" matches "12" and "Phase IIb" matches "Phase 2b". Confidence intervals are masked so they are never mistaken for results.

A relative reduction worked out from a hazard ratio, here 28 percent from 0.72, is the one calculated number allowed, and only in a sentence that names the hazard ratio or says it is a relative reduction in risk (`hr_complement_framing`).

## Relative risk needs an absolute measure

**Refused:** "Osimertinib lowered the relative risk of progression by 28 percent (hazard ratio 0.72)."

The number is allowed, but a relative figure on its own makes an effect sound bigger than it may be. When a draft uses hazard ratio or relative risk framing, it must also give an absolute measure, such as the median time in each group (`absolute_measure_missing`). If the first layer of the story uses that framing, it must hold its own absolute measure (`layer_one_self_contained`).

**Passes these checks:** "Progression-free survival was 11.2 months with osimertinib and 7.9 months with placebo, a 28 percent lower relative risk of progression (hazard ratio 0.72)."

## Numbers stay with their endpoint

**Refused:** "Overall survival was 11.2 months with osimertinib."

In the source, 11.2 months is a progression-free survival figure (`endpoint_mismatch`). Each number is tied to the endpoint named nearest to it in its sentence, and progression-free words are set aside before survival words are searched, so "progression-free survival" is never read as survival.

## Survival claims need mature, significant evidence

**Refused:** "People on osimertinib lived longer."

The source says the survival data were immature. A claim that people lived longer, or that overall survival improved, is accepted only when a source sentence reports a statistically significant, mature improvement in overall survival (`survival_claim_unsupported`). Immature, preliminary, non-significant, exploratory, subgroup and post hoc results do not count. Hedged sentences such as "it is not yet known whether people live longer" are not claims and pass.

## Comparisons must match the source

**Refused:** "Osimertinib versus gefitinib slowed growth by 3.3 months."

The trial compared osimertinib with placebo, not with gefitinib (`comparator_not_in_source`). (This draft also fails the number check, because 3.3 is not in the source.)

**Refused:** "Osimertinib was better than placebo on quality of life."

The source says worse. The direction of any "better than", "superior to" or "outperformed" claim must match the source, and the source must not say the opposite (`superiority_direction`).

## A small gain cannot sound like a big one

The draft's "constructive hope" score is capped at 14 when the headline benefit is progression-free survival or response rate, the gain is under 3 months, the hazard ratio is 0.78 or higher, and there is no verified survival benefit, approval, guideline change, safety alert or supportive-care benefit. The gate needs at least 18, so such a story cannot be approved. In the invented source the gain is 3.3 months and the hazard ratio 0.72, so the cap does not apply.

## Words that are never used

These are language rules, so the examples in this section do not depend on the source. Twelve stems are refused wherever they appear: cure, miracle, breakthrough, game changer, magic bullet, silver bullet, war on cancer, fighting, battling, warrior, lose the battle and revolutionary. Clinical uses are allowed: "breakthrough pain" and the FDA's "Breakthrough Therapy designation", or "infection-fighting white blood cells".

**Refused:** "A breakthrough in the fight against lung cancer."

**Passes these checks:** "The medicine eased breakthrough pain."

## Form

No exclamation marks, curly quotes, en or em dashes, or leftover placeholders. A headline is one sentence of at most 24 words; the first layer at most 4 sentences and 100 words; the study notes at most 6 sentences and 160 words.

## The gate

Code scores each draft from 0 to 25 on evidence, relevance to patients, clarity and constructive hope, and keeps the lower of its own score and the model's. A draft can be approved only with a total of at least 76, evidence of at least 15, hope of at least 18 and no finding from any rule. The scoring table is in [editorial-rules.md](../docs/editorial-rules.md#scoring-and-the-gate).

## Try it yourself

With Flutter 3.50.3 or Dart 3.14.3 installed, clone the repository, run `dart pub get`, and then:

```sh
dart run packages/chairside_rules/bin/check.dart --example
dart run packages/chairside_rules/bin/check.dart --source source.txt "Your sentence."
dart run packages/chairside_rules/bin/check.dart --source source.txt --field headline < draft.txt
```

`source.txt` is plain text: a title, an abstract or a notice. `--field` sets which part of a story the passage is (`badge`, `headline`, `why_it_matters`, `layer_two_body`, `study_context` or `correction_note`; the default is `why_it_matters`), which decides the length limits and whether the headline rule applies. The command runs every limit, language and grounding rule and prints each finding. It exits with 0 when the passage passes, 1 when a rule finds something and 2 for a usage error. Nothing is sent anywhere.

## Found a gap?

If you can write a sentence that should be refused but is not, or one that is refused but should not be, please open a rule gap issue with the sentence, the source text and the check command's output. See [SUPPORT.md](../SUPPORT.md).
