# The Editor

The Editor is Chairside's private review desk: a Flutter web app where the
owner reads each draft beside its source, edits it with every editorial
rule running as they type, decides on it, and builds each day's edition.
Readers never see it.

It runs at `desk.readchairside.com`, behind two separate sign-ins:

1. **Cloudflare Access** asks for a one-time code sent to the owner's
   email before the browser receives any of the Editor's files.
2. **The desk's own sign-in** (Supabase Auth) sends a sign-in link by
   email, then asks for a code from an authenticator app (TOTP). Only a session with
   both (assurance level `aal2`) whose user is on the desk's editor list
   can read or change anything. The database checks this on every request;
   the Editor's screens are a convenience on top of that check, not the
   check itself.

How the desk works as a whole (statuses, the publish job, corrections and
retractions) is in [docs/editor-desk.md](../../docs/editor-desk.md). This
page is about the app.

## What it does

| Screen | What it is for |
| --- | --- |
| Queue | Drafts waiting for review or held, newest first, with filters for supportive care, fact check flags and drafts that pass the gate. |
| Review | The source on the left and the draft on the right. Every field shows its word and sentence count, the rule findings in it, and chips for each number, endpoint and comparison; a chip highlights the same thing in the source. Approve, hold, reject, reopen, ask for a new draft, rate the model's draft, correct or retract a published story. |
| Edition | The approved stories for a date in the order assembly gives, which the editor can change; the six-story limit and supportive-care reservation checked live; queuing for the publish job; recent editions. |
| Published | Published and archived stories, with those the retraction sweep flagged first. |
| Health | The last pipeline runs, each source's last success, and this month's estimated Gemini spend against the lines in `config/gemini_models.json`. |

The rules are the same Dart code the pipeline and the publish job run
(`packages/chairside_rules`), compiled to JavaScript. `assessStory` gives
the same findings and scores in the browser as on the server, against the
same source text, so a draft that passes here passes the publish job's
check too. The desk stores the Editor's check results with each edit, and
the publish job checks every story again before it signs an edition.

## How it is built

- `lib/main.dart` reads the build settings, then starts sign-in.
- `lib/src/auth/`: the sign-in steps (`auth.dart`), the Supabase Auth
  calls (`supabase_auth.dart`) and where the session is kept
  (`session_store*.dart`).
- `lib/src/desk/`: the desk's rows as Dart types (`models.dart`), the
  actions the desk allows (`desk.dart`) and the REST calls
  (`supabase_desk.dart`).
- `lib/src/review/`: the live check, the source pane, the field editors
  and the highlights.
- `lib/src/screens/`: one file per screen.
- `lib/src/ui/`: the theme, dialogs, formatting and loading helpers.
- `web/index.html`: the page that loads Flutter. It has no inline script.
- `tool/check_build.sh` and `tool/check_access.sh`: checks the deploy
  workflow runs on the build and on the live address.

Choices worth knowing before changing anything:

- **Material widgets from `material_ui`.** Flutter 3.50 moved the Material
  library out of the framework; the Editor imports
  `package:material_ui/material_ui.dart`. It is a desktop tool for one
  person, so it uses Material rather than the reader app's Cupertino look,
  with the Warm Paper palette and the bundled fonts.
- **Fonts from the `chairside_fonts` package** (`assets/fonts`), named
  `packages/chairside_fonts/<family>`. Source Serif 4 is the fallback for
  characters Atkinson Hyperlegible lacks, so the web engine never fetches a
  font from Google.
- **`supabase`, not `supabase_flutter`.** The plain client is enough for a
  web app and has no plugins. Sign-in uses Supabase's standard email
  sign-in link with the implicit flow: the link returns to the Editor with
  the session in the address fragment, which `opening_address.dart` reads
  once and clears before the app starts. The PKCE flow would need its code
  verifier kept in `localStorage` between tabs. See
  `docs/decisions/0014-desk-sign-in-link.md`.
- **The session lives in the tab's `sessionStorage`**, not
  `localStorage`: closing the tab forgets it, so the next visit signs in
  again with a new link and the authenticator code.
- **`updated_at` is kept as the exact string the desk sent** (`RowVersion`).
  Every change sends it back, and the desk refuses the change if the row
  moved on. A browser `DateTime` drops microseconds, which would make every
  change look stale.

## Building settings

Two values are built into the Editor with `--dart-define`. Neither is
secret: the publishable key only lets a browser ask Supabase Auth for a
session, and every table refuses requests without an editor's `aal2`
session. They stay out of the repository so a copy of the code never points
at Chairside's desk by accident.

| Name | Value |
| --- | --- |
| `SUPABASE_URL` | The desk project's address, `https://<project>.supabase.co`. |
| `SUPABASE_PUBLISHABLE_KEY` | The desk project's publishable key, `sb_publishable_...`. Never a secret key. |

A build without them, or with a key that is not a publishable key, shows a
page saying what is missing instead of the sign-in screen.

## Running it locally

```bash
export PATH=/path/to/flutter/bin:$PATH
dart pub get
cd apps/editor
flutter test
flutter run -d chrome \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

Against a local desk (`supabase start` with this repository's migrations),
use the local API address and its publishable key instead. Sign-in links
return to the local origin the Editor was opened at (`opening_address.dart`), so allow that origin in the local Supabase Auth redirect configuration.

The tests use a desk and a sign-in backend in memory
(`test/support/fakes.dart`) and invented drafts
(`test/support/fixtures.dart`); they never reach a network. Some tests read
the migrations, `config/gemini_models.json`, the publish workflow and
`edge/editor/_headers` to check that the Editor agrees with them.

## Building and deploying

The **Editor deploy** workflow (`.github/workflows/editor-deploy.yml`) does
this by hand from the Actions tab. It:

1. stops unless the deploy token and the two repository variables
   (`EDITOR_SUPABASE_URL`, `EDITOR_SUPABASE_PUBLISHABLE_KEY`) are set and
   well formed, and unless `edge/editor/_headers` allows exactly that desk;
2. runs `flutter test`;
3. builds with
   `flutter build web --release --no-web-resources-cdn --csp --no-source-maps --web-content-hash`,
   so every engine file is served from the Editor's own address, no code
   needs `eval`, and file names change with their contents;
4. copies `edge/editor/_headers` into the build and runs
   `tool/check_build.sh`;
5. deploys the build as the static Worker `chairside-editor`
   (`edge/editor/wrangler.jsonc`);
6. runs `tool/check_access.sh` to confirm that `desk.readchairside.com`
   answers only with Cloudflare Access's sign-in.

The Worker has no `workers.dev` address and no route. Its only address is
the custom domain `desk.readchairside.com`, attached once, after a
Cloudflare Access application protected the hostname; see
[docs/setup/accounts.md](../../docs/setup/accounts.md).

## Security policy

`edge/editor/_headers` sets the Editor's response headers. The
Content-Security-Policy allows scripts only from the Editor's own address
plus `'wasm-unsafe-eval'` (the web engine is WebAssembly), network requests
only to the Editor and the desk's Supabase project, and no frames, forms,
plugins or third-party fonts. `test/build_policy_test.dart` and
`tool/check_build.sh` both check it. The page is marked `noindex` and sends
no referrer.
