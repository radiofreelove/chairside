# App Store

What Apple's rules mean for Chairside, what is prepared, and what the owner does by hand. Everything was checked against Apple's pages on 2026-12-23. The app has not been submitted.

The listing is in [`config/app_store_listing.json`](../config/app_store_listing.json).

## Review guidelines

From the [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/):

| Guideline | What a reviewer may ask | The answer |
| --- | --- | --- |
| 1.2 User-generated content, which names AI content creation apps | Can people make or post content? | No. There is no prompt, no upload, and no contact between readers. Errors can be reported by email. |
| 1.4.1 Medical apps, which may be reviewed more closely | Is the medical information right? | It is news in the News category, without advice or doses. Every story links to its source. The method, the limits, and the review of 30 stories are public. The first page says that it is not medical advice, and the last page and About ask readers to bring questions to their care team. |
| 2.1 Completeness | Why does it stop after six stories? | On purpose. The review notes say so, and a live edition is up during the review. |
| 2.5.19 Hidden or dormant features | Are there any? | None. There are no flags, no remote settings, and no hidden modes. |
| 4.2 Minimum functionality | Is this a website in a frame? | No. It checks signatures, works offline, filters, saves, reads aloud, and prints, and there is no web view in it. |
| 5.1.1 and 5.1.2 Data | What is collected? Does AI see personal data? | Nothing is collected. The models see public text and never anything about readers. |
| 5.1.1(ix) Regulated fields | Should a company publish this? | It is a news publication by one person that handles no health records. If Apple disagrees, the owner can enroll as an organization. |
| 5.2.1 Other people's material | Whose text and fonts are these? | Stories are written new and link to their source. Abstracts are never shown. The fonts are under the SIL Open Font License. |

## Listing

`dart run chairside_engine check config_and_doc_parity` tests the listing: at most 30 characters for name and subtitle, 170 for the promotional text, 4,000 for the description, and 100 bytes for keywords, without spaces after commas, repeats, or words from the name. It also refuses advertising words.

| Field | Value |
| --- | --- |
| Name | Chairside: Cancer News |
| Subtitle | Daily research, in plain words |
| Category | News |
| Price | Free |
| Country | United States |
| Privacy label | Data Not Collected |
| Encryption | No exempt encryption to declare. The app uses `https` and checks signatures. |

## Age rating

Apple's levels are 4+, 9+, 13+, 16+, and 18+. Frequent medical or treatment information leads to 16+, and infrequent to 13+ ([Apple's table](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions), checked 2026-12-23). Chairside answers the questions honestly and expects 16+ or 18+.

## Accessibility labels

Apple lets developers claim nine accessibility features on the product page. Claims are voluntary for now ([overview](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels), checked 2026-12-23). Chairside claims none before a person has tested it on a real device. See [Accessibility](accessibility.md#what-software-cannot-tell).

## SDK

Uploads have to be built with Xcode 26 and the iOS 26 SDK since April 28, 2026 ([Upcoming requirements](https://developer.apple.com/news/upcoming-requirements/), checked 2026-12-23). In past years the next version became the minimum each April. Apple has not announced a date for Xcode 27 yet, so April 2027 is an expectation (unverified). The [quarterly check](operations.md#the-calendar) looks for it.

## Steps to a release

| Step | Who |
| --- | --- |
| 1. Join the Apple Developer Program for $99 a year, register `com.readchairside.app`, and create the app in App Store Connect | Owner |
| 2. Create an App Store Connect API key with the role App Manager, and put it with the signing certificate into the environment `ios-release` | Owner |
| 3. Put both public signing keys into `edition_keys.json` and run `codegen` | Agent |
| 4. Run the release job, which builds, signs, and uploads version 1.0 (1) to TestFlight | Agent, after the owner says yes |
| 5. Walk through the app on a real iPhone and iPad with the [list](accessibility.md#what-software-cannot-tell) | Owner |
| 6. Check that a live edition is up, and take the store pictures again from it | Agent |
| 7. Read every field in App Store Connect and press **Submit for Review** | Owner |
| 8. After approval, release in phases, put the App Store id into [`launch.json`](../apps/chairside_site/launch.json), and publish the website | Agent |
| 9. Download the app from the store and check that it opens today's edition | Owner |

No agent submits anything to Apple.

## If Apple says no

Read the exact guideline in the message. Answer in App Store Connect with facts and links from the table above. Change the app only if the reviewer is right, and write a decision record when a rule of the project changes.
