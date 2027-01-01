# Operations

Scheduled GitHub Actions workflows run under read-only default tokens and `main`-only Environments:
- `daily-edition.yml`: dispatched daily at `11:30 UTC` (`3:30 a.m. PST` / `4:30 a.m. PDT`) by the `chairside-cron` Cloudflare Worker (`edge/cron_worker.js`, `observability.enabled = false`) via `workflow_dispatch` so the morning edition lands before 8:00 a.m. Pacific while UTC and Pacific calendar dates match year-round; GitHub's `12:17 UTC` `schedule` trigger stays enabled as a zero-spend fallback passing `--skip-if-published-today` (scheduled runs execute only when `AUTOPUBLISH_ENABLED == 'true'`; manual `workflow_dispatch` runs anytime in dry-run or live mode)
- `grant-watchdog.yml`: Mondays at `10:17 UTC`
- `spend-watchdog.yml`: daily at `22:15 UTC`
- `site-deploy.yml`: on push to `main` when `SITE_AUTODEPLOY_ENABLED=true`
- `ios-release.yml`: `xcode-27` Xcode 27.2 (iOS 27.2 SDK) non-booted simulator and `iphoneos` release PR packaging smoke (skipping `stitch/*` and non-iOS PRs via `tool/ios_scope.sh`) and `xcode-27` Xcode 27.2 manual `workflow_dispatch` TestFlight upload.

## Scheduled Workflow Maintenance

GitHub disables scheduled workflows in public repositories after 60 days without repository activity. Check active workflows periodically with `gh workflow list -R radiofreelove/chairside` and re-enable any paused workflow with `gh workflow enable <workflow-file> -R radiofreelove/chairside` before relying on scheduled runs.

## Daily Spend Cap After Audio Bootstrap

During initial reset audio bootstrap, `GEMINI_DAILY_HARD_CAP_MICRO_USD` stays at `750000` (USD 0.75) through the entire UTC day on which `tts_voice` bootstrap clips run (until after `00:00 UTC` / `4:00 p.m. Pacific` the next day, after that UTC day's `22:15 UTC` `spend-watchdog.yml` check passes), and `spend-report --enforce-caps` applies the `2000000 micro_usd` (USD 2.00) bootstrap-day ceiling whenever `tts_voice` calls occurred on that UTC day and the configured daily cap is at least `480000`. Once the next UTC day begins (`00:00 UTC`), lower `GEMINI_DAILY_HARD_CAP_MICRO_USD` to `480000` (USD 0.48) before enabling `AUTOPUBLISH_ENABLED=true`.

