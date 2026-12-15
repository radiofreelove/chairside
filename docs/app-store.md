# App Store

Chairside ships as one universal iPhone and iPad app on the United States App Store. This page tracks what App Review will look at and how Chairside meets it. Submission is Phase 6; the owner submits.

## Requirements and how Chairside meets them

| Requirement | Risk for Chairside | How it is met |
| --- | --- | --- |
| 1.4.1 Medical apps | Cancer treatment news gets extra scrutiny. Apple says medical apps "may be reviewed with greater scrutiny" and "should remind users to check with a doctor in addition to using the app and before making medical decisions" (App Review Guidelines, opened 15 December 2026) | Every story links its primary source. The editorial standards page explains the method, including AI-assisted drafting and human approval. The care-team reminder sits on the masthead, the end card and the About sheet. No diagnosis, dosing or personal advice. |
| 4.2 Minimum functionality | A reviewer could see a news list as a thin aggregator | Original, human-edited summaries rather than links or clippings, plus native features: offline edition, saved list, visit prep with share and print, on-device read-aloud, comfort settings, glossary |
| 5.1.1 Privacy | A privacy policy must be linked in the app and in App Store Connect | `/privacy` on the website, linked from the About sheet. No accounts, so no account deletion flow is needed |
| 5.1.2(i) Data use with third-party AI | Applies when personal data goes to an AI service | No personal data exists to send. AI-assisted drafting is disclosed anyway on the standards page and in review notes |
| App Privacy label | Must match real behavior | Data Not Collected (see [privacy-and-security.md](privacy-and-security.md)) |
| Age rating | The questionnaire asks about medical or treatment information | Answered honestly; the rating may be above 4+, which suits an adult audience |
| 2.1 App completeness | Six stories could look like missing content | Review notes explain the finite edition and resting card; a live edition is published every day during review |
| Upload requirements | Older SDKs are refused | Built with Xcode 26 and the iOS 26 SDK, as required for uploads since 28 April 2026 |
| 5.2 Intellectual property | Publisher images or logos | Text summaries only, linked sources, OFL fonts, a newly drawn icon |

Guideline 5.1.1(ix), which asks that apps in highly regulated fields such as healthcare come from a legal entity, has not been re-read against the current guidelines (unverified). Chairside offers news, not a healthcare service. If a reviewer cites it, enrolling as an organization is the fix.

## Seller identity

An individual Apple Developer account shows the owner's legal name as the seller on the store page. An organization account shows the organization's name but needs a D-U-N-S number. This is the owner's decision, made before the App Store Connect record is created (see [setup/accounts.md](setup/accounts.md)).

## United States only

Availability is limited to the United States in App Store Connect. Distributing in the European Union would require a trader status declaration that publishes contact details on the store page; that is not needed while the app is United States only.

## Listing (Phase 6)

| Item | Plan |
| --- | --- |
| Name | Chairside, if available in App Store Connect; otherwise a close variant chosen by the owner |
| Subtitle | Plain-language, at most 30 characters, no medical claims |
| Category | News (primary), Medical as secondary only if review suggests it |
| Description | What Chairside is, how stories are made, the care-team reminder, Data Not Collected |
| Keywords | Plain terms readers use; no competitor names |
| Screenshots | Captured automatically from the app by integration tests, for the required iPhone and iPad sizes, in Warm Dark and Warm Paper |
| Support URL | https://readchairside.com/support |
| Privacy policy URL | https://readchairside.com/privacy |
| Export compliance | Uses only HTTPS through Apple's networking stack, plus an Ed25519 signature check that authenticates the edition and encrypts nothing; answered accordingly |

## Review notes (draft)

> Chairside is a daily edition of at most six plain-language cancer research news stories for patients and caregivers. It is educational news, not medical advice, and reminds readers to talk with their care team. Each story is drafted with AI assistance from public sources, checked by code against the source, and approved by a human editor before publication; the method is described at https://readchairside.com/editorial-standards. The app has no accounts and collects no data: it downloads one signed edition file and keeps saved stories and notes on the device. The edition intentionally ends after six stories with a resting card. A new edition is published daily during review.

## Release

After approval, the owner starts a phased release. Builds are uploaded from the iOS release workflow (Phase 5) using an App Store Connect API key; see [decision 0009](decisions/0009-ci-on-github-actions.md).
