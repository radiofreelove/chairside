# 0012: Serve the edition from its own Worker on a route

- Status: accepted
- Date: 2026-12-16

## Context

Readers' apps fetch one file, `https://readchairside.com/edition/v1/latest.json` (see [decision 0002](0002-static-signed-edition.md)). The website is a static-assets Worker, `chairside-site`, on the custom domain readchairside.com (see [decision 0010](0010-workers-static-assets-hosting.md)), deployed by hand. The publish job runs on a schedule and must put a new edition live without anyone watching.

If the edition were part of the website's build, every publish would redeploy the website from whatever is on `main`, putting unreviewed site changes live, and every website deploy would have to carry the latest edition or roll readers back.

## Decision

- A second static-assets Worker, `chairside-edition` (`edge/edition/wrangler.jsonc`), holds only `edition/v1/latest.json` and its `_headers`. It has no script, no `workers.dev` address and no preview URLs.
- It answers on the Worker route `readchairside.com/edition/*`. Cloudflare's Routes documentation (updated 18 October 2026, read 16 December 2026) says routes "take precedence if configured on the same hostname" as a custom domain, so `/edition/` paths reach this Worker and every other path still reaches the website.
- The route is created once, by the owner, outside Wrangler. The deploy token has only Workers Scripts Write; Wrangler leaves routes it is not given alone.
- Only the publish job deploys it, after every rule and the signature pass, and it reads the file back from the public address before the desk calls the edition published.

## Consequences

- Publishing never touches the website, and a website deploy never touches the edition.
- One more Worker and one route to know about; both are listed in [editor-desk.md](../editor-desk.md#hosting) and [website.md](../website.md#the-edition-file).
- Before the first edition, the address answers 404 (from the website if the route is missing, or an empty 404 from this Worker once it exists) and the app shows that no edition is available yet. If the route is missing when the publish job runs, its read-back fails and the edition is marked failed with the reason, so a missing route cannot be mistaken for a published edition.

## Alternatives considered

- Building the edition into the website: couples the two deploys, as above.
- A Worker script on the website that reads the edition from KV or R2: adds code to run and patch, and a storage service, for a file that changes a few times a day.
- A separate hostname such as `edition.readchairside.com`: works, but the app's address was fixed in edition format v1, and a new hostname would need its own DNS record and certificate.
