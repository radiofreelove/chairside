# Cloud and GitHub Checklist

- Configure `main`-only Environments: `site`, `publish`, `ios-release`.
- Paste `CLOUDFLARE_API_TOKEN` into `site` and `publish`, and `GEMINI_API_KEY` into `publish`.
- Confirm `AUTOPUBLISH_ENABLED=false` until Phase 5 shadow review completes.
- Confirm `observability.enabled = false` on `chairside-site` and `chairside-edition`.
