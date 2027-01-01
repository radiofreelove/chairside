// Cloudflare Worker Cron Trigger (`chairside-cron`, `30 11 * * *` UTC).
// Dispatches `.github/workflows/daily-edition.yml` via `workflow_dispatch` on `main`
// at 11:30 UTC (3:30 a.m. PST / 4:30 a.m. PDT) so every morning edition lands well
// before 8:00 a.m. Pacific while UTC and Pacific calendar dates match year-round.
// Deployed with `observability.enabled = false`.

const WORKFLOW_DISPATCH_URL =
  "https://api.github.com/repos/radiofreelove/chairside/actions/workflows/daily-edition.yml/dispatches";

export default {
  async scheduled(_controller, env, _ctx) {
    const raw = env && typeof env.CHAIRSIDE_GH_DISPATCH_PAT === "string"
      ? env.CHAIRSIDE_GH_DISPATCH_PAT.trim()
      : "";
    if (!raw) {
      return;
    }
    const response = await fetch(WORKFLOW_DISPATCH_URL, {
      method: "POST",
      headers: {
        "Accept": "application/vnd.github+json",
        "Authorization": `Bearer ${raw}`,
        "Content-Type": "application/json",
        "User-Agent": "chairside-cron/1.0 (+https://readchairside.com)",
        "X-GitHub-Api-Version": "2022-11-28",
      },
      body: JSON.stringify({ ref: "main" }),
    });
    if (response.status !== 204) {
      const text = await response.text();
      throw new Error(
        `GitHub workflow_dispatch returned HTTP ${response.status}: ${text.slice(0, 200)}`,
      );
    }
  },

  async fetch() {
    return new Response("Not Found", {
      status: 404,
      headers: {
        "Cache-Control": "no-store",
        "Content-Type": "text/plain; charset=utf-8",
      },
    });
  },
};
