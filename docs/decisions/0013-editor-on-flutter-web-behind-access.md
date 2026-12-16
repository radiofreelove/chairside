# 0013: The Editor is a Flutter web app on its own Worker, behind Cloudflare Access

- Status: accepted
- Date: 2026-12-16

## Context

The owner reviews every story in the Editor (see [editor-desk.md](../editor-desk.md)). It must show exactly the rule results the publish job will find, run on a laptop browser, cost nothing to host, and be unreachable to anyone else. The rules are Dart (`chairside_rules`), and the desk is Supabase Postgres with row-level security that already requires an editor with a second factor.

Flutter 3.50 moved the Material library out of the framework into the `material_ui` package, and Flutter's web engine needs WebAssembly.

## Decision

- Build the Editor as a Flutter web app (`apps/editor`) that imports `chairside_rules` and runs `assessStory`, the same function the pipeline and the publish job run, compiled to JavaScript. CI runs the rules' tests in Chrome as well as on the Dart VM.
- Use `material_ui` widgets with the Warm Paper palette and the bundled fonts (the `chairside_fonts` package). It is a desktop tool for one person, so Material's dense controls suit it better than the reader app's Cupertino look.
- Talk to the desk with the plain `supabase` client (no Flutter plugins), using the publishable key and the editor's own session. Keep the session in the tab's `sessionStorage`.
- Serve the build from a static-assets Worker, `chairside-editor`, with a strict security policy (`edge/editor/_headers`): scripts only from the Editor itself plus `'wasm-unsafe-eval'`, connections only to the desk's Supabase project.
- Put Cloudflare Access (email one-time code, owner only) in front of `desk.readchairside.com`, and attach that hostname to the Worker only after the Access application exists. Inside, Supabase Auth asks again: an email code and an authenticator code. ([Decision 0014](0014-desk-sign-in-link.md) replaced the email code with Supabase's standard email sign-in link.)

## Consequences

- A draft that passes in the Editor passes the publish job's rules, because both run the same code on the same source text. The publish job still runs every rule again before signing, so the Editor's results are never trusted on their own.
- Two independent sign-ins stand between the internet and the desk, and the database checks the second on every request.
- The build is about 42 MB, mostly the web engine. One person loads it, so this costs nothing that matters.
- `'wasm-unsafe-eval'` must stay in the policy, and the build must use `--csp` so no code needs `eval`. The deploy workflow and a test check both.
- `material_ui` and `supabase` become dependencies to keep current; `repo_check` keeps the Gemini client out of the Editor.

## Alternatives considered

- Supabase Studio as the review tool: no live rules, no side-by-side source, and it would need a broader role.
- A server-rendered web app: needs a server to run and patch, and the rules would have to be ported or called remotely.
- Cloudflare Pages: works, but the website and the edition are already static-assets Workers, and Pages adds a `pages.dev` address.
- `supabase_flutter`: adds plugins and storage the web app does not need.
