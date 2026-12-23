# Contract for building version 1.0

@AGENTS.md

[AGENTS.md](AGENTS.md) holds the rules that always apply. This page adds what matters while Claude builds the first version from the owner's plan. When version 1.0 is out, the upkeep passes to Google Antigravity, and this page can shrink to a pointer.

## Eight constraints

1. **From scratch.** Nothing is copied from, compared with, or built on an earlier Chairside repository.
2. **One Dart workspace** for core, engine, website, and twin, and a thin native Swift app beside it.
3. **Gemini Helium writes, within four caps.** Other companies' models check.
4. **No server and no editor's desk.** State lives in one free database.
5. **Nothing new to pay each month.**
6. **A new design** that keeps the soul: a short edition, a resting page, two layers, visit prep, a quiet nod.
7. **Publishing alone, and only when everything agrees.** People handle the exceptions.
8. **Documents from the first day,** checked by code.

## Design brief

The design is decided and written down in [ADR-0006](docs/decisions/0006-modern-2027-design-system.md): window light on a folded page. Do not start over, and do not ask the owner to choose again.

What never comes back:

- the old brown and beige look, and the old colors of the website
- an empty top quarter of the screen
- a flat bar with five boxes from edge to edge

What stays: the dock is level, floats, and has all six buttons: Filter, Comfort, Visit prep, About, Previous, and Next story.

## Spending

- Read [Spending caps](docs/spending-caps.md) before you touch anything under `packages/chairside_engine/lib/src/ai/`.
- Tests never call a model. A live call happens only in a workflow or with the owner's yes.
- `smoke` is the smallest live test. It costs less than half a cent and works five times a day.

## Generated files

After a change to `config/design_tokens.json`, `config/edition_keys.json`, the words in `AppCopy`, the format, or a shared test file, run:

```sh
dart run chairside_engine codegen
```

Commit the result together with its cause. CI compares every byte.

## Gates

| Phase | Done when |
| --- | --- |
| 0 | CI is green, both public keys are in place, and `smoke` reaches every service |
| 1 | Every rule has a passing and a failing test, and every palette meets its floors |
| 2 | The live website matches the build byte by byte |
| 3 | A rehearsal on the real services goes through every stage |
| 4 | The [review of 30 stories](docs/roadmap.md#the-gate-of-phase-4) is passed and signed |
| 5 | All audits pass on simulators, and the owner has walked through the app on real devices |
| 6 | Apple approves version 1.0 |
| 7 | [Agent handoff](docs/agent-handoff.md) has been tried once |

## Where to stop and ask

Go on without asking, except here:

- before new signing keys are made, so that the owner can keep a backup
- before the first deployment of the website
- before `AUTOPUBLISH_ENABLED` becomes `true`
- before anything goes to Apple

Everything else is yours to decide. Write decisions down, and say honestly what has not been tested.

## Before you push

The commands are in [AGENTS.md](AGENTS.md#before-you-push). Push only to your own branch. Open a pull request when the owner asks for one.
