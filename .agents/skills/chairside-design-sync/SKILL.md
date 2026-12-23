---
name: chairside-design-sync
description: Use when a color, text size, space, target, motion time, icon, word, or screen of Chairside changes in the website, the Flutter design twin, or the SwiftUI app, and when codegen --check, design_test.dart, the pictures of the twin, or performAccessibilityAudit() fails.
---

# Changing the design

The same design exists three times: on the website, in the twin, and in the iOS app. **A fact is typed once, and a program copies it.** Whatever no program can copy, you change in the twin and in the app, in the same pull request.

[ADR-0006](../../../docs/decisions/0006-modern-2027-design-system.md) says what the design is and why. Read it before you change how something looks. The owner has chosen this design. Do not start a new one.

## Where a thing lives

| What changes | Edit | Copied by `codegen` |
| --- | --- | --- |
| Color, type, space, target, motion, icon | [`design_tokens.json`](../../../config/design_tokens.json) | Yes |
| A word in the app | [`app_copy.dart`](../../../packages/chairside_core/lib/src/design/app_copy.dart) | Yes |
| A limit, a topic, an evidence label | [`chairside_core`](../../../packages/chairside_core/lib) | Yes |
| Layout or behavior of a screen | [`lib/ui/`](../../../apps/chairside_flutter/lib/ui) in the twin **and** [`Views/`](../../../ios/Chairside/Views) in the app | No |
| A page of the website | [`lib/`](../../../apps/chairside_site/lib) and [`site.css`](../../../apps/chairside_site/web/styles/site.css) | No |

Never edit a file that begins with a note that it is generated.

## Steps

1. **Edit the source** from the table.

2. **Copy it.** This stops when a contrast, a target, or a surface breaks a floor, and it says which one:

   ```sh
   dart run chairside_engine codegen
   dart test packages/chairside_core/test/design_test.dart
   ```

   A floor stays where it is. Choose another color.

3. **Test every size in the twin.** These run on 7 screens and at 7 text sizes:

   ```sh
   cd apps/chairside_flutter
   flutter test test/fit_test.dart test/looks_test.dart test/semantics_test.dart
   ```

4. **Look at the pictures.** Make new ones, list what changed, and open every one of them:

   ```sh
   flutter test --update-goldens test/pictures_test.dart
   git status --short test/pictures
   cd ../..
   ```

   A picture that changed and should not have is a bug, not something to accept.

5. **Build the website and look at it**, narrow and wide, light and dark:

   ```sh
   dart run chairside_site
   dart test apps/chairside_site
   python3 -m http.server --directory build/site 8080
   ```

6. **Update the tables** in [Design system](../../../docs/design-system.md). The check names every row that is old:

   ```sh
   dart run chairside_engine check config_and_doc_parity design_token_and_swift_codegen_parity
   ```

   Write a decision record if the change is more than a small correction, and a line in the [changelog](../../../CHANGELOG.md).

7. **Let GitHub test the iOS app.** Push, then read the run of [`ios-ci-release.yml`](../../../.github/workflows/ios-ci-release.yml). It goes through every screen on two iPhones, a small iPhone, and an iPad, and runs Apple's `performAccessibilityAudit()`. Each run keeps pictures. Compare them with those of the twin.

   The audit writes each complaint into the log, on a line that begins with `COMPLAINT`. Fix the screen. Do not switch off a part of the audit to make it quiet.

## What must stay true

- The dock is level and floats. It has all six buttons: Filter, Comfort, Visit prep, About, Previous, and Next story.
- Nothing is cut off at 320 by 568 points with text at 3.1 times its size.
- Shapes and colors never carry a meaning without words.
- With Reduce Motion nothing moves, and with Reduce Transparency the dock is solid.
- The older looks do not come back. The tests know their colors.

## Common mistakes

| Mistake | Instead |
| --- | --- |
| Typing a color into CSS, Dart, or Swift | Put it into the tokens and use its name |
| Changing the app and forgetting the twin, or the other way round | One pull request changes both |
| Making new pictures without opening them | The pictures only help if someone looks |
| Lowering a floor because a color is so nice | The floors protect people with tired eyes. They are not up for debate. |
| Testing only at the standard text size | Most trouble starts above 2 times |
