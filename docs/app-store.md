# App Store

Chairside ships as one universal iPhone and iPad app on the United States App Store. This page tracks what App Review will look at, how Chairside meets it, and the listing that is ready for the day the App Store Connect record exists. Submission is Phase 6; the owner submits.

## Requirements and how Chairside meets them

| Requirement | Risk for Chairside | How it is met |
| --- | --- | --- |
| 1.4.1 Medical apps | Cancer treatment news gets extra scrutiny. Apple says medical apps "may be reviewed with greater scrutiny" and "should remind users to check with a doctor in addition to using the app and before making medical decisions" (App Review Guidelines, opened 15 December 2026) | Every story links its primary source. The editorial standards page explains the method, including AI-assisted drafting and human approval. The care-team reminder sits on the masthead, the end card, the About sheet and the store description. No diagnosis, dosing or personal advice. |
| 4.2 Minimum functionality | A reviewer could see a news list as a thin aggregator | Original, human-edited summaries rather than links or clippings, plus native features: offline edition, saved list, visit prep with share and print, on-device read-aloud, comfort settings, glossary |
| 5.1.1 Privacy | A privacy policy must be linked in the app and in App Store Connect | `/privacy` on the website, linked from the About sheet. No accounts, so no account deletion flow is needed |
| 5.1.1(ix) Regulated fields | Apple says apps that "provide services in highly regulated fields (such as ... healthcare ...) or that require sensitive user information should be submitted by a legal entity that provides the services, and not by an individual developer" (opened 16 December 2026) | Chairside provides news, not a healthcare service, and asks for no information at all. If a reviewer cites it anyway, enrolling as an organization is the fix (see [Seller identity](#seller-identity)) |
| 5.1.2(i) Data use with third-party AI | Applies when personal data goes to an AI service | No personal data exists to send. AI-assisted drafting is disclosed anyway on the standards page, in the description and in the review notes |
| 2.3.7 Metadata | Names are limited to 30 characters; subtitles must not "make unverifiable product claims"; no trademarked terms or popular app names in metadata | The staged listing passes automated checks for every limit, for competitor names and for superlatives (see [The listing](#the-listing)) |
| 2.3.8 Metadata for all audiences | Screenshots and icons must suit a 4+ rating even when the app is rated higher | Screenshots show the app's own calm screens; nothing graphic |
| App Privacy label | Must match real behavior | Data Not Collected (see [privacy-and-security.md](privacy-and-security.md)) |
| Age rating | The questionnaire asks about medical or treatment information | Answered honestly. Comparable cancer apps show 16+ or 18+ on their product pages, which suits an adult audience |
| 2.1 App completeness | Six stories could look like missing content | Review notes explain the finite edition and resting card; a live edition is published every day during review |
| Upload requirements | Older SDKs are refused | Built with Xcode 26 and the iOS 26 SDK, as required for uploads since 28 April 2026 |
| 5.2 Intellectual property | Publisher images or logos; a name others use | Text summaries only, linked sources, OFL fonts, a newly drawn icon. See [The name](#the-name) |

## Seller identity

The seller name on the product page comes from the Apple Developer Program enrollment (Apple's enrollment page, opened 16 December 2026):

| Enrollment | Seller name shown | Needs |
| --- | --- | --- |
| Individual | "Your name will be displayed as the seller name of your apps on the App Store", and it must be the owner's legal name | An Apple Account with two-factor authentication |
| Organization | "Your organization's name will be displayed as the seller name"; DBAs and trade names are not accepted | A legal entity, a D-U-N-S Number, an email address on the organization's domain (editorial@readchairside.com qualifies), and a working public website on that domain (readchairside.com qualifies) |

Either way the program costs 99 USD a year. An organization also answers guideline 5.1.1(ix) directly. This is the owner's decision, made before the App Store Connect record is created (see [setup/accounts.md](setup/accounts.md)).

## The name

"Chairside" is a common word in dentistry, and the App Store already has apps whose names start with it. A search of the United States store on 16 December 2026 found "Chairside Booking", "Chairside - Dental Records" (released 15 December 2026), "Chairside Fitting" and "Chairside Scan", and none named exactly "Chairside". App names are unique in App Store Connect and are held once an app record is created, so creating the record early protects the name.

The staged listing uses "Chairside: Cancer News", which says what the app is in search results; the fallback is "Chairside". The icon's label on the Home Screen stays "Chairside" with no medical words, so a reader's phone does not announce their diagnosis.

A search of trademark aggregator sites found a live CHAIRSIDE registration for dental goods (classes 5 and 10) and no live CHAIRSIDE registration for software (unverified: these are third-party copies of USPTO records). Before spending on the name, the owner checks the USPTO's own search.

## The listing

The listing is staged in [`config/app_store_listing.json`](../config/app_store_listing.json): name and fallback, subtitle, keywords, promotional text, description, What's New, the support, marketing, privacy and accessibility addresses, ten screenshot captions with the screen each one shows, the review notes, and the Accessibility Nutrition Labels to evaluate. Nothing in it has been sent to Apple.

`site/test/app_store_listing_test.dart` checks it on every push:

- Apple's limits: name and subtitle at most 30 characters, promotional text 170, description and What's New 4,000, keywords 100 bytes, at most ten screenshots.
- Apple's keyword advice: no spaces after commas, no duplicates or plurals of a term already there, no word already in the name or subtitle, no category names or "app".
- Every language rule from `chairside_rules`: banned words, exclamation marks, long dashes, curly quotes, placeholders.
- No competitor names, prices, "free", "best" or other unverifiable claims, and no Google or Gemini trademarks in store metadata.
- The description says "not medical advice" and names the care team, links the editorial standards, and uses "for iPhone and iPad" rather than "iPhone app" (Apple's trademark guidance).
- The review notes explain the six-story edition, the lack of sign-in, guideline 1.4.1 and AI assistance.

| Item | Plan |
| --- | --- |
| Name | "Chairside: Cancer News" (22 characters); fallback "Chairside" |
| Subtitle | "Daily research, in plain words" (30 characters) |
| Category | News, primary. The secondary category is left empty; Medical is the candidate if it helps discovery |
| Promotional text | Can change at any time without a new build: use it for honest news about the app, never for keywords (Apple says it does not affect search) |
| Screenshots | Captured automatically from the app by integration tests for the required iPhone and iPad sizes. Apple shows the first one to three in search results when there is no preview video, so the first three carry the story: plain words, an edition that ends, a source behind every story |
| App previews | None at launch (up to three, 30 seconds each, if added later) |
| Support, marketing, privacy | https://readchairside.com/support, https://readchairside.com/, https://readchairside.com/privacy |
| Accessibility URL | https://readchairside.com/accessibility |
| Export compliance | Uses only HTTPS through Apple's networking stack, plus an Ed25519 signature check that authenticates the edition and encrypts nothing; answered accordingly |

## Accessibility Nutrition Labels

Product pages on iOS 26 and later show which accessibility features an app supports. Apple says providing them is "voluntary to start", and a feature should be claimed only when people can complete the app's common tasks with it. After the Phase 5 tests and the owner's VoiceOver walkthrough on TestFlight, evaluate in this order and claim only what passes: VoiceOver, Voice Control, Larger Text, Dark Interface, Differentiate Without Color Alone, Sufficient Contrast, Reduced Motion. Captions and Audio Descriptions do not apply: the app has no video. Link the accessibility URL above.

## Launch sequence

1. Create the App Store Connect record as soon as the developer account exists, to hold the name. The website's [launch switches](website.md#launch-switches) stay off.
2. Submit a featuring nomination in App Store Connect. Apple asks for "a minimum of two weeks notice" and recommends "submitting a nomination up to three months in advance" for wider consideration; accessibility is among the qualities its editors look for.
3. Submit for review. Once approved, optionally publish a pre-order: a new app's release date can be 2 to 180 days after the pre-order is published, and Apple downloads the app and notifies everyone who pre-ordered on release day. Apple does not tell them if the date moves, so pick a date that will hold.
4. Turn on the website's `appStoreId` switch (with `preOrder: true` during a pre-order) and replace the home page's text link with Apple's official badge artwork.
5. Release, then start a phased release from App Store Connect.
6. Reply to App Store reviews in App Store Connect, especially reports of errors.

Planned for Phase 5, for the owner to confirm: the app asks for a rating with Apple's standard prompt at most once a year, only after the reader has reached the end card on several different days, and never during a story. The count lives on the device and is never sent anywhere. The About sheet also gets a plain "Rate Chairside" link. Apple allows the prompt "up to three times in a 365-day period".

After launch, two App Store Connect features need no code and collect nothing from readers: product page optimization (Apple's own tests of alternate icons and screenshots) and custom product pages (alternate pages with their own address, for example one written for caregivers).

## Review notes

The review notes are staged in `config/app_store_listing.json` (`review_notes`) and checked with the listing.

## Release

After approval, the owner starts a phased release. Builds are uploaded from the iOS release workflow (Phase 5) using an App Store Connect API key; see [decision 0009](decisions/0009-ci-on-github-actions.md).
