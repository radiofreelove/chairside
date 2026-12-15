# Operations

How Chairside is run once it is live (Phase 7), and what to do when something goes wrong. Schedules marked with a phase start in that phase.

## Routine

| Routine | When | Who | What |
| --- | --- | --- | --- |
| Nightly pipeline | Daily, 08:17 UTC (Phase 3) | Automatic | Fetch, filter, integrity, triage, draft, check, fact-check |
| Review and publish | Daily, at the editor's convenience (Phase 4) | Editor | Review drafts, build and publish the edition |
| Retraction sweep | Mondays, 09:23 UTC (Phase 4) | Automatic, editor confirms | Re-check published sources; findings go to the queue |
| Cost check | 1st of each month | Maintainer, owner reviews | Compare the ledger with Cloud Billing; check prices on Google's pricing page; update `config/gemini_models.json` |
| Dependency check | 1st of each month | Maintainer | Review Dependabot pull requests; run the full test suite |
| Flutter upgrade | Quarterly, on a branch | Maintainer | Upgrade Flutter and `cupertino_ui`, run `dart fix`, full tests, TestFlight build |
| Supabase activity | Continuous | Automatic | Nightly writes keep the free project from pausing for inactivity |
| Apple requirements | Quarterly | Maintainer | Check Apple's upcoming requirements page for SDK and policy deadlines |
| Domain renewal | Yearly (auto-renew is on) | Owner | Confirm the renewal charge |
| Website upkeep | Yearly, before 15 December | Maintainer | Renew the `Expires` date in `site/web/.well-known/security.txt`; replace the Cloudflare deploy token before it expires |

## Playbooks

### Gemini spend is climbing

1. Look at the desk's Health screen or the `ai_ledger` table: which job, which model, how many calls.
2. If a job is misbehaving (retry loop, oversized prompts), disable its schedule in `.github/workflows/` and fix it.
3. The guard pauses scheduled work at $25 and stops everything at $30 automatically. Do not raise these limits without the owner.
4. If spend ever approaches the $40 Google cap, rotate the API key (step below) to cut off any unknown caller.

### Rotating the Gemini API key

1. In Google Cloud, create a new key restricted to the Generative Language API in the Chairside project.
2. Update the `GEMINI_API_KEY` repository secret.
3. Run the "Gemini smoke test" workflow.
4. Delete the old key.

### The edition did not publish

1. Readers are unaffected: they keep the last edition, dated.
2. Check the publish job's log. A rule failure names the rule and story; fix the story in the desk and publish again.
3. A deploy failure: check the Cloudflare token's expiry and scope.

### A published story is wrong

1. In the desk, add a correction note (all language rules apply) or retract the story.
2. Publish. The correction or retraction reaches every app on its next fetch.
3. Record what happened in the decision log.

### Rotating the signing key

The app trusts the current key and the next key. To rotate:

1. Generate a new Ed25519 key pair offline. Its `key_id` is the current year and month.
2. Ship an app update that adds the new public key as "next" (and keeps the current one).
3. Once most readers have the update, switch the publish job's `EDITION_SIGNING_KEY` secret to the new private key and set the new `key_id`.
4. In the following app update, drop the oldest public key.

If the private key is ever exposed, skip the waiting: switch to the "next" key at once, and ship an app update that removes the exposed key.

### The website is down or looks broken

1. Readers with the app keep their cached edition.
2. Run `bash site/tool/check_live.sh https://readchairside.com`. It names any missing header, extra security policy, wrong status code or script tag.
3. If the styles or fonts are missing, look for a second `Content-Security-Policy` header, and check that email obfuscation, Rocket Loader and Web Analytics automatic setup are still off for the zone (each injects a script the policy blocks). See [website.md](website.md#hosting).
4. Check Cloudflare's status and the Worker's deployment history; roll back to the previous deployment if the last one broke it.

### Going back to the earlier site

readchairside.com moved from the Worker `readchairside` to `chairside-site` on 15 December 2026. The earlier Worker is kept, with no hostname, until the owner approves deleting it. Going back is a live-site change and needs the owner's yes.

1. Reattach the apex to the earlier Worker in one step, with an account API call: `PUT /accounts/92589f29386406d94475e596ed8c09b8/workers/domains` with the body `{"hostname": "readchairside.com", "service": "readchairside", "zone_id": "8889625421059479b5f2c97a4522ccc8", "override_existing_origin": true}`. This is the same call, with the service swapped, that made the switch. Without `override_existing_origin` it is refused, because the hostname is in use.
2. In the same change, remove the apex from `routes` in `edge/wrangler.jsonc`. Otherwise the next deploy tries to take the hostname back and fails.
3. The earlier site does not pass `site/tool/check_live.sh` (it has no support page or `security.txt`); check it by hand in a browser.

### Supabase paused or unreachable

1. Readers are unaffected.
2. Restore the project from the Supabase dashboard. The nightly run resumes; candidates are refetched.

## Monitoring without tracking

Chairside watches its own machinery, never its readers:

- GitHub Actions run history and failure emails.
- Source health in the desk.
- The Gemini ledger and Cloud Billing alerts.
- Cloudflare's aggregate status for the Worker (errors, not visitors).
