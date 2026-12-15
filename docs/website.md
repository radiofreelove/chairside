# Website

readchairside.com is the public face of Chairside and the host of the edition file the app reads. It is built in Phase 1 as a static site with zero JavaScript. See [decision 0003](decisions/0003-jaspr-static-site.md).

## Pages

| Path | Purpose |
| --- | --- |
| `/` | Home: what Chairside is, the comfort settings preview, the trust strip, infusion-chair ergonomics, "An edition that ends, on purpose", Clinic Visit Prep, the four checked steps, the Data Not Collected label, and the editorial contact |
| `/privacy` | Privacy policy. Linked from the app's About sheet and from App Store Connect |
| `/editorial-standards` | How stories are chosen, drafted (including AI assistance), checked and approved; corrections and retractions policy |
| `/support` | Support page for App Store Connect: contact, common questions, how to report an error in a story |
| 404 | A calm not-found page that links home |
| `/edition/v1/latest.json` | The signed edition envelope (see [edition-format.md](edition-format.md)) |

The comfort settings preview on the home page is built from plain HTML form controls and CSS (radio inputs and the `:has()` selector), so it works with JavaScript disabled entirely.

Copy describes the product in plain language, such as "native iPhone and iPad app" and "deterministic code checks", rather than naming programming languages or frameworks.

## Technology

- **Jaspr** in static mode generates HTML and CSS at build time. No client components, no hydration, no script tags.
- **Fonts** are the bundled families from `assets/fonts`, served from the same origin as WOFF2 or TTF.
- **Hosting** is Cloudflare Workers static assets on the existing readchairside.com zone. The site deploys to a preview address first; the production domain is switched only with the owner's approval.
- **`www.readchairside.com`** redirects permanently to the apex.

## Security headers

Every HTML response carries:

```text
Content-Security-Policy: default-src 'none'; script-src 'none'; style-src 'self'; img-src 'self'; font-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'
Strict-Transport-Security: max-age=63072000; includeSubDomains; preload
X-Content-Type-Options: nosniff
Referrer-Policy: no-referrer
Permissions-Policy: accelerometer=(), camera=(), geolocation=(), gyroscope=(), microphone=(), payment=(), usb=(), interest-cohort=()
Cross-Origin-Opener-Policy: same-origin
Cross-Origin-Resource-Policy: same-origin
```

The edition file is served with `Content-Type: application/json`, `Cache-Control: public, max-age=300`, `X-Content-Type-Options: nosniff`, and no cookies. Exact header values are finalized and tested in Phase 1; the HSTS `preload` directive is added only after the owner agrees, because preload is hard to undo.

## No tracking

No analytics, tag managers, embedded media, third-party fonts, cookie banners (there are no cookies to consent to) or external requests of any kind. Cloudflare's own request logs are the only record of visits, and they are not used for analytics.

## Checks in CI (Phase 1)

- No `<script>` tag and no inline event handler on any generated page.
- Every page sends the headers above (tested against the local build and the preview deployment).
- Every internal link resolves.
- Automated accessibility checks pass (contrast, landmarks, headings, labels, language).
- Website palette contrast tests.
