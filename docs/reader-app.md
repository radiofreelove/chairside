# Reader app

Chairside for iPhone and iPad. Built in Phase 5. This page specifies what the app does and how; the visual details are in [design-system.md](design-system.md) and the accessibility requirements in [accessibility.md](accessibility.md).

## Platform

| Item | Value |
| --- | --- |
| Bundle ID | `com.readchairside.app` |
| Devices | iPhone and iPad, one universal app |
| Store | United States App Store only |
| Minimum iOS | 17.0 |
| Build toolchain | Flutter 3.50.3, Xcode 26 with the iOS 26 SDK |
| UI library | `cupertino_ui` (see [decision 0007](decisions/0007-cupertino-ui-package.md)) |
| Home-screen name | Chairside |

## Allowed dependencies

Only Flutter-team packages and in-repo packages:

- `cupertino_ui` for widgets,
- `http` and `cupertino_http` for the single edition request through Apple's networking stack,
- `shared_preferences` for small settings,
- `path_provider` for the Caches directory,
- `chairside_model` and `chairside_rules` from this repository.

Speech, sharing and printing use a small Swift bridge in `apps/reader/ios` that calls Apple frameworks directly (AVFoundation, UIKit). The edition's signature is checked in Dart by `readSignedEdition` in `chairside_model` (see [decision 0011](decisions/0011-signature-check-in-dart.md)). This keeps third-party code, and its privacy-manifest obligations, out of the app. Adding any other dependency needs an architecture decision record.

## Screens

### Feed

- The masthead fills the top quarter of the screen and holds nothing tappable: "Chairside", the presence line "Curated for quiet company in the chair", and the disclaimer "Curated oncology research summaries · Educational only, not medical advice".
- The edition date, written out ("Tuesday, 15 December").
- At most six story cards, one at a time in reading order, filtered on the device.
- The end card centers on the canvas with generous whitespace: "You're all caught up for today. Rest easy." with the reminder "Bring any questions to your care team." When the reader has saved stories, a full-width "Clinic Visit Prep" pill opens the visit sheet directly, with no numeric count badge.

### Story card

- Surfaces step flatly from `canvas` to `card` to `well` with hairline `border` lines and no drop shadows; interactive outlines use `controlBorder`.
- Badge, headline, Layer 1 ("why it matters") and the source name with a tappable `https` link to the primary record.
- "Study notes" expands Layer 2, study context and glossary terms. Glossary terms open a short definition sheet.
- Actions, each at least 52 pt tall: "Save for my oncologist" as a full-width primary pill above a two-column row for "Leave a quiet nod" and "Listen". Above 1.5 times text scale, all three pills stack in a single column.
- "Question for my oncologist": a private text field of up to 280 characters, stored with the saved story.
- A correction note, when the editor has published one, shown in the `amber` accent above Layer 1.

### Thumb bar

A 72 pt bar at the bottom with targets of at least 56 pt, aligned to the reader's chosen hand: Filter, Comfort, Visit prep, About, and Next card (which becomes Back to top on the end card). All five positions stay present on every screen, including the end card, so spatial memory does not shift. On narrow widths or large text scales up to 3.1 times, the bar adapts cleanly (for example moving Next card to its own row nearest the thumb) so whole labels never clip.

### Sheets

Every sheet caps its height at 75 percent of the screen so the top 25 percent quiet zone stays clear, keeps dismiss and primary actions at least 52 pt tall within comfortable reach, and uses Apple system symbols via `cupertino_ui` rather than third-party icon fonts.

| Sheet | Contents |
| --- | --- |
| Diagnosis filter | Single-select list: All Cancer Advances, the 13 cancer tags, Saved |
| Comfort settings | Palette (Warm Dark default, or Warm Paper; high-contrast pairs follow iOS Increase Contrast automatically), text comfort scale (1.0, 1.2, 1.4), thumb bar hand (left or right), with a live preview |
| Clinic Visit Prep | Saved stories with their questions, retracted-story notices when applicable, and a free-text visit note; separate "Share visit list" and "Print visit list" actions |
| About, safety & editorial standards | What Chairside is, the care-team reminder, how stories are made (including AI-assisted drafting and human approval), links to the privacy policy and editorial standards on the website, open-source licenses |
| Glossary definition | One term and its plain-language definition |

## The edition request

The app makes exactly one kind of network request:

```text
GET https://readchairside.com/edition/v1/latest.json
```

- No query string, no cookies (an ephemeral `URLSession` configuration), no custom headers, no identifiers.
- Made at launch and when the app returns to the foreground if the cached edition is more than 3 hours old. Never in the background.
- The response is a signed envelope (see [edition-format.md](edition-format.md)). `readSignedEdition` in `chairside_model` verifies the Ed25519 signature against the public keys compiled into the app (`trustedEditionKeys`) before the payload is parsed. Any failure rejects the whole file.
- A verified edition replaces the cached one only if its `edition_date` is the same or newer (or a newer `published_at` on the same date), checked against a persisted watermark (`chairside.edition_watermark.v1`) in `shared_preferences` so clearing Caches never lets an older edition load (rollback protection).

### When things go wrong

| Situation | What the reader sees |
| --- | --- |
| No network, cached edition exists | The cached edition, with its date and "You're offline. This is the latest edition you have." |
| No network, nothing cached | A calm offline card: "You're offline, and no edition has been saved on this device yet." with a Try again button |
| Signature fails or the file is malformed | The cached edition if there is one; otherwise "Today's edition couldn't be checked. Please try again later." The bad file is never shown. |
| Cached edition is more than 36 hours old | The edition with "Today's edition isn't ready yet. Here is the latest one." |

Release builds never fall back to sample data. Sample editions exist only in tests and debug previews.

## On-device storage

Nothing below ever leaves the device.

| Key or file | Store | Contents |
| --- | --- | --- |
| `chairside.comfort.v1` | `shared_preferences` | Palette, comfort scale, thumb bar hand, selected filter |
| `chairside.nods.v1` | `shared_preferences` | IDs of stories the reader nodded to (most recent 500) |
| `chairside.saved.v1` | `shared_preferences` | Saved stories as full snapshots, each with saved time and the reader's question |
| `chairside.visit_note.v1` | `shared_preferences` | The free-text visit note |
| `chairside.edition_watermark.v1` | `shared_preferences` | Highest verified `edition_date` and `published_at` for rollback protection |
| `edition_cache_v1.json` | Caches directory | The last verified signed envelope, re-verified on load |

Saved stories are snapshots so they stay readable after the edition changes; when an edition's `retracted_ids` names a saved story, it stays visible marked with `AppCopy.storyRetractedNotice` until the reader removes it. The cache lives in Caches, which iCloud Backup excludes and iOS may clear; the app simply fetches again.

## Read-aloud, share and print

- **Listen** uses `AVSpeechSynthesizer` on the device. No audio or text is sent anywhere.
- **Share visit list** opens the system share sheet with plain text the reader can review first.
- **Print visit list** uses the system print dialog with a simple, large-type layout.

## Privacy manifest and label

- `PrivacyInfo.xcprivacy`: `NSPrivacyTracking` false, no tracking domains, no collected data types, and every required-reason API the app or its plugins use, declared with its reason (for example `UserDefaults` with reason `CA92.1`). Checked with Xcode's privacy report before each submission.
- App Store privacy label: Data Not Collected. See [privacy-and-security.md](privacy-and-security.md).

## iPad

One universal app. On iPad the content column stays at most 680 pt wide and centered, the thumb bar stays at the bottom edge within reach, sheets present as form sheets, and every orientation and window size is supported. Screenshots and overflow tests cover iPad sizes as well as iPhone.
