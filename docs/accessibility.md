# Accessibility

Treatment can take away focus, steady hands, and a clear view. So accessibility is part of what Chairside is for. A confirmed barrier blocks the next release.

The page for readers is [readchairside.com/accessibility](https://readchairside.com/accessibility). [Design system](design-system.md) has every number.

## What the app does

| Need | What the app does |
| --- | --- |
| Low vision | Text grows up to 3.1 times. Main text has a contrast of at least 7 to 1. The two high contrast palettes follow **Increase Contrast**. |
| Sensitivity to light, migraines | No pure white and no pure black, low-glare evening colors, a limit on blue, nothing that flashes |
| Color blindness | Color never carries a meaning alone. Words stand beside every shape. |
| Shaking hands, one hand, a cannula in the other | No swipes, long presses, or two-finger gestures. Dock buttons are at least 56 by 56 points, main buttons 52 high, and there are always 8 points between two buttons. The main button can sit under either thumb. |
| Fatigue, trouble concentrating | One story on a page, one sentence first, a reading grade of 9 at most, and an end |
| VoiceOver | Headings, labels, values, and a reading order that follows the page. Progress and evidence are spoken in words. |
| Listening instead of reading | A story can be read aloud with the voices on the device. That voice stays silent while VoiceOver runs. |
| Voice Control and Switch Control | Every control has a visible name, and that is the name it answers to |
| Motion sickness | With **Reduce Motion**, nothing moves at all |
| Trouble with layered surfaces | With **Reduce Transparency**, the dock is solid |

## How it is tested

| Where | What |
| --- | --- |
| [Token checks](../packages/chairside_core/test/design_test.dart) | Contrast, blue ceiling, target sizes, and text scale in every palette |
| [Design twin](../apps/chairside_flutter/README.md) on Linux | Every screen on 7 screen sizes and at 7 text sizes, a folding phone and a small phone on its side among them: nothing cut off, no broken words, targets large enough. Labels, order, and states for screen readers. Every page can be reached with a keyboard. |
| [iOS app](../ios/Chairside/Tests/AccessibilityAuditTests.swift) on simulators | Apple's `performAccessibilityAudit()` on 11 screens: by day at 5 text sizes, in the evening look at the usual and the largest of them, and at those two again with less motion and more contrast. Nothing leaves the window, and every button measures 48 points or more. |
| [Inside the iOS app](../ios/Chairside/Tests/ReadingOrderTests.swift) | The order in which VoiceOver reads a page and a sheet, at the usual and the largest text size. Whether a finger that explores the screen finds each button at its full size. Whether the study notes say that they are open or closed. Whether the words in an open sheet grow when the reader changes the text size of the device. Whether an open page follows the device [from day to evening](../ios/Chairside/Tests/LookTests.swift). |
| [Website](../apps/chairside_site/test/site_test.dart) | Headings, landmarks, labels, links, and contrast on every page, without scripts |
| Every pull request | All of the above. iOS runs when the app or the shared files change. |

Tests in the app also use it only with buttons, from the first story to the end and back.

### When Apple's audit is wrong

The audit guesses in some cases. Every complaint fails the test, unless one of these three reasons speaks against it. The log names each one that was let pass.

| Complaint | It does not count when | Why |
| --- | --- | --- |
| The contrast of some words is too low | The pixels of the same screen show 4.5 to 1 or more | The audit estimates the colors and often misses with small words. [`MeasuredContrast.swift`](../ios/Chairside/Tests/MeasuredContrast.swift) looks at the picture. The higher floors of the design are checked in the core and in the twin. |
| Text does not grow | The same words are at least 1.25 times as high at the largest text size as at the standard one | On a slow machine the audit complains about words that do grow. It also complains about headlines, which stop at 56 points so that their words stay whole. The test then starts the app at both text sizes and measures every screen. The largest size of all is not asked, because nothing grows any further there. |
| Something may be out of reach | A sheet is open, and the audit cannot name the thing | The page behind a sheet is out of reach until the sheet is closed. |

## What software cannot tell

Automated checks find a part of all barriers. These things need a person, and none of them has happened yet:

- [ ] A walk through the app on a real iPhone with VoiceOver, with the screen curtain on
- [ ] The same with Voice Control, and with Switch Control
- [ ] The largest text size on the smallest supported iPhone, held in one hand
- [ ] The evening colors in a dark room
- [ ] An iPad in landscape, with a keyboard
- [ ] Testing by people who use these tools every day

The App Store shows accessibility labels that a developer claims ([Apple's overview](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels), checked 2026-12-23). Chairside claims one only after its automated tests and the walk on a real device have passed. The candidates are in [`app_store_listing.json`](../config/app_store_listing.json).

## Report a barrier

Use [this form](https://github.com/radiofreelove/chairside/issues/new?template=accessibility_barrier.yml) or write to `editorial@readchairside.com`. Say what you wanted to do and what got in the way. You do not have to say why you use a setting.
