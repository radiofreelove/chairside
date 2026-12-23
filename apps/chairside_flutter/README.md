# Chairside design twin

This is a Flutter copy of the Chairside iOS app. It exists so that the design can be seen and tested on Linux, without a Mac. **It is a test harness for design and accessibility. It is never shipped to a store**, and it has no Android or Play Store setup on purpose.

The app that people install is the native SwiftUI app in [`ios/`](../../ios). Both apps follow [ADR-0006](../../docs/decisions/0006-modern-2027-design-system.md) and take their colors, sizes, type, words, and icons from the same generated files. The twin runs the reader logic of `chairside_core` directly. The iOS app has a Swift copy of that logic, and both are held to the files in [`test_vectors/`](../../test_vectors).

## Run the tests

Run them in this folder, not at the root of the repository.

```sh
cd apps/chairside_flutter
flutter test
```

| Test | What it proves |
| --- | --- |
| `fit_test.dart` | On 7 screens, from an iPhone SE upright and on its side to a folding phone and a 13-inch iPad, and at 7 text sizes up to 3.1 times, nothing is cut off, no word of a heading or a button is broken, every control is at least 52 points high (56 in the dock), and controls are at least 8 points apart. |
| `looks_test.dart` | On the same 7 screens, in all 4 palettes, with and without Reduce Motion and Reduce Transparency, everything fits, text has a contrast of at least 6 to 1 (7 to 1 in the high contrast palettes), every control has a label, and nothing moves when motion is reduced. |
| `semantics_test.dart` | A screen reader hears each page in order, with headings, roles, and states, and a keyboard reaches everything. |
| `pictures_test.dart` | Every screen still looks like its picture in `test/pictures/`. |
| the others | The dock, the masthead, the stories, the sheets, and the notices do what ADR-0006 says. |

When a design change is meant to change the pictures, make new ones and look at each of them before you commit:

```sh
flutter test --update-goldens test/pictures_test.dart
```

## Open it in a window

The repository keeps no platform folders. On a Linux computer with [the tools for desktop apps](https://docs.flutter.dev/platform-integration/linux/setup), make one for yourself, which Git ignores, and remove the starter files that come with it.

```sh
flutter create --platforms=linux .
rm .gitignore .metadata analysis_options.yaml test/widget_test.dart
flutter run -d linux
```

It opens the six sample stories, signed with a public test key that no real app trusts. The twin has no share sheet, print sheet, or voice: shared text goes to the clipboard, and the rest is written to the log.
