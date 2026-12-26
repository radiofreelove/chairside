# Design system

Chairside looks like window light on a folded sheet of paper. This page describes the design as it is today. The reasons, the comparisons, and the ideas that were dropped are in [ADR-0006](decisions/0006-modern-2027-design-system.md).

Everything here starts in one file, [`config/design_tokens.json`](../config/design_tokens.json). Generated code carries it to the website, the Flutter design twin, and the iOS app, as [Design token pipeline](design-token-pipeline.md) explains. The command `dart run chairside_engine check config_and_doc_parity` compares the color tables and the words on this page with the settings and the code, so they cannot drift apart unnoticed.

## Principles

- **Paper is square, touch is round.** Sheets have 3 point corners. Anything that can be pressed is a capsule.
- **Six panes, because an edition has six stories at most.** They form the light behind the date, the progress rail, and the end card. Four panes that rise like steps show how settled the evidence is.
- **Shapes never speak alone.** Words stand beside every rail and every evidence meter, so nothing depends on seeing a color or a shape.
- **The page has a crease.** The lit side holds the first layer. The shaded side holds numbers and study notes.
- **Nothing else.** No shadows, no decorative gradients, no ornament, no ribbon, no cross.

## Colors

The app follows the device's light or dark setting, and the Comfort sheet can override it. The high contrast palettes follow the device's Increase Contrast setting.

| Token | `daylight` | `evening` | `daylight_high_contrast` | `evening_high_contrast` |
| --- | --- | --- | --- | --- |
| `canvas` | `#DCD6DA` | `#201B21` | `#F0ECEE` | `#110D12` |
| `card` | `#ECE8EA` | `#2A242B` | `#FAF8F8` | `#1A151B` |
| `inset` | `#E3DDE1` | `#352E37` | `#EAE5E8` | `#251F27` |
| `dock` | `#F2EFF0` | `#3A323C` | `#FCFAFA` | `#2B242D` |
| `wash` | `#EFE4D3` | `#43383A` | `#FBF0DA` | `#33292B` |
| `primary_text` | `#2F2131` | `#F0E7E3` | `#1C121D` | `#FBF6F2` |
| `secondary_text` | `#544452` | `#CDC1C8` | `#3A2D39` | `#E6DCE2` |
| `control_border` | `#7A6A77` | `#94858F` | `#58495A` | `#B8AAB5` |
| `crease` | `#C6BDC3` | `#463D48` | `#A79CA5` | `#5D5260` |
| `light` | `#865D1B` | `#EBCB92` | `#714D12` | `#FFDC98` |
| `accent_positive` | `#36512F` | `#B1CAA1` | `#213C1C` | `#C9E3B8` |
| `accent_attention` | `#7F331F` | `#EDB09A` | `#672110` | `#FFCAB5` |
| `accent_info` | `#54407A` | `#CDBFEA` | `#3B2A5E` | `#E0D4F9` |
| `primary_fill` | `#3D2A40` | `#EBCB92` | `#2A1A2C` | `#FFDC98` |
| `primary_label` | `#F7EFE6` | `#2A2029` | `#FBF7F2` | `#1C121D` |

`canvas` is the room behind the sheet. `card` is the lit side of the sheet, and `inset` is the shaded side. `wash` is the patch of light behind the date. `light` fills lit panes. The four website surfaces are the two sides of the page and the light on each:

| Token | `daylight` | `evening` | `daylight_high_contrast` | `evening_high_contrast` |
| --- | --- | --- | --- | --- |
| `page` | `#ECE8EA` | `#2A242B` | `#FAF8F8` | `#1A151B` |
| `fold` | `#DCD6DA` | `#201B21` | `#F0ECEE` | `#110D12` |
| `light_on_page` | `#F6E9D2` | `#3B3233` | `#FDF4E2` | `#2B2324` |
| `light_on_fold` | `#EBDDC6` | `#30282B` | `#F6E9D3` | `#211A1C` |

