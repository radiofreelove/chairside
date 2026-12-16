# Going public

The steps to make this repository public safely, in order. Changing visibility is the owner's decision (see [AGENTS.md](../../AGENTS.md)); a maintainer can prepare everything else and do the steps marked "maintainer, with your yes". The checks below were run on 16 December 2026 (UTC).

## What becomes visible

GitHub's documentation (docs.github.com, opened 16 December 2026) says that when a private repository is made public, its code, history, issues and pull requests become visible, "Actions history and logs will be visible to everyone", and "The repository will automatically gain access to GitHub Advanced Security features". Secrets and variables stay private, and GitHub masks secret values in logs.

## Already checked

- [x] **Secrets in history.** Every commit on every branch was searched for Google API keys, Supabase secret keys, private key blocks, GitHub tokens and JSON Web Tokens. The only matches were the repository checks' own patterns, a test's fake values and documentation telling people never to use a secret key. The repository check (`tools/repo_check`) blocks these patterns in CI.
- [x] **What the logs show.** The nightly pipeline logs counts, source names and health, never story text. The publish job's failure lines keep only story IDs, with no headlines or quoted excerpts, because an approved story is not public until it is published (`forPublicLog` in `tools/pipeline`); the full reasons stay in the desk.
- [x] **Identifiers that will be public.** The Cloudflare account ID is in the Worker configs (`edge/*/wrangler.jsonc`), and the desk's Supabase project URL is in the Editor's security headers (`edge/editor/_headers`) and the setup checklist. Neither is a credential, and both are needed in those files: the desk refuses sign-ups, its tables deny anonymous access, and every desk write needs an editor account with a second factor. The pooler host in `docs/setup/accounts.md` names only a region.
- [x] **Pull request #1.** Its branch holds only commits that are also on `main`.

## Commits from before the history rewrite

Main's history was rewritten on 16 December 2026 so that every commit carries the account handle `radiofreelove` or a tool's name, and only noreply addresses. GitHub's guide to removing sensitive data says that afterwards "commits are still reachable to users who know the commit SHA", and that GitHub Support "won't remove non-sensitive data". So the rewrite is backed by two clean-ups, both done on 16 December 2026 with the owner's approval, and one decision not to go further:

- [x] Every Actions run that linked to a commit carrying the owner's name or personal address was deleted: two runs from 15 December 2026, then four more, then the three runs of the two commits below. Each now returns 404.
- [x] Two commits made on 16 December 2026 under the owner's name instead of the handle were re-authored as `4c71794` and `3739091`, with the same content, messages and dates, and `main` was force-pushed through the ruleset's administrator bypass.
- [x] **GitHub Support: not pursued.** One pull request still references a commit from before the rewrite, so that commit stays reachable to anyone who knows its SHA. Removing the reference would need a request to GitHub Support, which Support may decline; on 16 December 2026 the owner decided not to send one.

## Before switching visibility

- [ ] **Email privacy (owner).** In GitHub, Settings, Emails: turn on "Keep my email addresses private" and "Block command line pushes that expose my email", so no future commit carries a personal address. (Account setting; cannot be set by repository API.)
- [ ] **Commit identity in every tool (owner).** Every computer, session or assistant that commits to this repository sets `git config user.name radiofreelove` and `git config user.email 198958521+radiofreelove@users.noreply.github.com`, or its own tool name and noreply address, never a personal name. The email privacy setting above blocks personal addresses, not names.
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
| 2026-12-16 | Identity clean-up, at the owner's request: four more Actions runs linking to pre-rewrite commits with the owner's name deleted (49695417335, 49703689843, 49704139112, 49705791469); the two commits made under the owner's name re-authored as `4c71794` and `3739091` and force-pushed; their three runs deleted (49735028924, 49735362187, 49735779538). The owner then decided not to ask GitHub Support about the one remaining pull request reference. |
| 2026-12-16 | Post-public setup completed with the owner's approval: repository description, homepage and 14 topics set; secret scanning, push protection and private vulnerability reporting enabled (and added to `SECURITY.md`); the two 15 December pre-rewrite Actions runs deleted; `Protect main` ruleset (ID 29668590) created; `Wiki sync` run 49733955717 published all 14 pages to the live wiki; `sourceRepositoryUrl` turned on in `site/lib/src/launch.dart`. Remaining owner-only UI settings: personal Email privacy and uploading `docs/assets/github-social-preview.png` under Social preview. |
| 2026-12-16 | Checklist written; history, logs and public identifiers checked as recorded above. The `rules` label created by a maintainer; the description, website and topics are left for the owner because the maintainer's access refuses repository settings. |
