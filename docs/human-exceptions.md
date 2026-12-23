# Human exceptions

On a normal day nobody has to do anything. This page draws the line: what the pipeline settles alone, and the five cases that wait for a person.

## What needs nobody

| What happens | What the pipeline does |
| --- | --- |
| One to six stories pass every gate | Signs the edition, publishes it, reads it back, and writes down the cost |
| No story passes | Leaves the last edition up and ends well |
| A card fails a rule or an auditor | Drops it and keeps the reason in the private database |
| A source is down | Reads the others and makes a note |

Refused cards are not a queue. Nobody has to look at them, and their source text is deleted after 14 days unless it is in the public domain.

## The five cases for a person

| Case | What the pipeline has done already | Issue label | What you do |
| --- | --- | --- | --- |
| 1. A journal retracted or withdrew a paper | Took the story down, signed a new edition, and updated the corrections page | `P0-retraction-executed` | Read the notice and check the wording. Merge the branch with the change. |
| 2. A notice that needs judgment, such as an expression of concern or a suspended trial | Nothing. The story is still live. | `needs-human-review` | Read the notice and decide: correct, retract, or let it stand. |
| 3. An FDA notice failed the checks | Published nothing about it | `tier1-quarantine` | Usually nothing. Read it if you want to know what readers are missing. |
| 4. Money or machinery: the warning at $12, the stop at $15, two failures in a row, or the soft stop for Neurons | Stopped the calls in question and left the last edition up | `spend-warning`, `spend-halted`, `pipeline-health` | Follow the matching plan in [Operations](operations.md#when-something-goes-wrong). |
| 5. A reader reports an error | Nothing. It cannot read email. | None | Compare with the source, then correct or retract. |

Everything in an issue is public. The pipeline fills in links, ids, names of rules, and totals. It never writes a word from a source, a draft, or a key, because [the code for alerts](../packages/chairside_engine/lib/src/alerts/alert.dart) accepts no free text.

## Correcting or retracting a story

1. Find the story's id in the issue or in the [live edition](https://readchairside.com/edition/v1/latest.json).
2. Open [Editorial override](https://github.com/radiofreelove/chairside/actions/workflows/editorial-override.yml) and choose **Run workflow**.
3. Choose what to do:

   | Action | Result |
   | --- | --- |
   | `correct` | Your note appears on the story and on the corrections page |
   | `retract` | The story disappears from the edition, and saved copies get a warning |
   | `dismiss-flag` | The story stays as it is. Works only while a notice waits. |

4. Write the note:
   - For `correct` and `retract`, say in at most 80 words what was wrong and what is right. Readers see it, so it has to pass the same language rules as a story.
   - For `dismiss-flag`, write the name of the notice that you have read. The issue shows it, for example `expressionOfConcern`. Nobody else sees this note. A notice that arrived in the meantime keeps waiting.
5. Wait until the run is green. It has then read the new edition back from the website. Phones may keep the old file for up to five minutes.
6. Open the branch that the run offers in its summary, and merge it the same day. Until then `deploy-site` refuses to publish a website that would leave out the change, and every daily run publishes the corrections page with the change again. If two branches are open, merge the newer one. It holds both changes.

Overrides, sweeps, and daily runs wait in line for each other, and none is dropped. An override that waits starts by itself.

If a run stops in the middle, start it again with the same input. It finishes what is missing and changes nothing twice. The corrections page is updated even when the edition got stuck on its way. A retracted story cannot be brought back.

## Stopping everything

Set the repository variable `AUTOPUBLISH_ENABLED` to `false` under **Settings, Secrets and variables, Actions, Variables**. From the next run on, the pipeline only rehearses. The last edition stays up, and the weekly sweep still takes down retracted papers.

To stop a run that is going on right now, cancel it on its page under **Actions**. An edition is uploaded in one step at the end, so readers get either the old one or the new one.

## What no agent decides

AI agents maintain the code. These things stay with the owner:

- Turning on `AUTOPUBLISH_ENABLED`, after signing the review of 30 stories
- Publishing the website for the first time, and submitting the app to Apple
- Raising a spending cap
- Making, storing, and replacing keys and tokens
- Judging a notice that is not a clear retraction
- Answering readers
