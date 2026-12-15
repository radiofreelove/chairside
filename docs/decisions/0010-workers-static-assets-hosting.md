# 0010: Host the website as a Cloudflare Worker with static assets only

- Status: accepted
- Date: 2026-12-15

## Context

readchairside.com is already a zone on the owner's Cloudflare account (Free plan), with mail records, a `www` to apex redirect rule and an existing Worker bound to the apex. The new site is a folder of static files (see [decision 0003](0003-jaspr-static-site.md)) and must send exact security headers, with exactly one content security policy. The live site at the time this was written sent two policies on its home page, and the second one blocked the site's own styles and fonts (inference from the headers observed on 15 December 2026).

The account's `workers.dev` subdomain carries a personal name, so nothing should be served from it.

## Decision

- Serve the site from a Worker named `chairside-site` that has no script, only static assets (`edge/wrangler.jsonc`). Cloudflare answers every request from the build folder.
- Set headers with a `_headers` file (`edge/_headers`, copied into the build). Only the `/*` rule sets the security policy, so no request can match two policies. Narrower rules add only caching or `X-Robots-Tag`.
- Use clean URLs (`html_handling: auto-trailing-slash`), so `/privacy` serves `privacy.html` and `/privacy.html` redirects to `/privacy`. Unknown paths get `404.html` with status 404.
- Turn off `workers_dev` and `preview_urls`. The Worker answers only on readchairside.com hostnames attached as custom domains.
- Deploy first to `preview.readchairside.com`, which sends `X-Robots-Tag: noindex, nofollow`. The apex moves to this Worker only with the owner's approval, as a reviewed change to `edge/wrangler.jsonc`. (Update, 15 December 2026: the owner approved the move, and the apex now serves this Worker. The Worker that served it before was deleted the same day, with the owner's yes.)
- Deploy from GitHub Actions (`site-deploy.yml`, run by hand) with an account-owned API token limited to Workers Scripts Write, or from a maintainer's machine with a token of the same scope that expires within hours. (Update, 15 December 2026: the zone's Workers Routes Write was first planned too, but custom domains are managed at the account level, and deploys work without it.) The deploy tool is pinned by version and lockfile in `edge/package.json`.
- Keep the existing zone redirect rule that sends `www.readchairside.com` to the apex with a 301.

## Consequences

- No server code means nothing to patch and no runtime cost: static asset requests on Workers are free and do not count toward the Free plan's request limit (unverified for future pricing changes).
- Header behavior is testable before deploy: the `site` tests read the built `_headers`, and `site/tool/check_live.sh` checks a deployed hostname over HTTPS.
- Zone settings that inject scripts (email obfuscation, Rocket Loader, Web Analytics auto-injection) must stay off, or the pages break their own policy. They were confirmed off on 15 December 2026; the website playbook in [operations.md](../operations.md) checks them.
- The old Worker stays untouched until the owner approves the switch; removing it afterwards is a separate owner-approved step.

## Alternatives considered

- Cloudflare Pages: works, but Cloudflare now steers new static projects to Workers static assets, and Pages would add a `pages.dev` address.
- GitHub Pages: cannot set response headers, so no content security policy beyond a meta tag, and no `frame-ancestors`.
- A Worker script that adds headers in code: more moving parts for the same result.
