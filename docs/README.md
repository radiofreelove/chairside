# Chairside documentation

This is the index of everything written about Chairside. Every page under `docs/` is linked here; CI fails if one is not.

## Start here

- [Product overview](overview.md): who Chairside is for, what it does, and what it will never do.
- [Architecture](architecture.md): the components, how data moves between them, and the repository layout.
- [Roadmap](roadmap.md): the eight phases, their gates and current status.

## Product and design

- [Design system](design-system.md): palettes, typography, spacing, layout tokens and copy.
- [Reader app](reader-app.md): the iPhone and iPad app, its screens, storage and offline behavior.
- [Website](website.md): readchairside.com, its pages, headers and hosting.
- [Accessibility](accessibility.md): contrast, Dynamic Type, VoiceOver, motion and target sizes, and how each is tested.

## Editorial system

- [Editorial pipeline](editorial-pipeline.md): the nightly steps from public sources to drafts in the desk.
- [Editorial rules](editorial-rules.md): every clinical and editorial rule the code enforces.
- [Edition format](edition-format.md): the signed edition file the app reads.
- [The Editor](editor-desk.md): the private review desk, the publish job and the weekly retraction sweep.
- [Gemini and the budget](gemini-and-budget.md): model roles, prices, the spend guard and the Ultra plan.

## Trust and release

- [Privacy and security](privacy-and-security.md): the privacy model, trust boundaries and threat model.
- [App Store](app-store.md): review readiness, the privacy label, age rating and listing.

## Running it

- [Development](development.md): toolchain, commands, workspace layout and CI.
- [Operations](operations.md): schedules, routine maintenance and incident playbooks.
- [Owner setup checklist](setup/accounts.md): the accounts, keys and settings only the owner can create.

## Decisions

Architecture decision records explain why things are the way they are. Add a new one with the [template](decisions/0000-template.md).

| Number | Decision |
| --- | --- |
| [0001](decisions/0001-dart-pub-workspace.md) | One Dart pub workspace for everything |
| [0002](decisions/0002-static-signed-edition.md) | The app reads a static, signed edition file |
| [0003](decisions/0003-jaspr-static-site.md) | The website is static Jaspr with zero JavaScript |
| [0004](decisions/0004-supabase-editorial-desk.md) | Supabase Postgres holds the editorial desk |
| [0005](decisions/0005-gemini-with-spend-guard.md) | Gemini through an in-repo client with a spend guard |
| [0006](decisions/0006-iphone-and-ipad-us-only.md) | iPhone and iPad, United States only |
| [0007](decisions/0007-cupertino-ui-package.md) | The app uses the `cupertino_ui` package |
| [0008](decisions/0008-public-text-only-to-ai.md) | Only public text reaches a model |
| [0009](decisions/0009-ci-on-github-actions.md) | CI on GitHub Actions, iOS builds on macOS runners |
| [0010](decisions/0010-workers-static-assets-hosting.md) | Host the website as a Cloudflare Worker with static assets only |
| [0011](decisions/0011-signature-check-in-dart.md) | Check the edition signature in Dart, shared by the app and the publish job |
| [0012](decisions/0012-edition-on-its-own-worker.md) | Serve the edition from its own Worker on a route |
| [0013](decisions/0013-editor-on-flutter-web-behind-access.md) | The Editor is a Flutter web app on its own Worker, behind Cloudflare Access |
| [0014](decisions/0014-desk-sign-in-link.md) | The desk signs in with Supabase's standard email link, then TOTP |

## Conventions for these pages

- Write plainly, in sentence case, with straight quotes and no en or em dashes.
- Say when something is planned rather than built, and which phase builds it.
- Mark facts taken from search summaries or secondary sources as unverified until checked against the primary source, and record the date checked.
