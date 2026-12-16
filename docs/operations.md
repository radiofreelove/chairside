# Operations

How Chairside is run once it is live (Phase 7), and what to do when something goes wrong. Schedules marked with a phase start in that phase.

## Routine

| Routine | When | Who | What |
| --- | --- | --- | --- |
| Nightly pipeline | Daily, 08:17 UTC, with follow-ups at 11:47, 15:47 and 19:47 UTC (Phase 3) | Automatic | Fetch, filter, integrity, triage, draft, check, fact-check; follow-ups collect slow batches |
| Review and queue | Daily, at the editor's convenience (Phase 4) | Editor | Review drafts in the Editor, build the edition and queue it |
| Publish job | 14:07, 17:07, 20:07 and 23:07 UTC, or by hand (Phase 4) | Automatic | Publish a queued edition: check, sign, deploy, read back; does nothing when nothing is queued |
| Retraction sweep | Mondays, 09:23 UTC (Phase 4) | Automatic, editor decides | Ask Crossref and ClinicalTrials.gov about every story published in the last year; flag any whose source changed, for the Editor's Published screen |
| Cost check | 1st of each month | Maintainer, owner reviews | Compare the ledger with Cloud Billing; check prices on Google's pricing page; update `config/gemini_models.json` |
| Dependency check | 1st of each month | Maintainer | Review Dependabot pull requests; run the full test suite |
| Flutter upgrade | Quarterly, on a branch | Maintainer | Upgrade Flutter and `cupertino_ui`, run `dart fix`, full tests, TestFlight build |
| Supabase activity | Continuous | Automatic | Nightly writes keep the free project from pausing for inactivity |
| Apple requirements | Quarterly | Maintainer | Check Apple's upcoming requirements page for SDK and policy deadlines |
| Domain renewal | Yearly (auto-renew is on) | Owner | Confirm the renewal charge |
| Website upkeep | Yearly, before 15 December | Maintainer, owner replaces the token | Renew the `Expires` date in `site/web/.well-known/security.txt`; replace the Cloudflare deploy token (`chairside-site-deploy`, expires 15 December 2027) before it expires. The same token deploys the Editor and every edition, so publishing stops when it expires |

## Playbooks

### Gemini spend is climbing

1. Look at the desk's Health screen or the `ai_ledger` table: which job, which model, how many calls.
2. If a job is misbehaving (retry loop, oversized prompts), disable its schedule in `.github/workflows/` and fix it.
3. The guard pauses scheduled work at $25 and stops everything at $30 automatically. Do not raise these limits without the owner.
4. If spend ever approaches the $40 Google cap, rotate the API key (step below) to cut off any unknown caller.

### The nightly run failed or stopped

1. Open the failed "Nightly pipeline" run in the Actions tab; the last lines name the reason. The same reason is on the run's row in `pipeline_runs` (the Health screen from Phase 4).
2. `stopped` means the spend guard refused a batch. Nothing more is sent until the month resets or the cause is fixed; see the playbook above.
3. Exit 69 means the desk could not be reached: check the Supabase project is not paused and the `DESK_DATABASE_URL` secret is current. Exit 78 means a secret is missing or the connection string is not using TLS.
4. Nothing is lost: candidates and pending batches live in the desk, and the next run picks up where this one stopped. A run cut off by a timeout is marked failed by the next run.
5. To check the database connection without spending anything, run the workflow by hand in `intake-only` mode.

### Rotating the Gemini API key

1. In Google Cloud, create a new key restricted to the Generative Language API in the Chairside project.
2. Update the `GEMINI_API_KEY` repository secret.
3. Run the "Gemini smoke test" workflow.
4. Delete the old key.

### The edition did not publish

1. Readers are unaffected: they keep the last edition, dated.
2. The Edition screen in the Editor shows the edition as failed with the reason, and the Health screen shows the publish run. The "Publish edition" run's log has the same reason.
3. Act on the reason:
   - **A rule failed** (it names the rule and the story): open the story, fix it or take it out of the edition, and queue again.
   - **A source changed since it was drafted** (a retraction, withdrawal, expression of concern, or a trial that stopped): take the story out, retract it if it was already published, and queue again.
   - **A service could not be reached and the source was never checked there**: queue again later.
   - **The signing key is not one the app trusts**: the `EDITION_SIGNING_KEY` secret holds a key whose public half is not in `trustedEditionKeys`. Put back the right key, or finish the rotation below first.
   - **The deploy failed**: check the Cloudflare token's expiry and that it still has Workers Scripts Write.
   - **The live file was not the new edition after 10 tries**: check that the route `readchairside.com/edition/*` still points at `chairside-edition` (Workers & Pages, `chairside-edition`, Settings, Domains & Routes). Readers may already have the new file; queuing again republishes it safely.
   - **A publish run stopped before confirming**: the next run marks that edition failed with a note. Queue it again.
