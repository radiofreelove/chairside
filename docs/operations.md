# Operations

Scheduled GitHub Actions workflows run under read-only default tokens and `main`-only Environments:
- `daily-edition.yml`: daily at `08:17 UTC`
- `grant-watchdog.yml`: Mondays at `10:17 UTC`
- `spend-watchdog.yml`: daily at `22:15 UTC`
- `site-deploy.yml`: on push to `main` when `SITE_AUTODEPLOY_ENABLED=true`
- `ios-release.yml`: `macos-15-intel` Xcode 26.3 PR smoke (skipping `stitch/*` and non-iOS PRs) and `macos-26` manual `workflow_dispatch` TestFlight upload.
