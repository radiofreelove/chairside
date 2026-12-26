# Documentation

Every page about Chairside, sorted by the question it answers. The automated checks fail when a page is missing here.

Readers who want the short version will find it in the [wiki](../wiki/Home.md).

## Start here

| Page | Answers |
| --- | --- |
| [Overview](overview.md) | What is Chairside, who is it for, and what will it never do? |
| [Questions and answers](faq.md) | Why trust news that no person read first, and other hard questions |
| [Roadmap](roadmap.md) | What is done, what is missing, and what has to be true before each step |

## Check our claims

| Page | Answers |
| --- | --- |
| [Verify an edition](verify-an-edition.md) | How do I check a signature with OpenSSL and nothing from Chairside? |
| [Editorial rules](editorial-rules.md) | What do the 58 rules refuse, and what can they not see? |
| [How Chairside uses AI](ai-use.md) | Which models write and check, and what do their makers keep? |
| [Spending caps](spending-caps.md) | What stands between a bug and a bill? |
| [Privacy and security](privacy-and-security.md) | Why can we say that nothing is collected, and what could go wrong anyway? |
| [Costs](costs.md) | What does all of this cost, and who pays? |

## How it works

| Page | Answers |
| --- | --- |
| [Architecture](architecture.md) | Which parts are there, and where does trust end? |
| [Edition format](edition-format.md) | What is in the signed file, and what does a reader have to check? |
| [Autonomous pipeline](autonomous-pipeline.md) | What happens each day, from 12 sources to one edition? |
| [Human exceptions](human-exceptions.md) | When does a person decide, and how is a story corrected or withdrawn? |

## Product and design

| Page | Answers |
| --- | --- |
| [Design system](design-system.md) | Colors, type, sizes, words, and the numbers behind them |
| [Design token pipeline](design-token-pipeline.md) | How does one file of tokens become CSS, Dart, and Swift? |
| [Accessibility](accessibility.md) | What does the app do for tired eyes and unsteady hands, and how is it tested? |
| [Reader app](reader-app.md) | How does the app for iPhone and iPad work? |
| [Website](website.md) | How is a website without scripts built, tested, and published? |
| [App Store](app-store.md) | What does Apple ask, and what are the answers? |

## Running it

| Page | Answers |
| --- | --- |
| [Development](development.md) | How do I build, test, and change things? |
| [Operations](operations.md) | What has to be done when, and what helps in an emergency? |
| [Agent handoff](agent-handoff.md) | Who does what, and how does the next agent start? |
| [Accounts](setup/accounts.md) | Which accounts, keys, and settings are needed? |
| [Checklist for the account setup](setup/meta-muse-checklist.md) | Is every setting where it should be? |
| [Before something goes public](setup/going-public.md) | What has to be looked at before a release of any kind? |

## Decisions

Each record says what was decided, why, and what was turned down. A decision is changed by a new record. [The template](decisions/0000-template.md) shows the form.

| Record | Decision |
| --- | --- |
| [ADR-0001](decisions/0001-dart-pub-workspace.md) | One Dart workspace with one lockfile |
| [ADR-0002](decisions/0002-static-signed-edition.md) | One signed file for every reader |
| [ADR-0003](decisions/0003-native-swiftui-plus-flutter-harness.md) | A native app for readers, and a Flutter twin for testing on Linux |
| [ADR-0004](decisions/0004-cloudflare-free-edge-and-d1.md) | Website, database, and auditors on Cloudflare's free plan |
| [ADR-0005](decisions/0005-gemini-helium-with-cross-family-audit.md) | Gemini Helium writes, and models from other makers check |
| [ADR-0006](decisions/0006-modern-2027-design-system.md) | The design: window light on a folded page |
| [ADR-0007](decisions/0007-four-layer-spend-caps.md) | Four spending caps that work separately |
| [ADR-0008](decisions/0008-autonomous-consensus-publication.md) | Publishing alone, and only when everything agrees |
| [ADR-0009](decisions/0009-axios-vox-calm-brevity-format.md) | A short first layer, and an explanation for those who want it |
| [ADR-0010](decisions/0010-public-text-only-and-zero-storage.md) | Models see public text only, and nothing is stored on request |
| [ADR-0011](decisions/0011-jaspr-zero-js-static-site-and-direct-upload.md) | A website without scripts, published from Dart |
| [ADR-0012](decisions/0012-claude-to-antigravity-autonomous-handoff.md) | How one agent hands the project to the next |
| [ADR-0013](decisions/0013-where-the-build-differs-from-the-plan.md) | Where the first version differs from its plan, and why |
| [ADR-0014](decisions/0014-gemini-helium-thinking-and-output-limits.md) | Give Gemini Helium room to finish within the per-call cap |
| [ADR-0015](decisions/0015-targeted-ios-accessibility-audit-matrix.md) | Run Apple's accessibility audit at the form-factor and text-size boundaries |
| [ADR-0016](decisions/0016-adversarial-rule-hardening-and-medical-advice-rule.md) | Add a medical advice rule and harden editorial rule checks |
| [ADR-0017](decisions/0017-round3-intake-and-evidence-stage-hardening.md) | Harden intake, approval pathways, and trial stage gates after Round 3 |
| [ADR-0018](decisions/0018-daylight-lit-pane-contrast-and-validator-rule.md) | Recalibrate daylight lit panes and enforce non-text contrast |
| [ADR-0019](decisions/0019-ios-single-build-and-split-pr-matrix.md) | Build iOS test products once and split pull request simulators from main |
| [ADR-0020](decisions/0020-auditor-output-limits-and-rehearsal-rule-fixes.md) | Raise auditor output limits and fix shadow rehearsal rule gaps |
| [ADR-0021](decisions/0021-ios-ci-on-consolidated-prs-and-manual-runs.md) | Run macOS iOS checks on consolidated pull requests and manual runs only |

## Rules for these pages

- They follow the [house style](../CONTRIBUTING.md#writing): short sentences, plain words, and a date beside every outside fact.
- A change to a rule, a limit, a prompt, or a color changes its page in the same pull request.
- `dart run chairside_engine check` finds broken links, missing pages, and numbers that no longer match the code.