4. Queue the edition again from the Edition screen, then run "Publish edition" by hand or wait for the next scheduled run.

### The sweep flagged a story

1. The story appears first on the Editor's Published screen, with the reason the sweep gave.
2. Open the source and read the notice. If the study was retracted or withdrawn, or the trial stopped in a way that changes the story, retract it with a reason, then queue an edition so readers get the retraction, and add it to the public corrections log (step 4 of [A published story is wrong](#a-published-story-is-wrong)).
3. If the notice is about something else (for example a different paper with a similar DOI), clear the flag with a reason saying why.
4. A flag never changes what readers see until the editor acts and an edition is published.

### A published story is wrong

1. In the Editor, open it from the Published screen and choose "Correct this story": write a note for readers (at most 80 words, every language rule applies) and change the text if needed; changed text must pass the gate. Or retract it with a reason.
2. Queue the edition for the date that holds the story again (it keeps the stories already in it), or, for a retraction, any new edition. The correction or retraction reaches every app on its next fetch.
3. The decision and the audit log record what happened and why.
4. Add the correction or retraction to the public log: a new entry at the top of `corrections` in `site/lib/src/corrections.dart` (the date, the edition date, the headline as published, corrected or retracted, and the same note readers see). Run the site tests, then run the "Website deploy" workflow. The log at readchairside.com/corrections promises every correction and retraction, so do this the same day.

### The Editor will not let you in

1. **Cloudflare Access refuses**: check the Access application for `desk.readchairside.com` still allows your address, and that the code arrived (check spam).
2. **No sign-in link from the desk, or the link fails**: Supabase's built-in mail service sends only a few messages an hour and only to members of the project's organization, so wait an hour and try again. A link works once; open it in the browser that passed Cloudflare Access. If the link opens `localhost` or another address, set Authentication, URL Configuration, Site URL to `https://desk.readchairside.com`.
3. **"Not on the desk's editor list"**: check `public.editors` has your user with `active` true.
4. **Lost authenticator**: in the desk's SQL editor, `delete from auth.mfa_factors where user_id = (select id from auth.users where email = 'you@example.org');`, then sign in again and set up a new authenticator. Only the owner does this.
5. **"The draft changed since it was opened"**: something changed the draft after you opened it. Reload and look again; nothing was overwritten.

### Deploying the Editor

Run "Editor deploy" from the Actions tab after any change to `apps/editor`, the rules or the fonts, so the Editor's live checks match the publish job's. It tests, builds and checks the Editor, deploys it, and confirms that only Cloudflare Access answers on `desk.readchairside.com`. If the last check fails because the Editor answered without Access, detach the custom domain at once (Workers & Pages, `chairside-editor`, Settings, Domains & Routes) and fix the Access application before attaching it again.

### Rotating the signing key

The app trusts every key listed in `trustedEditionKeys` (`packages/chairside_model/lib/src/verify.dart`, mirrored in `config/edition_keys.json`). To rotate:

1. The owner makes a new key pair with `tools/pipeline/tool/make_edition_key.sh` on a trusted computer, outside any git checkout. Its key ID is the year and month.
2. A maintainer adds the new public key under its key ID to both files, keeping the current one, and ships an app update.
3. Once most readers have the update, the owner replaces the `EDITION_SIGNING_KEY` secret with the new private key. The publish job finds the key ID from the public key, so no other setting changes.
4. In a later app update, drop the old public key from both files.

If the private key is ever exposed, do not wait: ship an app update that removes the exposed key and trusts only a new one, and switch the secret as soon as it is out. Until readers update, their apps refuse editions signed with the new key and keep the last edition they verified; that is the safe failure.

### The website is down or looks broken

1. Readers with the app keep their cached edition.
2. Run `bash site/tool/check_live.sh https://readchairside.com`. It names any missing header, extra security policy, wrong status code or script tag.
3. If the styles or fonts are missing, look for a second `Content-Security-Policy` header, and check that email obfuscation, Rocket Loader and Web Analytics automatic setup are still off for the zone (each injects a script the policy blocks). See [website.md](website.md#hosting).
4. Check Cloudflare's status and the Worker's deployment history; roll back to the previous deployment if the last one broke it.

### Supabase paused or unreachable

1. Readers are unaffected.
2. Restore the project from the Supabase dashboard. The nightly run resumes; candidates are refetched.

## Monitoring without tracking

Chairside watches its own machinery, never its readers:

- GitHub Actions run history and failure emails.
- Source health in the desk.
- The Gemini ledger and Cloud Billing alerts.
- Cloudflare's aggregate status for the Worker (errors, not visitors).
