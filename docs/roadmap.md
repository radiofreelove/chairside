# Roadmap

State on 2026-12-24. The website is live at [readchairside.com](https://readchairside.com), and the daily pipeline is rehearsing on the real services. No story has been published automatically, and the app is not in the App Store.

## Phases and gates

A phase is done when its gate is met. A gate is never moved to make a date.

| Phase | What it brings | State | Gate |
| --- | --- | --- | --- |
| 0. Foundation | Accounts, keys, workspace, documents | Done | [CI](https://github.com/radiofreelove/chairside/actions/workflows/ci.yml) is green, both public keys are in [`edition_keys.json`](../config/edition_keys.json), and `smoke` reaches every service |
| 1. Design and core | Design system, format, signatures, 57 rules | Done | Every rule has a passing and a failing test, and every palette meets its floors |
| 2. Website | `readchairside.com` without scripts | Done | The live pages match the build byte by byte |
| 3. Pipeline | Reading, writing, checking, signing | Done | A rehearsal on the real services goes through every stage |
| 4. Rehearsal and review | 14 days or 30 stories, checked by hand | In progress | See below |
| 5. Apps | The iOS app and its Linux twin | Built and tested on simulators. The walk on real devices is open. | All audits pass on simulators, and a person has walked through the app on a real iPhone and iPad with VoiceOver |
| 6. App Store | Listing, review, release | Prepared | Apple approves version 1.0 |
| 7. Upkeep | Less than 15 minutes a month for the owner | Active | [Agent handoff](agent-handoff.md) has been tried once |

## The gate of phase 4

Automatic publishing starts only after all of this:

1. At least 14 days or 30 stories in rehearsal, at an average below $0.40 and 5,000 Neurons a day, and no unexpected `incomplete` answers.
2. A person compares 30 stories with their sources, line by line. No error in any number, unit, outcome, or survival claim. No hype and no advice. At least 29 of 30 without any error at all.
3. The result is published here and on the [editorial standards page](https://readchairside.com/editorial-standards), with every error.
4. The owner signs off and sets `AUTOPUBLISH_ENABLED` to `true`.
5. The first seven live editions are checked by hand with [OpenSSL](verify-an-edition.md).

**Result of the review:** none yet.

## What waits for the owner

- [x] Make two signing keys and hand over the public halves. [Accounts](setup/accounts.md#4-make-the-signing-keys) shows how.
- [x] On GitHub, make **All checks** a required check for `main`, and create the labels `rules`, `a11y`, `release-blocker`, `operations`, `spend`, and `task` ([Accounts](setup/accounts.md#3-github)).
- [x] Merge the first version into `main`. The live workflows can use their secrets only from there.
- [x] Start **Daily edition** by hand with `smoke`, `intake-only`, and `shadow` ([Accounts](setup/accounts.md#6-the-first-live-test)).
- [x] Approve the first deployment of the website.
- [ ] Sign the review of 30 stories.
- [ ] Join the Apple Developer Program, walk through the app on real devices, and press **Submit for Review**.

## Later

Ideas without a date. None of them is promised.

- Testing with people who use VoiceOver, a switch, or a magnifier every day
- Xcode 27 and the iOS 27 SDK, once Apple announces a deadline
- More than one language, if someone can review medical text in it

Not planned: Android, accounts, notifications, and anything on the list in the [overview](overview.md#what-chairside-is-not).

## Changes to accounts and services

Changes that no commit shows. The newest one comes first.

| Date | What | Details |
| --- | --- | --- |
| 2026-12-24 | Website and pipeline | Published `readchairside.com` and `preview.readchairside.com`, set `SITE_AUTODEPLOY_ENABLED` to `true`, and verified `smoke`, `intake-only`, and `shadow` on Cloudflare D1, Gemini Helium, and Workers AI with `AUTOPUBLISH_ENABLED` still `false`. |
| 2026-12-24 | GitHub | **All checks** is required for `main`, merge commits are off, and the six labels from [Accounts](setup/accounts.md#3-github) exist. |
| 2026-12-23 | Gemini | The key lives in the existing Google Cloud project `gen-lang-client-0965078933`, because the account had reached its limit of projects. Paid tier, $20 monthly cap, 15 requests a minute, budget emails at $5, $10, $15, and $20. The key is restricted to the "Gemini API", which is the name that the console offers for this kind of key. |
| 2026-12-23 | GitHub | Public repository under the MIT license, with the environments `site`, `publish`, and `ios-release`, and a wiki. Secret scanning and push protection are on. |