### Floors that every palette meets

[`token_validator.dart`](../packages/chairside_core/lib/src/design/token_validator.dart) refuses a token file that breaks one of these, and [`design_test.dart`](../packages/chairside_core/test/design_test.dart) proves that each rule can fail.

- No pure black, no pure white, and none of the five colors of the retired looks.
- **Blue ceiling:** on every surface, blue is at most 0.08 above the stronger of red and green, on a scale from 0 to 1. That keeps surfaces away from hospital blue.
- The contrast floors in the next table, measured with the formula of [WCAG 2.2](https://www.w3.org/TR/WCAG22/#dfn-contrast-ratio).

This is the lowest measured ratio in each group, across every surface where the color appears, as of 2026-12-25:

| Group | Floor | `daylight` | `evening` | `daylight_high_contrast` | `evening_high_contrast` |
| --- | --- | --- | --- | --- | --- |
| Primary text | 7.0 | 10.61 | 9.24 | 14.62 | 13.11 |
| Secondary text | 6.0, or 7.0 in high contrast | 6.31 | 6.46 | 10.45 | 10.52 |
| Control border | 3.0 | 3.53 | 3.53 | 6.71 | 6.79 |
| Lit pane | 3.0, or 6.0 in high contrast | 4.08 | 8.45 | 6.09 | 12.23 |
| Accent text | 4.5 | 6.13 | 6.63 | 9.36 | 10.31 |
| Main button label | 7.0 | 11.50 | 10.09 | 15.35 | 13.82 |

## Type

Three families ship with the app and the website. All are under the SIL Open Font License 1.1, carry new names because of reserved font names, and are never loaded from another server.

| Family | Made from | Used for |
| --- | --- | --- |
| Chairside Display | Piazzolla | Headlines |
| Chairside Text | IBM Plex Sans | Everything a reader reads |
| Chairside Figures | Red Hat Mono | Numbers, badges, dates |

[`build_fonts.py`](../assets/fonts/build_fonts.py) makes the six font files from the originals with pinned tools. [`fonts.json`](../assets/fonts/fonts.json) records the source and the SHA-256 of each file, and [the third-party notices](../THIRD_PARTY_NOTICES.md) name every original.

Sizes in the app, in points at the reader's standard text size:

| Style | Font | Size | Line height | Weight |
| --- | --- | --- | --- | --- |
| `masthead` | Chairside Display | 31 | 1.08 | 600 |
| `headline` | Chairside Display | 24 | 1.2 | 600 |
| `end_headline` | Chairside Display | 34 | 1.14 | 600 |
| `sheet_title` | Chairside Display | 27 | 1.15 | 600 |
| `lead` | Chairside Text | 18 | 1.48 | 400 |
| `body` | Chairside Text | 17 | 1.48 | 400 |
| `body_strong` | Chairside Text | 17 | 1.48 | 650 |
| `control` | Chairside Text | 16 | 1.25 | 550 |
| `note` | Chairside Text | 15 | 1.42 | 400 |
| `caption` | Chairside Text | 13.5 | 1.38 | 400 |
| `dock_label` | Chairside Text | 12 | 1.1 | 550 |
| `dock_primary` | Chairside Text | 17 | 1.15 | 650 |
| `badge` | Chairside Figures | 13 | 1.4 | 500 |
| `date` | Chairside Figures | 14.5 | 1.35 | 500 |
| `figure` | Chairside Figures | 21 | 1.2 | 500 |

Sizes on the website, in pixels. They grow with the window:

| Style | Font | Narrow window | Wide window | Line height | Weight |
| --- | --- | --- | --- | --- | --- |
| `hero` | Chairside Display | 40 | 64 | 1.05 | 600 |
| `title` | Chairside Display | 34 | 50 | 1.08 | 600 |
| `section` | Chairside Display | 26 | 34 | 1.15 | 600 |
| `subsection` | Chairside Display | 20 | 22 | 1.25 | 600 |
| `lead` | Chairside Text | 19 | 21 | 1.5 | 400 |
| `body` | Chairside Text | 17 | 18 | 1.6 | 400 |
| `control` | Chairside Text | 17 | 17 | 1.25 | 550 |
| `note` | Chairside Text | 15 | 15.5 | 1.5 | 400 |
| `figure` | Chairside Figures | 15 | 16 | 1.5 | 500 |

### How text grows

- The app follows the system text size, times the reader's choice in the Comfort sheet: 1.0, 1.2, or 1.4.
- Text grows to 3.1 times its size. Paragraphs grow in full. Near the largest size a long word can then break in two: chemotherapy on the narrowest phones, recommendations even on the iPhone 17 Pro Max.
- A headline stops at 56 points, and never before it has doubled.
- When its longest word is wider than the column, a headline or a button label shrinks until the word fits, to 1.75 times its size at the least, so that words stay whole.
- A dot between two parts stays with the words before it. No line starts with one.
- Above 1.5 times, or on a screen under 340 points wide, rows turn into stacks.
- Two compared numbers stand beside their bars while the caption under each bar has room for 12 times its own text size, which is 162 points at the standard size. With less room, or with a long number such as "more than 11 months", each number stands above its bar.

## Sizes

| Group | Values in points |
| --- | --- |
| Space | 4, 8, 12, 16, 20, 28, 44 |
| Corners | 3 for paper, 14 for the top of a sheet, 30 for controls |
| Touch targets | Main buttons 52 high, dock buttons 56 by 56, everything else at least 48, with 8 between them |
| Smallest screen | 320 by 568 |
| Reading column | At most 680 wide, with side margins of 20, or 16 below a width of 360 |
| Masthead strip | 72 high |
| Low sheets | An eighth taller than their words need, so that the next larger text size still fits |

Floors for touch targets are 52, 56, 48, and 8, and the floor for the spare room of a sheet is 12 percent. A token file with less is refused.

On a phone, iOS 26 draws a sheet that is not as tall as the screen 4 percent smaller, together with everything in it (measured on simulators with iOS 26.5). There a main button is 50 points high.

On an iPad, the system draws the buttons of a small window over its upper left corner. On iPadOS 26.5 they take 66 by 43 points, counted from the safe edge. So they sit lower when the window touches the top of the screen. The light of the header goes on behind them, and the words start below.

### Dock

The dock floats 8 points from the edges, is level, and has a corner radius of 34. Its six buttons are Filter, Comfort, Visit prep, About, Previous, and Next story. On the last page the main button reads Back to top.

| Room | Arrangement |
| --- | --- |
| A phone held upright | Two rows. The four tools stand above Previous and the main button. |
| 600 points of width or more | One row |
| Text above 2.0 times, or too little width for four full labels | The main button stays in the dock. The other five follow the story as full-width rows. |

Six buttons of 56 points with gaps of 8 need a screen 404 points wide before their words need any more room, which is why most phones get two rows.

## Motion

| Moment | Seconds | With Reduce Motion |
| --- | --- | --- |
| Light arrives once, when an edition opens | 0.9 | 0.0 |
| Study notes unfold | 0.32 | 0.0 |
| The edition moves to another story | 0.42 | 0.0 |
| A control answers a press | 0.12 | 0.0 |

Nothing else moves.

## Icon and pictures

The icon is an open, folded sheet with three panes of light on each side. It says nothing about health to someone who glances at a shared device.

The drawing is in the `icon` part of the token file. Generated code writes the website's `favicon.svg` from it. The bitmap files are made once by hand: draw the SVG from `emitIconSvg` in a browser window of 1024 by 1024 pixels for each look, save it as PNG, and strip the metadata and the alpha channel. [`ios_resources_test.dart`](../packages/chairside_engine/test/ios/ios_resources_test.dart) then compares the size and the colors of each file with the drawing.

[`social-card.html`](assets/social-card.html) is the source of the link preview and of the banner on GitHub.

## Words

Every fixed string that a reader sees or hears. The source is [`app_copy.dart`](../packages/chairside_core/lib/src/design/app_copy.dart), and the Swift copy is generated from it. A word in braces is a blank that the app fills.

| Key | Words |
| --- | --- |
| `homeScreenName` | Chairside |
| `mastheadTitle` | Chairside |
| `mastheadPresenceLine` | Quiet company in the chair |
| `mastheadDisclaimer` | Automated cancer research news · Educational only, not medical advice |
| `mastheadSaved` | Saved stories |
| `storyPosition` | Story {current} of {total} |
| `railEnd` | End of today's edition |
| `railEndSaved` | End of saved stories |
| `railEndFiltered` | End of filtered stories |
| `whyItMatters` | Why it matters |
| `evidenceStep` | {label}, step {step} of {steps} |
| `saveOff` | Save for my oncologist |
| `saveOn` | Saved for my oncologist |
| `nodOff` | Leave a quiet nod |
| `nodOn` | Noted quietly |
| `listenOff` | Listen |
| `listenPause` | Pause listening |
| `listenResume` | Resume listening |
| `listenOn` | Stop listening |
| `layerTwoToggle` | Go deeper: study notes |
| `layerTwoOpen` | Open |
| `layerTwoClosed` | Closed |
| `howItWorks` | How it works |
| `whatsMissing` | What we still don't know |
| `glossaryHeading` | Words to know |
| `glossaryHint` | Shows what this word means |
| `sourceHeading` | Source |
| `sourceLink` | Read the original source |
| `sourceLinkHint` | Opens in your browser |
| `published` | Published {date} |
| `correctionLabel` | Correction |
| `auditStamp` | Drafted by {drafter}. Checked by {rules} automated checks, {auditors}. |
| `privateNoteLabel` | Question for my oncologist (up to 280 characters, private) |
| `questionCount` | {count} of {limit} characters |
| `textTrimmed` | Text past {limit} characters was trimmed. |
| `verificationFooter` | Checked against the original source · Not medical advice |
| `dockFilter` | Filter |
| `dockFilterCount` | Filter ({count}) |
| `dockComfort` | Comfort |
| `dockVisitPrep` | Visit prep |
| `dockVisitPrepCount` | Visit ({count}) |
| `dockVisitPrepRetractedOne` | Visit (1), retracted story to review |
| `dockVisitPrepRetractedMany` | Visit ({count}), retracted stories to review |
| `dockAbout` | About |
| `dockPrevious` | Previous |
| `dockNext` | Next story |
| `dockTop` | Back to top |
| `endCardHeadline` | You're all caught up for today. Rest easy. |
| `endCardSavedHeadline` | You've reached the end of your saved stories. |
| `endCardFilteredHeadline` | You've reached the end of your filtered stories. |
| `endCardReminder` | Bring any questions to your care team. |
| `loading` | Getting today's edition |
| `offlineCached` | You're offline. This is the latest edition you have. |
| `offlineEmpty` | You're offline, and no edition has been saved on this device yet. |
| `verifyFailed` | Today's edition couldn't be checked. Please try again later. |
| `staleOver36h` | Today's edition isn't ready yet. Here is the latest one. |
| `checking` | Checking for today's edition. |
| `retry` | Try again |
| `noStories` | There are no stories today. The next edition comes tomorrow. |
| `latestIsEmpty` | The latest edition has no stories. |
| `filterTitle` | Choose topics |
| `filterIntro` | You will see stories on the topics you choose. With none chosen, you see every story. Your choices stay on this device. |
| `filterAll` | All Cancer Advances |
| `filterSaved` | Saved |
| `filterClear` | Show every topic |
| `backToToday` | Back to today's edition |
| `filterBannerSavedOne` | Showing 1 saved story. |
| `filterBannerSaved` | Showing {count} saved stories. |
| `filterBannerTopicsOne` | Showing 1 story for {topics}. |
| `filterBannerTopics` | Showing {count} stories for {topics}. |
| `filterEmpty` | No story today matches your topics. |
| `filterCount` | {label} ({count}) |
| `filterCountAccessibleOne` | {label}, 1 story |
| `filterCountAccessibleMany` | {label}, {count} stories |
| `filterDoneZero` | Done (0 stories today) |
| `filterDoneSavedZero` | Done (0 saved stories) |
| `filterDoneOne` | Show 1 story |
| `filterDoneMany` | Show {count} stories |
| `comfortTitle` | Comfort |
| `comfortLook` | Look |
| `lookMatch` | Match this device |
| `lookDaylight` | Daylight |
| `lookEvening` | Evening |
| `comfortText` | Text size |
| `textStandard` | Standard |
| `textLarger` | Larger |
| `textLargest` | Largest |
| `comfortHand` | Thumb side |
| `handRight` | Right hand |
| `handLeft` | Left hand |
| `visitTitle` | Visit prep |
| `visitIntro` | Stories you saved and questions you wrote. Everything here stays on this device unless you share or print it. |
| `visitEmpty` | Nothing saved yet. Save a story to bring it to your next visit. |
| `visitNoteLabel` | Notes for this visit (up to 4,000 characters, private) |
| `visitShare` | Share |
| `visitPrint` | Print |
| `visitRemove` | Remove |
| `visitRemoveConfirmQuestion` | Remove this story and its question? |
| `visitRemoveConfirmPrior` | Remove this saved story? |
| `visitKeepSaved` | Keep saved |
| `visitConfirmRemove` | Remove story |
| `visitUndoNotice` | Removed from Visit prep |
| `visitUndo` | Undo |
| `visitReadStory` | Read story |
| `visitQuestionLabel` | Question for my oncologist (up to 280 characters, private): {headline} |
| `visitReadStoryLabel` | Read story: {headline} |
| `visitSourceLinkLabel` | Read the original source: {headline} |
| `visitRemoveStory` | Remove {headline} |
| `visitRemoved` | Removed from visit prep: {headline} |
| `visitRestored` | Restored to visit prep: {headline} |
| `visitSaved` | Saved {date} |
| `visitStories` | Saved stories |
| `visitQuestion` | My question |
| `visitNotes` | Notes for this visit |
| `visitMade` | Made with Chairside on {date} |
| `retractedSaved` | This story was retracted after its source changed. Do not rely on it; remove it when ready. |
| `retractedSavedNotice` | A story you saved for Visit prep was retracted. It will not be included when you share or print. |
| `reviewVisitPrep` | Review Visit prep |
| `visitRetractedExcluded` | Retracted stories are left out when you share or print. |
| `visitRetractedOnly` | Retracted stories are left out when you share or print. Add a visit note or save an active story to share or print. |
| `retractedQuestionLabel` | Saved question (not included when you share or print) |
| `aboutTitle` | About Chairside |
| `aboutWhat` | Chairside is a short daily edition of cancer research news for people in treatment and the people beside them. It holds six stories at most, and then it ends. |
| `aboutMethod` | Google Gemini drafts each story from public source text. Automated checks verify every number, unit, study outcome, and comparison against that source. Two independent AI models from other companies check the claims and the balance. A story is published only when every check passes. |
| `aboutPeople` | No person reads each story before it is published. A human editor handles corrections, retractions, and errors that readers report. |
| `aboutPrivacy` | What you save, write, and choose stays on this device. The app makes one request, for the daily edition, and it sends nothing about you. |
| `aboutReminder` | Chairside is educational and is not medical advice. Bring any questions to your care team. |
| `aboutMethodLink` | Read the full method |
| `aboutCorrectionsLink` | See corrections |
| `aboutPrivacyLink` | Read the privacy policy |
| `aboutReport` | Report an error by email |
| `sheetClose` | Done |
