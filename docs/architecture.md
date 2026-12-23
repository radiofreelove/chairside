# Architecture

Four parts, each with one job. They share facts through one Dart package and meet only at one signed file.

```mermaid
flowchart LR
  SOURCES["12 public sources<br/>FDA, EMA, MHRA, PubMed, NCI, ..."]

  subgraph GH["GitHub Actions"]
    ENGINE["chairside_engine<br/>daily run, sweep, override, watchdog"]
    SITEBUILD["chairside_site<br/>builds plain HTML"]
    TESTS["Tests, design twin, iOS build"]
  end

  GEMINI["Google Gemini API<br/>sorts and writes"]

  subgraph CF["Cloudflare, free plan"]
    AI["Workers AI<br/>two auditors"]
    D1[("D1 database<br/>private")]
    EDITION["chairside-edition<br/>one signed file"]
    SITE["chairside-site<br/>readchairside.com"]
  end

  APP["Chairside for iPhone and iPad"]
  BROWSER["Any browser"]

  SOURCES -->|public text| ENGINE
  ENGINE <-->|public text, drafts| GEMINI
  ENGINE <-->|public text, drafts| AI
  ENGINE <-->|state, costs| D1
  ENGINE -->|signed edition| EDITION
  SITEBUILD -->|static files| SITE
  EDITION -->|same file for everyone| APP
  SITE --> BROWSER
```

No arrow leads from a reader back into the system.

## The parts

| Part | Job | Never does |
| --- | --- | --- |
| [`chairside_core`](../packages/chairside_core) | Holds every shared fact: the format, the signature check, 57 rules, budget math, reader logic, colors, words | Read files, open connections, or know about the others |
| [`chairside_engine`](../packages/chairside_engine) | Runs the pipeline, publishes files, generates code, checks the repository | Decide anything that a rule in the core already decides |
| [`chairside_site`](../apps/chairside_site) | Builds the website | Run in the browser |
| [`chairside_flutter`](../apps/chairside_flutter) | Shows the app's design on Linux, for tests | Ship |
| [`ios/`](../ios) | The app that readers install | Use code from outside Apple's frameworks |

All Dart code is one workspace with one [`pubspec.lock`](../pubspec.lock). See [ADR-0001](decisions/0001-dart-pub-workspace.md).

## Where trust ends

1. **Sources and models are not trusted.** Their text is data. It has to pass rules in code before it goes anywhere.
2. **The server is not trusted either.** An app believes a file because of its signature, not because of where it came from.
3. **The cache on the device is not trusted.** The app checks a saved edition again at every start.
4. **Pull requests are not trusted.** They run without secrets.

The signing key is the one thing that everything depends on. It exists in one GitHub environment and in the owner's backup.

## How Dart and Swift stay equal

The app is written in Swift, and the rules for readers are written in Dart. Three things keep them from drifting apart:

- **Generated code.** [`ChairsideContract.swift`](../ios/Chairside/Generated/ChairsideContract.swift) holds the models, limits, words, colors, and icons. `codegen --check` compares it byte by byte. See [Design token pipeline](design-token-pipeline.md).
- **Shared answers.** The files in [`test_vectors/`](../test_vectors) list inputs and expected results: signatures, broken editions, filters, saved stories, contrast. Dart writes them, and [`ChairsideCoreParityTests.swift`](../ios/Chairside/Tests/ChairsideCoreParityTests.swift) replays them.
- **The twin.** The Flutter app uses the Dart logic directly and follows the same design, so a mistake in the logic shows up on Linux.

## What happens in a day

1. At 08:17 UTC the engine reads the sources, sorts, writes, checks, signs, and publishes. [Autonomous pipeline](autonomous-pipeline.md) has every step.
2. An app that is opened asks for the file, unless it already did so in the past three hours.
3. At 22:00 UTC the watchdog looks at the costs and at whether the daily run worked.
4. On Mondays at 09:23 UTC the sweep looks for retractions.

## When a part is down

| Down | Readers notice |
| --- | --- |
| A source, Gemini, or Workers AI | An edition without new stories, or yesterday's |
| The database | Yesterday's edition |
| GitHub | Yesterday's edition |
| Cloudflare | The app shows its saved edition. The website is unreachable. |
| Everything | The app still opens and shows what it has |
