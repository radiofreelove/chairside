# App Store Compliance

Metadata in `config/app_store_listing.json` (`age_rating: "13+"`, replacing retired `"12+"`) satisfies US App Store limits (`name`, `<= 30` char subtitle, `<= 170` char promo text, `<= 100` UTF-8 byte keywords, `<= 4000` char description).

TestFlight release prerequisites (`ios-release.yml`):
- GitHub Actions runner `xcode-27` pinned to `DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer` (stable GA Xcode 27.2, iOS 27.2 SDK) with a fast-fail preflight check requiring `iphoneos` SDK major version `>= 27`.
- Repository variables `APPLE_TEAM_ID` and `APP_STORE_APP_ID` (numeric App Store Connect app ID).
- `SHORT_VERSION` (`1.0.0`) parsed automatically from `apps/chairside_app/pubspec.yaml` and passed alongside `--apple-id`, `--bundle-id com.readchairside.app`, and `--bundle-version` to `xcrun altool --upload-package`.
- An Admin-role App Store Connect API key saved in the `ios-release` environment (`APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_PRIVATE_KEY`).
- At least one registered iOS or iPadOS device on the Apple Developer team so `xcodebuild -allowProvisioningUpdates` automatic cloud signing can mint provisioning profiles.

App Review notes address:
- Guideline `1.4.1`: direct primary medical citations on every card and prominent non-medical disclaimers.
- Guideline `1.2`: no user-generated public feed, accounts, comments, or social features; AI-summarized primary research is multi-stage audited across isolated Gemini models and 82 deterministic Dart rules with a public retraction ledger and visible primary source citations.
- Guideline `2.5.4`: background audio strictly for user-started spoken reset tracks.
- Guideline `4.2`: native offline Cupertino workbench for iPhone and 3-zone iPadOS, Core Haptics multi-cycle breathing patterns, `AVAudioPlayer` and `AVSpeechSynthesizer` spoken resets, on-device Ed25519 signature verification, and offline 1-page PDF clinic visit sheet export.
- Guideline `5.1.1` / `5.1.2(i)`: `Data Not Collected`, zero user data sent to AI, backend `store: false`, 55-day Google Paid Tier abuse-monitoring logs, 7-day Google AI Studio and Cloud project logging minimum, and pinned Xcode 27.2 (iOS 27.2 SDK) builds on `xcode-27` ahead of Apple's April 2027 iOS 27 SDK mandate.
