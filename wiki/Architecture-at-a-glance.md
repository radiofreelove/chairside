# Architecture at a glance

```mermaid
flowchart LR
  A["12 public sources"] -->|public text| B["Pipeline in Dart<br/>on GitHub Actions"]
  B <-->|text, drafts| C["Gemini Helium<br/>writes"]
  B <-->|text, drafts| D["Llama and Mistral<br/>check, on Cloudflare"]
  B <-->|state, costs| E[("Private database<br/>on Cloudflare")]
  B -->|one signed file| F["readchairside.com"]
  G["Website in Jaspr<br/>plain HTML"] --> F
  F -->|the same file for everyone| H["App for iPhone and iPad<br/>in Swift"]
  F --> I["Any browser"]
```

No arrow leads from a reader back into the system.

## The parts

| Part | Job |
| --- | --- |
| [Core](../packages/chairside_core) | Every rule and every shared fact, in plain Dart |
| [Engine](../packages/chairside_engine) | Reads, writes, checks, signs, and publishes |
| [Website](../apps/chairside_site) | Plain pages without scripts, built with Jaspr |
| [App](../ios) | What readers install: Swift and SwiftUI, without code from other companies |
| [Test twin](../apps/chairside_flutter) | The same screens in Flutter, so that the design can be tested on Linux. Nobody installs it. |

## Why Dart and Swift

One set of rules in Dart runs the pipeline, the website, and the test twin. The app is written in Swift, because Apple's own tools work best with VoiceOver and very large text. A program copies colors, words, limits, and keys from Dart to Swift, and both sides replay the same test files. If they ever disagree, the tests fail.

## If something breaks

There is no server to keep running. When the pipeline, a model, or the database is down, the last edition stays where it is. The app shows it with its date.

More in [Architecture](../docs/architecture.md), and the reasons are in the [decision records](../docs/decisions).
