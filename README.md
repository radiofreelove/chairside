# Chairside

![Chairside. Six cancer research stories at most. Then rest.](docs/assets/github-social-preview.png)

Chairside turns new cancer research into a short daily edition for people in treatment and the people beside them: six stories at most, in plain words, and then rest. It is educational cancer research news, not medical advice.

Questions about your own care belong to your care team. In an emergency in the United States, call 911.

## Where it stands

**State on 2026-12-23:** The first version is built and tested. It has not run live, no story has been published automatically, and the app is not in the App Store. The [roadmap](docs/roadmap.md) says what is missing.

## Verify it yourself in 30 seconds

You need [Flutter 3.50.4](https://docs.flutter.dev/get-started), which brings Dart. You need no key, and the check itself uses no network.

```sh
git clone https://github.com/radiofreelove/chairside.git
cd chairside
flutter pub get
dart run chairside_engine check-sentence --example
```

It checks sentences about an invented study against that study's own words. Four of its answers:

```text
Allowed: After 3 years, 81% of people who took zelvorafine were alive and free of cancer, compared with 74% of people who took a placebo.
Refused: After 3 years, 84% of people who took zelvorafine were free of cancer.
  numberNotInSource: The source does not give this number with this unit. Copy the number exactly, or leave it out.
Refused: People lived longer with zelvorafine.
  survivalClaimUnsupported: Say that people lived longer only when the source reports a mature, statistically significant gain in overall survival. Otherwise say that it is not yet known.
Refused: Zelvorafine is a breakthrough.
  hypeBreakthrough: Breakthrough is allowed only for symptoms such as breakthrough pain and for the FDA Breakthrough Therapy designation.
```

You can also [check the signature of an edition](docs/verify-an-edition.md) with OpenSSL and nothing from this repository.

## How a story is made

No person reads a story before it is published. So a story goes out only when code and three AI models from three companies agree, and every doubt keeps it back.

1. A program reads 12 public sources: regulators such as the FDA, major cancer journals, the National Cancer Institute, and trial registries.
2. **Gemini Helium** from Google writes a short card from the public text. Every call asks Google not to store it (`"store": false`), and spending stops at $15 a month in our ledger and at $20 in Google's settings.
3. **57 rules in Dart** compare every number, unit, outcome, comparison, and survival claim with the source, and refuse hype.
4. **Two auditors that Google did not make**, Llama 4 Scout from Meta and Mistral Small 3.1 from Mistral AI, run on Cloudflare. One looks for word-for-word quotes behind every claim, the other for balance and harms. Both have to agree.
5. The edition is signed, published as one file, and read back.
6. A person decides about exceptions: errors that readers report, unclear retraction notices, and alarms.

[How Chairside uses AI](docs/ai-use.md) names every model and what its maker keeps. [Editorial rules](docs/editorial-rules.md) says what code cannot catch.

## Claims and proof

| Claim | Proof |
| --- | --- |
| Code checks every number, unit, and outcome | The example above, and [`rule_coverage_test.dart`](packages/chairside_core/test/rule_coverage_test.dart), which demands a passing and a failing case for each rule |
| Every edition is signed | [Verify an edition](docs/verify-an-edition.md) with `curl`, `jq`, and OpenSSL |
| Spending has a hard stop | [Spending caps](docs/spending-caps.md), [`ai_models.json`](config/ai_models.json), [the ledger](migrations/0001_initial_d1.sql), and [`spend_test.dart`](packages/chairside_core/test/spend_test.dart) |
| No model approves its own work | [The instructions](prompts), and [How Chairside uses AI](docs/ai-use.md) |
| No tracking, no ads, no scripts on the website | [`safety_checks.dart`](packages/chairside_engine/lib/src/docs/safety_checks.dart), [`site_headers`](edge/site_headers), [`PrivacyInfo.xcprivacy`](ios/Chairside/Resources/PrivacyInfo.xcprivacy), and [`pubspec.lock`](pubspec.lock) |
| The app follows the same rules as the pipeline | [Shared test files](test_vectors), replayed in Swift by [`ChairsideCoreParityTests.swift`](ios/Chairside/Tests/ChairsideCoreParityTests.swift) |

## What is in here

| Folder | What it is |
| --- | --- |
| [`packages/chairside_core`](packages/chairside_core) | The format, the signature check, the 57 rules, budget math, and the logic for readers |
| [`packages/chairside_engine`](packages/chairside_engine) | The daily pipeline and every command |
| [`apps/chairside_site`](apps/chairside_site) | The website [readchairside.com](https://readchairside.com), written in Dart with Jaspr |
| [`ios`](ios) | **The app that readers get.** Native Swift 6 and SwiftUI for iPhone and iPad, planned for the US App Store |
| [`apps/chairside_flutter`](apps/chairside_flutter) | **A twin of that app for testing the design on Linux.** It is never shipped. |
| [`docs`](docs/README.md) and [`wiki`](wiki/Home.md) | Everything in words, in full and in short |

## What it costs

| What | Expected | Limit |
| --- | --- | --- |
| Gemini Helium | $3 to $10 a month, from a credit in a Google plan that the owner already has | $0.05 a call, $0.75 a day, $15 a month in our ledger, $20 a month at Google |
| Auditors, database, and website on Cloudflare | $0 | The free plan refuses more and sends no bill |
| Tests on GitHub | $0 for a public repository (unverified) | |
| Apple Developer Program | $99 a year | |

The owner pays. There are no ads, sponsors, or donations. [Costs](docs/costs.md) shows where each number comes from.

## Phases

| Phase | State |
| --- | --- |
| 0. Foundation | Built. The signing keys and the first live test are open. |
| 1. Design and core | Done |
| 2. Website | Built. The first deployment is open. |
| 3. Pipeline | Built and tested against stand-ins. No live run yet. |
| 4. Rehearsal, and a person's review of 30 stories | Open |
| 5. Apps | The twin is done. The iOS app is built, and its tests on simulators are being finished. |
| 6. App Store | Prepared |
| 7. Upkeep | Prepared |

The [roadmap](docs/roadmap.md) has the gate of each phase.

## More

- [Wiki](wiki/Home.md) for readers, [documentation](docs/README.md) for everyone who wants the details
- [Get help](SUPPORT.md), or [report a security problem](SECURITY.md) in private
- [Contribute](CONTRIBUTING.md), and please read the [code of conduct](CODE_OF_CONDUCT.md)
- AI agents start with [AGENTS.md](AGENTS.md)

The code is under the [MIT License](LICENSE). Fonts and packages keep their [own licenses](THIRD_PARTY_NOTICES.md).
