# Reader app

Chairside for iPhone and iPad is a native app in Swift 6 and SwiftUI. It needs iOS 17 or later and contains no code from outside Apple's frameworks and this repository.

It is not in the App Store yet. The [roadmap](roadmap.md) shows what is missing.

## What a reader can do

| Place | What it is for |
| --- | --- |
| Story | One page for each story, six at most, with plain-language words to know below the takeaways, then a resting page |
| Study notes | How the treatment works, what is still unknown, and the primary source with its publisher, publication date, and clinical identifiers (`NCT`, `PMID`, `DOI`), folded away until someone wants them |
| Filter | 13 topics, saved stories, or everything, with on-device story counts on every option and a live total before closing. When a topic or saved filter is active, the dock button names it (`Saved` or `Filter (N)`), every story page opens with a shaded summary banner and reset button, saved mode shows `Saved stories` in both the opening masthead and the compact header strip on later pages, and the resting page names the end of the filtered or saved list with a button back to today's edition. |
| Comfort | Light or evening colors, three steps of text size on top of the device's own, and the side of the thumb |
| Visit prep | Saved stories with saved date, clinical identifiers, any correction notice, a private question each (shown read-only and excluded from exports if a story is retracted), direct story and source links, inline confirmation before removing a story with a question or from an earlier edition, an in-session undo bar after removal (including inline on the empty Saved notice and Saved resting pages, returning directly to the restored story), a note for the visit (up to 4,000 characters, with a live character counter and an inline notice if text is trimmed), an exclusion notice whenever retracted stories are saved (even while Share and Print are hidden), and one page to share or print |
| About | How stories are made, links to the method, the corrections, and the privacy policy, and a way to report an error |
| Listen | Reads a story aloud on the device, starting with the study badge, headline, and evidence certainty before the summary. Readers can pause and resume at the current word, or stop completely; leaving the app or opening a sheet pauses active speech without auto-playing on return, and opening or closing study notes resets a speaking or paused reading so the next tap reads the visible page. A saved story that was retracted starts with its warning. |
| Quiet nod | A private mark that a story mattered. Nobody else sees it. |

[Design system](design-system.md) describes how all of this looks.

## The one request

The app asks for `https://readchairside.com/edition/v1/latest.json` when it opens, and when someone comes back after more than three hours. It sends no parameter, no cookie, and no identifier, stores no web cache, and follows no redirect. [`EditionFetcher.swift`](../ios/Chairside/Services/EditionFetcher.swift) holds all code that touches the network.

Before a word is shown, CryptoKit checks the signature, and the app checks the format, the date, and that the edition is not older than the last one. [Edition format](edition-format.md#what-a-reader-has-to-check) lists the steps in order.

Somebody who comes back sooner sees the edition from before. If the app had said that there is no connection, that line goes away, because nobody knows whether it is still true. A request that broke off because the reader left the app is followed by a new one only when the edition is more than three hours old or missing.

There are no feature flags, no remote settings, and no hidden modes.

## What a reader sees when something is wrong

| Situation | What the app shows |
| --- | --- |
| First start without a connection | "You're offline, and no edition has been saved on this device yet." and a button to try again |
| No connection later | The saved edition, with a line that says so and a button to try again |
| The file fails a check | The last good edition and "Today's edition couldn't be checked. Please try again later." with a button to try again |
| The newest edition is older than 36 hours | That edition, with a line that says so and a button to try again |
| Checking after a reader presses Try again | "Checking for today's edition." in the same shaded band, with the Try again button inactive until the request finishes |
| A day without stories | "There are no stories today. The next edition comes tomorrow." |
| A saved edition without stories that is late, or that nothing newer could replace | The line about the edition, and "The latest edition has no stories." |

An active edition notice stays visible on every story page and on the resting page without repeating its VoiceOver announcement on page turns. Automatic checks on launch or after three hours stay quiet over a saved edition. Only an explicit press on Try again shows the checking line. When a saved story is retracted, its notice and Review Visit prep action stay visible on every story page and on the resting page, and the Visit prep dock button shows the count of retracted stories (`Visit (N)`) in the attention style until they are removed.

The app never falls back to sample stories. A release build does not contain any.

## What stays on the device

| What | Where | Limit |
| --- | --- | --- |
| Topics, comfort choices, nods, notes, open story | The app's settings | 280 characters for a question, 4,000 for the note, the newest 500 nods, and the open story id (or resting card) for the current edition |
| Saved stories | The app's settings, as full copies | They stay readable after their edition is gone. If a story is retracted, its copy says so. |
| The last edition | The cache folder, left out of backups | One file. It is checked again at every start. On a full device the older file makes way for the new one. |
| When it is fair to ask for a review | The app's settings | Once in 365 days at most, after five different days that ended on the resting page |

Deleting the app deletes all of it. A backup of the device includes the settings.

## How the code is laid out

| Folder | What it holds |
| --- | --- |
| [`App/`](../ios/Chairside/App) | The window and the model that joins everything |
| [`Core/`](../ios/Chairside/Core) | The reader logic, a Swift copy of the Dart rules |
| [`Generated/`](../ios/Chairside/Generated) | Models, words, limits, colors, and keys, written by a program |
| [`Services/`](../ios/Chairside/Services) | Download, storage, voice, and print |
| [`Theme/`](../ios/Chairside/Theme) | Sizes, fonts, and the drawings of the panes |
| [`Views/`](../ios/Chairside/Views) | The screens |
| [`Tests/`](../ios/Chairside/Tests) | Shared vectors, unit tests, and tests that use the app like a reader |

All code runs with strict concurrency checks, and warnings are errors. The model and the screens belong to the main actor. Download and signature checks run away from it.

`TestLaunch.swift` lets a test hand the app an edition. The whole file is inside `#if DEBUG`, so the build for the App Store does not contain it.

## Building it

You need a Mac with Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The Xcode project is made from [`project.yml`](../ios/project.yml) and never committed.

```sh
brew install xcodegen
xcodegen generate --spec ios/project.yml
open ios/Chairside.xcodeproj
```

Without real public keys in [`edition_keys.json`](../config/edition_keys.json), the app refuses every edition, as it should. [`ios-ci-release.yml`](../.github/workflows/ios-ci-release.yml) builds and tests it on GitHub's Macs.

On Linux, the [design twin](../apps/chairside_flutter/README.md) shows the same screens.
