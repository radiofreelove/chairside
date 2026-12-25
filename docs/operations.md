# Operations

What has to be done, when, and what to do in an emergency. A normal month takes the owner less than 15 minutes.

## The calendar

| When | What | Who |
| --- | --- | --- |
| Every day, 10:17 UTC | Read, write, check, publish | `daily-edition.yml` |
| Every day, 22:07 UTC | Check costs and whether the daily run works | `spend-watchdog.yml` |
| Mondays, 09:23 UTC | Check the stories of the past year for retractions | `retraction-sweep.yml` |
| When an issue or an update arrives | Sort it, fix it, open a pull request | Agent |
| First of the month | Compare 5 live stories with their sources. Compare `spend-report` with the page on spending in AI Studio. Run `dart pub outdated`. | Agent, then the owner looks for 5 minutes |
| January, April, July, October | Look for retired models at Google and Cloudflare, new SDK rules and picture sizes at Apple, and changed terms of the sources. Update every check date in the documents. | Agent |
| Once a year | Replace both Cloudflare tokens, publish the website again so that `security.txt` stays valid, renew the domain and the Apple membership, and change the signing key | Owner, with a pull request by the agent |

GitHub switches scheduled workflows off in a public repository that saw no activity for 60 days ([GitHub on schedules](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule), checked 2026-12-23). The monthly work normally prevents that. If it happens, the watchdog is paused as well and cannot tell you, so an old date in the app is the sign. Open the workflow under Actions and enable it again.

The same page says that a schedule can start late when GitHub is busy, above all at the full hour, and that a run can be left out. That is why no time here is a full hour. An edition at 10:50 is no problem. When a run is left out, readers keep the edition of the day before. After 48 hours without a working run the watchdog opens an issue.

## When something goes wrong

Every plan starts with the step that protects readers.

### 1. A story is wrong

1. Retract it if someone could be harmed. Correct it otherwise. [Human exceptions](human-exceptions.md#correcting-or-retracting-a-story) has the steps. Readers get the change within about five minutes after the run is green.
2. Merge the branch that the run offers.
3. Answer the person who reported it.
4. Find out which rule should have caught it, and add a failing test. The guide is [`chairside-rule-tuning`](../.agents/skills/chairside-rule-tuning/SKILL.md).

### 2. The pipeline has to stop

1. Set the repository variable `AUTOPUBLISH_ENABLED` to `false`. The last edition stays up.
2. Cancel a run that is still going.
3. Find the cause in the log of the run. Logs hold ids, names of rules, and totals.
4. Fix it with a failing test first. Do one rehearsal with the mode `shadow`.
5. The owner sets the variable back to `true`.

### 3. The money runs too fast, or the Gemini key leaked

1. Delete the key in Google AI Studio, or set the monthly cap of the project to the lowest value. That stops everything at once.
2. Read `spend-report` and compare it with AI Studio. Calls that only Google knows about were not made by the pipeline.
3. Fix a loop with a failing test. Look in the history of the repository and in logs for a leaked key.
4. Make a new key that can only use the Gemini API, and paste it straight into the environment `publish`.
5. Run the mode `smoke`.

For a leaked Cloudflare token, do the same in Cloudflare: delete it, make a new one with the same rights, paste it into its environment, and look at the last deployments of both Workers. Publish the website again if anything looks strange.

### 4. A model is retired or gets worse

1. The stand-in auditor takes over by itself when the first one does not answer. Without a writer, there are no new stories, and the last edition stays up.
2. Read the maker's page about the new model: limits, prices, and how it returns structured answers.
3. Change `config/ai_models.json`, with prices as whole numbers and the day you checked them. Update [How Chairside uses AI](ai-use.md), the wiki, and the names that readers see.
4. Keep the independence: both auditors and both stand-ins come from makers other than the writer's.
5. Run `smoke`. Then set `AUTOPUBLISH_ENABLED` to `false`, rehearse until 15 stories are done, and compare them with their sources like in the [review](roadmap.md#the-gate-of-phase-4).
6. The owner switches back to live.

### 5. The signing key leaked

Someone with the key can sign an edition that apps accept, if they can also replace the file on the server.

1. Put the second private key, `2027-02`, into the environment `publish` as `EDITION_SIGNING_KEY`, and start the daily workflow with the mode `live`. It signs the current edition again, even on a day without news. Apps trust this key already.
2. Replace both Cloudflare tokens, so that nobody else can change the file.
3. Remove the leaked key from `config/edition_keys.json`, add a new next key, and run `codegen`.
4. Send an update to Apple and ask for an expedited review. Until readers install it, their app still trusts the leaked key.
5. Say publicly what happened, on the website and in the [changelog](../CHANGELOG.md).

The yearly change of the key goes the same way, without the hurry: `2027-02` takes over from `2027-01`, and a new key, `2028-01`, becomes the next one.

### 6. An upload cannot be confirmed

The issue is called "The live edition could not be confirmed". Open [the edition](https://readchairside.com/edition/v1/latest.json) and [verify it](verify-an-edition.md). If it is the new one, the file was only slow to arrive, and nothing is left to do. If it is an old or a strange file, start the daily workflow by hand with the mode `live`. It looks for the newest edition and sends it again if readers do not get it. If that fails too, look at the status page of Cloudflare.

## Numbers to compare each month

| Number | Where | Normal |
| --- | --- | --- |
| Cost of Gemini | `spend-report` and AI Studio | $3 to $10, and nearly equal in both |
| Neurons on the busiest day | `spend-report` | Below 2,000 of 8,000 |
| Stories in a week | The app | Up to 42. Quiet weeks are fine. |
| Corrections and retractions | [Corrections page](https://readchairside.com/corrections) | Rare. Three in a month are a reason to stop and look. |
