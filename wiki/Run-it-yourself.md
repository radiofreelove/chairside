# Run it yourself

You can try the rules, the website, and the screens of the app on your own computer. You need no key and no account, and nothing here costs money.

## Get it

Install [Flutter 3.50.4](https://docs.flutter.dev/get-started), which brings Dart. Then:

```sh
git clone https://github.com/radiofreelove/chairside.git
cd chairside
flutter pub get
```

## Try the rules

This checks a handful of sentences against an invented study and says why each one passes or fails:

```sh
dart run chairside_engine check-sentence --example
```

Now your own sentence, with the text it is based on:

```sh
dart run chairside_engine check-sentence \
  --sentence "After 3 years, 84% of people were free of cancer." \
  --source-text "Disease-free survival at 3 years was 81% with the drug and 74% with placebo."
```

Did a rule get a sentence wrong? That is worth more to us than praise. Please [send it](https://github.com/radiofreelove/chairside/issues/new?template=rule_gap.yml).

## Look at the website

```sh
dart run chairside_site
python3 -m http.server --directory build/site 8080
```

Then open `http://localhost:8080`. The website contains a small model of the app that you can use, without a single script.

## Look at the app

The real app needs a Mac with Xcode 26. Its [test twin](../apps/chairside_flutter/README.md) shows the same screens on Linux:

```sh
cd apps/chairside_flutter
flutter test
```

The pictures of all screens are in [`test/pictures`](../apps/chairside_flutter/test/pictures). The guide of the twin says how to open it in a window.

## Run your own edition

For that you need your own keys, your own accounts, your own domain, and another name. The code is under the [MIT License](../LICENSE). [Development](../docs/development.md) is the place to start. Please keep the rules that protect readers.
