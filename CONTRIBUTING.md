# Contributing

Thank you for helping. People read Chairside while they are in treatment, so a small mistake can hurt. That is why the rules here are strict and most of them are checked by code.

You do not have to write code to help. A [sentence that a rule got wrong](https://github.com/radiofreelove/chairside/issues/new?template=rule_gap.yml) or a [barrier in the app](https://github.com/radiofreelove/chairside/issues/new?template=accessibility_barrier.yml) is worth a lot. Please leave out anything about your own health.

## Before you start

1. Read [`AGENTS.md`](AGENTS.md). Its rules hold for people as well.
2. Find your topic in the [documentation](docs/README.md).
3. Set up the project with [Development](docs/development.md#get-started). You need no key.
4. For anything larger than a fix, open an issue first, so that nobody works for nothing.

## What a change needs

| Change | Needs |
| --- | --- |
| Editorial rule | A sentence that passes and a sentence that fails, and both pages about rules |
| Bug fix | A test that fails before the fix |
| How the system is built | A new record in [`docs/decisions/`](docs/decisions), from the [template](docs/decisions/0000-template.md) |
| Color, size, or word in the app | An edit in the source of the [tokens](docs/design-token-pipeline.md) or of `AppCopy`, then `codegen` |
| Screen | The size tests and new pictures of the [twin](apps/chairside_flutter/README.md) |
| Prompt | A new version of the file in [`prompts/`](prompts). A prompt that has been used stays as it is. |
| Wiki | A pull request that changes [`wiki/`](wiki). Edits on GitHub's wiki page are overwritten. |
| Fact from outside | Its source and the day you checked it, or the word "(unverified)" |

Then run the commands under [Before you push](docs/development.md#before-you-push) (or enable `.githooks/` once per clone with `git config core.hooksPath .githooks`) and fill in the pull request form.

## Writing

This is the house style for documents, the website, the app, comments in code, and stories. `dart run chairside_engine check house_style_docs` finds most slips.

- Short, plain sentences that mean what they say. Someone does something, so name them.
- Headings in sentence case.
- Straight quotes. No long dashes: use a comma, a colon, or a new sentence.
- No exclamation marks and no emoji.
- Everyday words. If you need a technical word, explain it where it first stands.
- "People with cancer", never "victims", "sufferers", or "fighters". Nobody wins or loses against an illness.
- Numbers with their unit and their group: "81 of 100 people", not "a clear improvement".
- Say what is not known, and say it early.
- No leftovers such as unfinished markers. What is missing goes into an issue.

## Commits

One commit does one thing. The first line says what it does, in sentence case and without a period, for example "Refuse a survival claim that rests on a subgroup". A blank line and the reason follow when the reason is not obvious.

Never commit a key, an abstract, a draft of a story, or anything about a reader.

## What we will not accept

- Analytics, ads, crash reporters, experiments, remote settings, or push notifications
- Firebase, or any other kit from Google in the app or on the website
- Packages from other people in the Swift app
- An app for Android or for computers
- A Gemini key in an address, or a Gemini call without `"store": false`
- A higher spending cap without a decision record and the owner's yes
- Keys, drafts, or abstracts in the repository
- Fonts, scripts, or pictures that a page loads from another server
- Medical advice, doses, or suggestions about treatment
- Hype: cure, miracle, breakthrough, and the rest of the [list](docs/editorial-rules.md#language-and-house-style)
- A way around a gate, a rule, or a test

## License

What you contribute falls under the [MIT License](LICENSE). Say so if a part comes from somewhere else, and add it to the [notices](THIRD_PARTY_NOTICES.md).
