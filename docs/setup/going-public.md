# Going public

The steps to make this repository public safely, in order. Changing visibility is the owner's decision (see [AGENTS.md](../../AGENTS.md)); a maintainer can prepare everything else and do the steps marked "maintainer, with your yes". The checks below were run on 16 December 2026 (UTC).

## What becomes visible

GitHub's documentation (docs.github.com, opened 16 December 2026) says that when a private repository is made public, its code, history, issues and pull requests become visible, "Actions history and logs will be visible to everyone", and "The repository will automatically gain access to GitHub Advanced Security features". Secrets and variables stay private, and GitHub masks secret values in logs.

## Already checked

- [x] **Secrets in history.** Every commit on every branch was searched for Google API keys, Supabase secret keys, private key blocks, GitHub tokens and JSON Web Tokens. The only matches were the repository checks' own patterns, a test's fake values and documentation telling people never to use a secret key. The repository check (`tools/repo_check`) blocks these patterns in CI.
- [x] **What the logs show.** The nightly pipeline logs counts, source names and health, never story text. The publish job's failure lines keep only story IDs, with no headlines or quoted excerpts, because an approved story is not public until it is published (`forPublicLog` in `tools/pipeline`); the full reasons stay in the desk.
- [x] **Identifiers that will be public.** The Cloudflare account ID is in the Worker configs (`edge/*/wrangler.jsonc`), and the desk's Supabase project URL is in the Editor's security headers (`edge/editor/_headers`) and the setup checklist. Neither is a credential, and both are needed in those files: the desk refuses sign-ups, its tables deny anonymous access, and every desk write needs an editor account with a second factor. The pooler host in `docs/setup/accounts.md` names only a region.
- [x] **Pull request #1.** Its branch holds only commits that are also on `main`.

## Decide first: commits from before the history rewrite

Main's history was rewritten on 16 December 2026 to remove a personal email address. GitHub's guide to removing sensitive data says that afterwards "commits are still reachable to users who know the commit SHA", and that GitHub Support "won't remove non-sensitive data". On 16 December 2026 one such commit, which still carries the personal address as its author, was linked from two places a visitor can reach once the repository is public:

- pull request #1's page, through its old merge commit, and
- two Actions runs from 15 December 2026: CI run 49554886974 and Website deploy run 49554976034.

Choose one (owner):

| Option | What it takes | What it leaves |
| --- | --- | --- |
| **A. Publish a fresh repository** (recommended) | Create a new public repository and push `main` alone. Recreate the secrets, variables and the `production` environment there. The edition signing key has no other copy, so make a new one and trust it in the code (free before the app ships); give the pipeline and publisher logins new passwords the same way they were made; add the Gemini and Cloudflare secrets from your own copies or new ones. Keep this repository private or delete it after. | Nothing from before the rewrite. Links in the docs to old Actions runs stop working; the roadmap keeps their numbers as a record. |
| **B. Publish this repository after cleanup** | Delete the two Actions runs (maintainer, with your yes), then ask GitHub Support to remove pull request #1 or its old merge commit. Support may decline, since an email address may not count as sensitive data for them (unverified). | The old commit stays reachable by anyone who has its SHA until Support acts. |
| **C. Publish this repository as it is** | Nothing. | The personal address stays visible to anyone who follows those links. |

## Before switching visibility

- [ ] **Email privacy (owner).** In GitHub, Settings, Emails: turn on "Keep my email addresses private" and "Block command line pushes that expose my email", so no future commit carries a personal address.
- [ ] **Repository details (owner).** On the repository's front page, the gear beside About. A maintainer could not set these: the session's GitHub access refuses repository settings. Use exactly:
  - Description: `A calm daily edition of cancer research news for the infusion chair. Six plain-language stories at most, every number checked against its source by code, every story approved by a person, and an iPhone and iPad app that collects nothing.`
  - Website: `https://readchairside.com`
  - Topics: `flutter`, `dart`, `ios`, `cupertino`, `cancer`, `health`, `news`, `privacy`, `gemini`, `supabase`, `cloudflare-workers`, `accessibility`, `static-site`, `ed25519`
- [ ] **Social preview (owner).** Settings, General, Social preview: upload [`docs/assets/github-social-preview.png`](../assets/github-social-preview.png) (1280 by 640 pixels, under 1 MB, as GitHub recommends).
- [x] **Labels (maintainer).** The `rules` label used by the rule gap issue form, created on 16 December 2026.

## Switch

- [ ] **Make it public (owner).** Settings, General, Danger Zone, Change visibility.

## Right after

- [ ] **Secret scanning and push protection (owner or maintainer, with your yes).** Settings, Advanced Security. Both are free for public repositories.
- [ ] **Private vulnerability reporting (optional).** Lets people report a security problem through GitHub as well as by email. If turned on, add it to [SECURITY.md](../../SECURITY.md).
- [ ] **Protect `main` (owner).** A ruleset that blocks force pushes and deletion and requires the CI check to pass. Owner's choice whether to require pull requests for every change.
- [ ] **The wiki (owner, then maintainer).** Settings, Features: turn on Wikis and keep "Restrict editing to collaborators only" selected (GitHub's default for public repositories). Create one page in the web interface so the wiki's git repository exists (GitHub's docs say it can be cloned "once you've created an initial page"). Then run the "Wiki sync" workflow, which replaces it with the pages in [`wiki/`](../../wiki/Home.md). See [the wiki section of development.md](../development.md#the-wiki).
- [ ] **The source link on the website (maintainer, with your yes).** Set `sourceRepositoryUrl` in `site/lib/src/launch.dart`, run the site tests and deploy. The About page then gains its open-source section and the footer a "Source code" link (see [website.md](../website.md#launch-switches)).
- [ ] **The README's images and diagrams.** Check that the social image and both diagrams render on the repository's front page.
- [ ] **Search engines.** GitHub's docs say search engines index a wiki only once the repository has 500 or more stars and public editing is restricted, so the docs folder, not the wiki, is the indexed home of the documentation.

## Change log

| Date | Change |
| --- | --- |
| 2026-12-16 | Checklist written; history, logs and public identifiers checked as recorded above. The `rules` label created by a maintainer; the description, website and topics are left for the owner because the maintainer's access refuses repository settings. |
