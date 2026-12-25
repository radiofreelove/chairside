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

Uploads have to be built with Xcode 26 and the iOS 26 SDK since April 28, 2026 ([Upcoming requirements](https://developer.apple.com/news/upcoming-requirements/), checked 2026-12-23). In past years the next version became the minimum each April. Apple has not announced a date for Xcode 27 yet, so April 2027 is an expectation (unverified). The [quarterly check](operations.md#the-calendar) looks for it. Builds with the iOS 27 SDK also need a launch screen, which Chairside has ([Apple's note TN3208](https://developer.apple.com/documentation/technotes/tn3208-preparing-your-apps-launch-screen-to-meet-app-store-requirements), checked 2026-12-23).

**The folding iPhone.** Apps built with the iOS 26 SDK run on it, with empty space around them when it is open. The iOS 27 SDK fills most of the inner display, and the iOS 27.1 SDK all of it ([Apple's guide](https://developer.apple.com/iphone-duo/prepare/), checked 2026-12-23). The layout of Chairside asks only how much room it has, and the [design twin](../apps/chairside_flutter/README.md) tests both displays.

## Pictures

Apple asks for at least one picture of an iPhone of the usual size and one of the 13-inch iPad, and takes up to ten of each ([Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/), checked 2026-12-23). The same page says that apps built with the iOS 27.1 SDK or later need pictures for the folding iPhone from April 2027 on.

[`ios-ci-release.yml`](../.github/workflows/ios-ci-release.yml) takes five pictures each on an iPhone 17, an iPhone 17 Pro Max, and a 13-inch iPad Pro. They show the sample stories. Before the app is submitted, they have to be taken again from a live edition.

## Steps to a release

| Step | Who |
| --- | --- |
| 1. Join the Apple Developer Program for $99 a year, register `com.readchairside.app`, and create the app in App Store Connect | Owner |
| 2. Make [a certificate, a profile, and an API key](#certificate-profile-and-key), and paste them into the environment `ios-release` | Owner |
| 3. Put both public signing keys into `edition_keys.json` and run `codegen` | Agent |
| 4. Open [iOS](https://github.com/radiofreelove/chairside/actions/workflows/ios-ci-release.yml), choose **Run workflow** on `main`, and type the build number, `1` for the first. The run installs a pinned, SHA-256-verified XcodeGen release via [`ios/install_xcodegen.sh`](../ios/install_xcodegen.sh), tests everything again, builds, signs, looks inside the finished app, records the SHA-256 digest of `Chairside.ipa` in the workflow summary, attaches a signed GitHub build provenance attestation, and uploads the package to TestFlight. Each upload needs a higher number. | Agent, after the owner says yes |
| 5. Walk through the app on a real iPhone and iPad with the [list](accessibility.md#what-software-cannot-tell) | Owner |
| 6. Check that a live edition is up, and take the store pictures again from it | Agent |
| 7. Read every field in App Store Connect and press **Submit for Review** | Owner |
| 8. After approval, release in phases, put the App Store id into [`launch.json`](../apps/chairside_site/launch.json), and publish the website | Agent |
| 9. Download the app from the store and check that it opens today's edition | Owner |

No agent submits anything to Apple.

## Certificate, profile, and key

The owner makes these once. Only the Account Holder or an Admin of the developer account can ([Apple on certificates](https://developer.apple.com/help/account/certificates/certificates-overview/), checked 2026-12-23). It needs a browser and a terminal with OpenSSL 3, and no Mac.

1. Make a private key and a request for a certificate:

   ```sh
   openssl req -new -newkey rsa:2048 -nodes \
     -keyout apple-distribution.key -out apple-distribution.csr \
     -subj "/CN=Chairside distribution"
   ```

2. Under [Certificates](https://developer.apple.com/account/resources/certificates/list), add one of the kind **Apple Distribution**, upload `apple-distribution.csr`, and download `distribution.cer`.
3. Under [Profiles](https://developer.apple.com/account/resources/profiles/list), add one of the kind **App Store Connect** for `com.readchairside.app` with this certificate, and download it.
4. Pack the certificate with its key, and choose a password:

   ```sh
   openssl x509 -inform der -in distribution.cer -out distribution.pem
   openssl pkcs12 -export \
     -inkey apple-distribution.key -in distribution.pem -out distribution.p12
   ```

5. Turn both files into one line of text each, because a secret on GitHub is text:

   ```sh
   openssl base64 -A -in distribution.p12 -out certificate.txt
   openssl base64 -A -in NAME.mobileprovision -out profile.txt
   ```

6. In App Store Connect, open **Users and Access, Integrations, App Store Connect API, Team Keys**, and make a key with the role **App Manager** ([Apple's guide](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api), checked 2026-12-23). The file can be downloaded once.
7. Paste these into the environment `ios-release` on GitHub:

   | Secret | What it holds |
   | --- | --- |
   | `APPLE_CERTIFICATE_P12` | The text in `certificate.txt` |
   | `APPLE_CERTIFICATE_PASSWORD` | The password from step 4 |
   | `APPLE_PROVISIONING_PROFILE` | The text in `profile.txt` |
   | `ASC_KEY_ID` | The ID of the API key |
   | `ASC_ISSUER_ID` | The issuer ID above the list of keys |
   | `ASC_PRIVATE_KEY` | Everything in the `.p8` file |

8. Keep `apple-distribution.key` and the `.p8` file in the password manager, and delete the other files.

A certificate and a profile end after some time. An expired one stops new uploads and changes nothing for the app in the store ([Apple](https://developer.apple.com/support/certificates/), checked 2026-12-23). Then repeat the steps.

These commands were tried with a certificate that a test had signed. The release job has not run yet, because it needs a real one.

## If Apple says no

Read the exact guideline in the message. Answer in App Store Connect with facts and links from the table above. Change the app only if the reviewer is right, and write a decision record when a rule of the project changes.
