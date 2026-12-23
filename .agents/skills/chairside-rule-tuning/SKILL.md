---
name: chairside-rule-tuning
description: Use when one of Chairside's deterministic editorial rules allowed a sentence that it should refuse or refused one that it should allow, for example after a rule gap issue, an error in a published story, or a good story that was dropped, and when an editorial rule is to be added, tightened, or loosened.
---

# Tuning a rule

A rule can only say no. **If it says yes to a false sentence, a sick person may believe it. If it says no to a good one, a story is missing.** When you cannot have both, refuse.

A rule that is changed for one sentence usually breaks for its neighbors. So work with groups of sentences, and see each test fail before you touch the rule.

## Steps

1. **Repeat what was reported.** Take the words of the source from the source, not from the issue.

   ```sh
   dart run chairside_engine check-sentence \
     --sentence "The drug beats lung cancer." \
     --source-text "Overall survival data were immature."
   ```

   It ends with 0 when every rule allows the sentence and with 1 when one refuses. It covers the rules about language and about grounding in the source. For rules about records, lengths, scores, and editions, begin with the test in step 3.

2. **Find out what is wrong.**

   | What you find | Where the fix belongs |
   | --- | --- |
   | The rule misreads the sentence | [`rules/`](../../../packages/chairside_core/lib/src/rules), go on with step 3 |
   | The source text arrived damaged | The reader of that source in [`sources/`](../../../packages/chairside_engine/lib/src/sources), with a test there |
   | Every fact is right, and the sentence still misleads | No rule can see that. Tell the owner, and look at the [instructions for the auditors](../../../prompts). |
   | The rule is right | Nowhere. Explain it in the issue. |

3. **Write the test first**, in the file for that rule in [`test/rules/`](../../../packages/chairside_core/test/rules). It needs three kinds of sentences:

   - the one that was reported
   - neighbors that are wrong in the same way, in other words
   - neighbors that look similar and are fine

   ```dart
   test('a treatment does not beat a cancer', () {
     flags(RuleId.hypeBattling, [
       'The drug beats lung cancer.',
       'She beat the disease.',
       'It conquered a fast-growing melanoma.',
     ]);
     allows([
       'People had a faster heart beat.',
       'The drug beat chemotherapy for lung cancer in one measure.',
     ]);
   });
   ```

   Invent the medicine and the numbers. A journal's abstract is under copyright and never enters the repository.

4. **See it fail,** and for the reason you expect:

   ```sh
   dart test packages/chairside_core/test/rules/language_test.dart
   ```

5. **Change the rule** so that it covers the whole group, not a list of the words you happened to see.

6. **Run every test of the core.** [`rule_coverage_test.dart`](../../../packages/chairside_core/test/rule_coverage_test.dart) needs one sentence that passes and one that fails for each rule, and [`hostile_text_test.dart`](../../../packages/chairside_core/test/rules/hostile_text_test.dart) stops a pattern that is slow on long texts.

   ```sh
   dart test packages/chairside_core
   dart test packages/chairside_engine
   ```

7. **Tell the writer.** If the rule now refuses something new, say so in [`draft.v1.md`](../../../prompts/draft.v1.md) or its newest version. Otherwise the model keeps writing it, and good stories are lost. A version that has been used live stays as it is, so make the next one.

8. **Update the documents:** the row in [Editorial rules](../../../docs/editorial-rules.md), the [changelog](../../../CHANGELOG.md), and [Rules explained](../../../wiki/Rules-explained.md) if a reader should know. Examples on that page run against the real rules:

   ```sh
   dart run chairside_engine check wiki_examples_live_test config_and_doc_parity
   ```

9. **Look at what is live.** If the old rule let something wrong through, read the live edition for the same mistake, and tell the owner. [A story is wrong](../../../docs/operations.md#1-a-story-is-wrong) has the steps.

10. **Open a pull request** that names the issue and shows the sentences. The owner merges changes to rules.

## A new rule

Add its name to `RuleId` in [`findings.dart`](../../../packages/chairside_core/lib/src/rules/findings.dart). The tests then fail until it has a passing case, a failing case, and a row in Editorial rules. The number of rules appears in several documents, on the website, and on every card, so a new rule also needs a decision record.

## Common mistakes

| Mistake | Instead |
| --- | --- |
| Adding only the word from the report | Think of five other ways to say the same, and test them |
| Loosening a rule because a good story was dropped | First write down the dangerous version of that sentence, and prove that it is still refused |
| Changing the expected result of an old test | Someone put it there for a reason. Find the reason in `git log` first. |
| Making an exception for one source, one drug, or one story | Rules know no names |
| Asking a model to decide in place of the rule | The rules exist because models can be talked into things |
