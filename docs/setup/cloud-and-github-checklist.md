# Cloud and GitHub Checklist

- Configure `main`-only Environments: `site`, `publish`, `ios-release`.
- Paste `CLOUDFLARE_API_TOKEN` into `site` and `publish`, and `GEMINI_API_KEY` into `publish`.
- Set repository variables `APPLE_TEAM_ID` and `APP_STORE_APP_ID` before running `ios-release.yml`.
- Save an Admin-role App Store Connect API key (`APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_PRIVATE_KEY`) in `ios-release`, and register at least one iOS or iPadOS device on the Apple Developer team for automatic cloud signing.
- Confirm `AUTOPUBLISH_ENABLED=false` until Phase 5 shadow review completes.
- Save a fine-grained GitHub PAT scoped strictly to `radiofreelove/chairside` (`Actions: Read and write` only) as encrypted Worker secret `CHAIRSIDE_GH_DISPATCH_PAT` on `chairside-cron` in Cloudflare so its `30 11 * * *` Cron Trigger dispatches `daily-edition.yml` before 8:00 a.m. Pacific.
- Confirm `observability.enabled = false` on `chairside-site`, `chairside-edition`, and `chairside-cron`.
