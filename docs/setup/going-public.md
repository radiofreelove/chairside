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

Main's history was rewritten on 16 December 2026 to remove a personal email address. GitHub's guide to removing sensitive data says that afterwards "commits are still reachable to users who know the commit SHA", and that GitHub Support "won't remove non-sensitive data". On 16 December 2026 one such commit, which still carries the personal address as its author, was linked from two places:

- pull request #1's page, through its old merge commit, and
- two Actions runs from 15 December 2026: CI run 49554886974 and Website deploy run 49554976034.

On 16 December 2026, the owner made this repository public and approved deleting those two Actions runs. A maintainer deleted both runs (both now return 404). That leaves pull request #1's old merge commit if the owner later wants to ask GitHub Support to remove it (Support may decline, since an email address may not count as sensitive data for them).

## Before switching visibility

- [ ] **Email privacy (owner).** In GitHub, Settings, Emails: turn on "Keep my email addresses private" and "Block command line pushes that expose my email", so no future commit carries a personal address. (Account setting; cannot be set by repository API.)
- [x] **Repository details.** Description, website (`https://readchairside.com`) and all 14 topics set via the GitHub API on 16 December 2026 with the owner's approval:
  - Description: `A calm daily edition of cancer research news for the infusion chair. Six plain-language stories at most, every number checked against its source by code, every story approved by a person, and an iPhone and iPad app that collects nothing.`
  - Website: `https://readchairside.com`
  - Topics: `flutter`, `dart`, `ios`, `cupertino`, `cancer`, `health`, `news`, `privacy`, `gemini`, `supabase`, `cloudflare-workers`, `accessibility`, `static-site`, `ed25519`
- [ ] **Social preview (owner).** Settings, General, Social preview: upload [`docs/assets/github-social-preview.png`](../assets/github-social-preview.png) (1280 by 640 pixels, under 1 MB, as GitHub recommends). GitHub provides no public API to upload a repository's custom social preview image.
- [x] **Labels (maintainer).** The `rules` label used by the rule gap issue form, created on 16 December 2026.

## Switch

- [x] **Make it public (owner).** Repository visibility switched to `public` on 16 December 2026.

## Right after

- [x] **Secret scanning and push protection (maintainer, with owner's yes).** Enabled on 16 December 2026 via the repository API.
- [x] **Private vulnerability reporting (maintainer, with owner's yes).** Enabled on 16 December 2026 and linked in [SECURITY.md](../../SECURITY.md).
- [x] **Protect `main` (maintainer, with owner's yes).** Ruleset `Protect main` (ID 29668590) created on 16 December 2026: blocks force pushes and deletion, requires pull requests and all four CI status checks, and lets repository administrators (`RepositoryRole` 5) bypass pull requests.
- [x] **The wiki (owner, then maintainer).** Owner turned on Wikis and created the initial page; `Wiki sync` run 49733955717 on 16 December 2026 verified that `GITHUB_TOKEN` pushes all 14 pages from [`wiki/`](../../wiki/Home.md) directly. See [the wiki section of development.md](../development.md#the-wiki).
- [x] **The source link on the website (maintainer, with owner's yes).** `sourceRepositoryUrl` set in `site/lib/src/launch.dart`, site tests updated for all three launch states, and `readchairside.com` redeployed so the About page carries its open-source section and the footer carries a "Source code" link (see [website.md](../website.md#launch-switches)).
- [x] **The README's images and diagrams.** Checked on 16 December 2026: [`docs/assets/github-social-preview.png`](../assets/github-social-preview.png) resolves on the `main` branch and both Mermaid flowcharts use valid GitHub `flowchart LR` syntax.
- [ ] **Search engines (note).** GitHub's docs say search engines index a wiki only once the repository has 500 or more stars and public editing is restricted, so the docs folder, not the wiki, is the indexed home of the documentation.

## Change log

| Date | Change |
| --- | --- |
| 2026-12-16 | Post-public setup completed with the owner's approval: repository description, homepage and 14 topics set; secret scanning, push protection and private vulnerability reporting enabled (and added to `SECURITY.md`); the two 15 December pre-rewrite Actions runs deleted; `Protect main` ruleset (ID 29668590) created; `Wiki sync` run 49733955717 published all 14 pages to the live wiki; `sourceRepositoryUrl` turned on in `site/lib/src/launch.dart`. Remaining owner-only UI settings: personal Email privacy and uploading `docs/assets/github-social-preview.png` under Social preview. |
| 2026-12-16 | Checklist written; history, logs and public identifiers checked as recorded above. The `rules` label created by a maintainer; the description, website and topics are left for the owner because the maintainer's access refuses repository settings. |
