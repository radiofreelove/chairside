# Website

readchairside.com is the public face of Chairside and, from Phase 4, the address of the edition file the app reads (served by its own Worker; see [the edition file](#the-edition-file)). It is a static site with zero JavaScript, generated in Dart with Jaspr. See [decision 0003](decisions/0003-jaspr-static-site.md) for the generator and [decision 0010](decisions/0010-workers-static-assets-hosting.md) for hosting.

## Pages

| Path | File | Purpose |
| --- | --- | --- |
| `/` | `index.html` | Home: what Chairside is with key guarantees, the working app preview, the trust strip, the edition that ends on purpose, one-handed ergonomics cards with headline figures, Clinic Visit Prep with a plain-text visit list preview, how a story is made, the planned Data Not Collected label, and the editorial contact |
| `/about` | `about.html` | Who makes Chairside, who edits it (one editor, who is not a clinician, and why the method is built around that), how it is paid for, and a link to the open-source repository |
| `/editorial-standards` | `editorial-standards.html` | How stories are chosen, drafted (including AI assistance), checked and approved; language rules; corrections and retractions |
| `/corrections` | `corrections.html` | How to report an error, what the editor does next, and the public log of every correction and retraction (from `site/lib/src/corrections.dart`) |
| `/accessibility` | `accessibility.html` | The accessibility statement: what the app is built and tested to do, how the website is checked, known limits, and how to report a barrier. The App Store accessibility details can link here |
| `/privacy` | `privacy.html` | Privacy policy, for the app and the website. Linked from the app's About sheet and from App Store Connect |
| `/support` | `support.html` | Support page for App Store Connect: contact, common questions, how to report an error in a story |
| any unknown path | `404.html` | A calm not-found page, served with status 404 |
| `/edition/v1/latest.json` | Not in the site build | The signed edition envelope (see [edition-format.md](edition-format.md)), served by its own Worker (see below) |

The header links About, Editorial standards, Privacy and Support; the footer links every page except the not-found page, plus the editorial address. The build also writes `sitemap.xml` (every page except the not-found page, each with its own `lastModified` date from `site.dart`), `robots.txt`, `favicon.svg`, `apple-touch-icon.png`, `social-card.png` and `.well-known/security.txt` (contact and expiry; renew the `Expires` date before 15 December 2027).

### Search and sharing

Each page has a title and description written for people first: the home page title is "Chairside: calm daily cancer research news", so a search result says what Chairside is, not only its name (searches for the bare word "chairside" are mostly about dentistry). Every page carries Open Graph and `twitter:card` tags that point to `social-card.png` (1200 by 630 pixels, with alt text), and an `apple-touch-icon.png` (180 by 180, opaque). The not-found page has no canonical link and is marked `noindex`.

The footer names the publisher in schema.org `Organization` microdata (name, address, logo and email). Microdata is used instead of JSON-LD because the security policy forbids every `<script>` element, and Google reads all three formats equally. The footer also carries the Apple trademark credit line for the marks the site names (iPhone, iPad and App Store), as Apple's marketing guidelines ask.

### Launch switches

Two things are turned on separately: the App Store listing and the source repository link. `site/lib/src/launch.dart` holds both in `currentLaunch`. Now that the repository is public, `sourceRepositoryUrl` is set to `https://github.com/radiofreelove/chairside`, while `appStoreId` stays null until the App Store listing exists. While a value is null, the site says nothing that depends on it:

| Value | When it is set, the site |
| --- | --- |
| `appStoreId` (digits from App Store Connect, App Information, Apple ID) | Adds the Smart App Banner tag (`<meta name="apple-itunes-app" content="app-id=...">`, no script) to every page, and links the home page's eyebrow and the support page's first answer to the United States listing. With `preOrder: true` the links say "Pre-order on the App Store"; otherwise "Download on the App Store" |
| `sourceRepositoryUrl` | Adds an "Open source" section to the about page and a "Source code" link to the footer |

To flip one: set it in `currentLaunch`, run the site tests, deploy, and add a row to the deploy history. The tests build the site before launch (both switches off), with `currentLaunch`, and after full launch, so any state is safe to ship. When the listing goes live, also replace the text link on the home page with Apple's official App Store badge artwork from Apple's marketing tools (never a homemade badge), keeping its clear space and minimum size.

### Images

`social-card.png`, `apple-touch-icon.png` and the repository's social preview (`docs/assets/github-social-preview.png`, 1280 by 640, uploaded by hand in the repository's settings) are rendered from the templates in `tools/site_a11y/brand/` with the site's own fonts and colors: `cd tools/site_a11y && npm ci && npm run brand`. Run it only when the wording or the mark changes, and commit the results. The site tests check the two site images' sizes and that they are opaque.

Copy describes the product in plain language, such as "native iPhone and iPad app" and "checked by code", rather than naming programming languages or frameworks. Policy dates live in `site/lib/src/contact.dart` (`policiesUpdated`), so the privacy page and editorial standards always show the same date.

## App preview

The "Try the app" panel on the home page is a working preview of the reading screen, with no scripts. Every interaction is an HTML radio button or checkbox, and the stylesheet reacts to it with the CSS `:has()` selector. The markup is in `site/lib/src/pages/app_preview.dart`; the selectors are under "App preview" in `site/web/styles.css`. Element ids are shared between the two, so change them together.

What a visitor can do, and what drives it:

| In the preview | Controls (ids) |
| --- | --- |
| Next card, then the end card ("You're all caught up for today. Rest easy."), then Back to top | Radios `pos-1`, `pos-2`, `pos-end-a`, `pos-end-b` |
| Open and close the Filter, Comfort, Clinic Visit Prep and About sheets (plus direct Clinic Visit Prep trigger on the end card when a story is saved) | Radios `sheet-closed`, `sheet-*`, `sheet-visit-end`, `done-*` (one group, so one sheet at a time) |
| Filter by All Cancer Advances, the 13 cancer tags, or Saved; an empty topic shows a calm empty card | Radios `f-*` in the Filter sheet |
| Save for my oncologist (full-width primary pill) above Leave a quiet nod and Listen; saving adds the story to Saved and to Clinic Visit Prep | Checkboxes `save-*`, `nod-*`, `listen-*` |
| Study notes and plain-language terms | A `details` element on each card |
| Clinic Visit Prep: a private question per saved story (up to 280 characters), a visit note, and a plain list to read out | Text areas and a `details` element. They are not inside a form, so nothing can be sent |
| Warm Dark or Warm Paper, three text sizes, right or left hand, and Increase Contrast (the high-contrast palettes) | The radios and checkbox above the phone, outside the device |

The palettes, text scale and 52 px action targets match [design-system.md](design-system.md). On a narrow screen (below 340 px) or at Larger and Largest comfort text sizes, card action pills stack into one column so labels never crowd. While a sheet is open, the reading screen behind it is hidden (not just dimmed), so focus cannot land behind the sheet (WCAG 2.2 focus not obscured) and no text sits behind the dimmed layer at low contrast. On a screen narrower than 340 px, the thumb bar puts Next card on its own row nearest the thumb, so the sheet labels keep whole words.

### Sample stories

The preview's sample edition reports two real, published studies. Every number comes from the study's abstract in PubMed, read through NCBI's E-utilities service on 15 December 2026, and each story keeps to the word limits and language rules in [editorial-rules.md](editorial-rules.md) (the site tests run the real rules from `chairside_rules` on them). The preview's fixed words, including the end card, come from `AppCopy` in `chairside_model`, so they always match the app.

| Card | Study | Source link | Filter |
| --- | --- | --- | --- |
| A | Structured exercise after adjuvant chemotherapy for colon cancer (CHALLENGE), The New England Journal of Medicine, July 2025, PMID 40450658, NCT00819208 | `https://doi.org/10.1056/NEJMoa2502760` | Colorectal & GI |
| B | Scalp cooling device for hair loss during chemotherapy for breast cancer (SCALP), JAMA, February 2017, PMID 28196254, NCT01986140 | `https://doi.org/10.1001/jama.2016.20939` | Supportive Care |

Aside from the open-source repository link on `/about` and in the footer (and the App Store link once `appStoreId` is set), these two DOI links are the only links that leave readchairside.com. They are plain links, never loaded resources, and the site's `Referrer-Policy: no-referrer` means following one does not tell the publisher which page it came from. If a sample story is changed or replaced, read the new abstract again, update this table, and keep the source a DOI link.

## How it is built

| Path | What it holds |
| --- | --- |
| `site/lib/src/pages/` | One Dart file per page, written with small HTML helpers from `site/lib/src/html.dart` |
| `site/lib/src/layout.dart` | The shared document: head, skip link, header, navigation, footer |
| `site/lib/src/site.dart` | The list of pages, titles, descriptions, sitemap dates, and which appear in the header, the footer and the sitemap |
| `site/lib/src/launch.dart` | The [launch switches](#launch-switches) for the App Store listing and the source repository |
| `site/lib/src/corrections.dart` | The public corrections log shown on `/corrections` |
| `site/lib/src/builder.dart` | Renders every page with Jaspr's `renderComponent`, writes the stylesheet under a content hash, copies `site/web/` and `edge/_headers`, and writes the sitemap and robots file |
| `site/web/` | `styles.css`, the web fonts, the favicon, the touch icon, the social card and `security.txt` |
| `site/test/site_test.dart` | Tests over a fresh build (see below) |
| `site/tool/make_web_fonts.sh` | Remakes the WOFF2 font subsets from `assets/fonts` |
| `site/tool/check_live.sh` | Checks a deployed copy over HTTPS |
| `edge/_headers` | Response headers for every path |
| `edge/wrangler.jsonc` | The Cloudflare Worker that serves the build |

Build with `dart run chairside_site:build` from the repository root. The output goes to `site/build/site`, which git ignores. Jaspr prints one warning that it found no client file; that is expected, because the site has no client code.

The stylesheet is served as `/assets/styles.<hash>.css`, where the hash is the first 12 hex digits of its SHA-256, so it can be cached for a year and a change always reaches readers.

### Fonts

The site serves Latin subsets of the three bundled families as WOFF2 files: Source Serif 4 (196,636 bytes), Atkinson Hyperlegible Next (33,936 bytes) and Atkinson Hyperlegible Mono (17,780 bytes). All variation axes are kept, so one file per family covers every weight. The two most used are preloaded. They are listed in `assets/fonts/fonts.json` with their checksums and the bundled file each comes from; CI fails if they change without an update there.

## Hosting

The site is a Cloudflare Worker named `chairside-site` with static assets only: there is no Worker script, and every response is a file from the build. It runs on the existing readchairside.com zone (Free plan).

- **Clean URLs.** `/privacy` serves `privacy.html`; `/privacy.html` and `/privacy/` redirect to `/privacy`.
- **Hostnames.** The Worker answers only on hostnames attached as custom domains in `edge/wrangler.jsonc`. The account's `workers.dev` address and preview URLs are turned off.
- **readchairside.com.** The public site. The owner approved moving it to `chairside-site` on 15 December 2026, and it was moved the same day (see the deploy history below).
- **`preview.readchairside.com`.** Serves the same build, and also sends `X-Robots-Tag: noindex, nofollow` so search engines skip it. Every deploy updates both hostnames at once.
- **Three static-assets Workers.** `chairside-site` serves the website. On 15 December 2026, with the owner's yes, the earlier apex Worker and its `/admin/` and `/api/admin/` Cloudflare Access login were removed (those paths now get the site's 404 page), along with a leftover Cloudflare Pages project named `chairside-site` and the "Chairside Editors Only" Access rule, leaving no Pages projects on the account. Phase 4 added two separate static-assets Workers on 16 December 2026 (UTC) with the owner's yes: `chairside-edition`, uploaded empty on the route `readchairside.com/edition/*` for the signed edition file (below), and `chairside-editor`, deployed at `desk.readchairside.com` behind the "Chairside desk" Cloudflare Access application (see [editor-desk.md](editor-desk.md#hosting)).
- **`www`.** A zone redirect rule ("Canonical non-www redirect") sends `www.readchairside.com` to the same path on the apex with a 301, keeping the query string. It stays as it is.
- **Zone settings that must stay off.** Email address obfuscation, Rocket Loader and Web Analytics automatic setup all inject scripts, which the security policy blocks. All three were off on 15 December 2026.

### Deploying

There are two ways to deploy. Both build from a clean checkout of `main`, use the same pinned Wrangler and finish with `site/tool/check_live.sh`.

**From GitHub Actions.** Once the owner has added the `CLOUDFLARE_API_TOKEN` secret (see [setup/accounts.md](setup/accounts.md#phase-1-website)), run the "Website deploy" workflow from the Actions tab. It tests and builds the site, installs Wrangler from `edge/package-lock.json`, deploys, and checks the live headers on both hostnames. A deploy changes the public site at once.

**From a maintainer's machine or session.** Create an account-owned token with only Workers Scripts Write on the account, set to expire within a few hours. Keep it in a file readable only by you, never in the repository. Then:

```sh
dart run chairside_site:build
cd edge && npm ci
CLOUDFLARE_API_TOKEN="$(cat /path/to/token-file)" WRANGLER_SEND_METRICS=false npx wrangler deploy --config wrangler.jsonc
cd .. && bash site/tool/check_live.sh https://readchairside.com
bash site/tool/check_live.sh https://preview.readchairside.com
```

Delete the token file afterwards and let the token expire.

To roll back, redeploy an earlier commit the same way, or roll back the Worker's deployment in the Cloudflare dashboard. The site has no other copy to switch back to.

### Deploy history

| Date | Hostname | Worker version | Result |
| --- | --- | --- | --- |
| 2026-12-15 | preview.readchairside.com | `f856c0fa-c86c-4119-88be-d3a3329a11cb` (commit `adb6f06`) | First deploy, from a maintainer session with a three-hour token. `check_live.sh` passed: one security policy, all headers, noindex, no scripts, no cookies, 404 for unknown paths. In Chromium all three fonts loaded with no console errors. |
| 2026-12-15 | preview.readchairside.com | `7cdd27cc-07a8-40a5-9b91-c20166b174e2` (commit `d46ccfa`) | The working app preview. Same token as the first deploy, with its secret rolled first and the file deleted after. `check_live.sh` passed. In Chromium on the live hostname, with its real security policy, the preview worked through study notes, save, Filter, Clinic Visit Prep and the end card, with all three fonts loaded and no console errors or failed requests. |
| 2026-12-15 | readchairside.com | `7cdd27cc-07a8-40a5-9b91-c20166b174e2` (same build) | The switch, approved by the owner. The apex custom domain was moved from the earlier Worker to `chairside-site` in one API call (`override_existing_origin`), keeping its certificate, with no deploy. `check_live.sh` passed on both hostnames, including no `X-Robots-Tag` on the apex; `www` still redirects with a 301; in Chromium the home page and app preview worked with no console errors. |
| 2026-12-15 | Both | none | First run of the "Website deploy" workflow (run 49467332572). Failed at Wrangler's first request, before any change, because the repository secret held a token without Workers permissions. The owner replaced it. |
| 2026-12-15 | Both | `5fe5cdab-299e-4a8a-b340-7d50cded3f75` (commit `7b450c0`) | First deploy from GitHub Actions (run 49468540301), with the owner's `chairside-site-deploy` token. Live checks passed on both hostnames. |
| 2026-12-15 | Both | `fff1295c-1a02-49c7-824d-279dec62d936` (commit `6462231`) | Run 49554976034, after the deploy token was cut down to Workers Scripts Write alone with an expiry of 15 December 2027. Proves that permission is enough: the deploy, both custom domains and the live checks on both hostnames passed. |
| 2026-12-15 | Both | `c00be337-146c-4fe1-b03c-64e376e805f6` (commit `e0e7faf`) | Run 49570420975, approved by the owner: the app preview's end card now reads "Bring any questions to your care team." to match the app. 61 site tests and both live checks passed. |
| 2026-12-16 | Both | `a59a1900-a834-426e-aad1-dd6caa33baad` (commit `621d622`) | Run 49722330270, as part of the public launch work the owner asked for: the About, Corrections and Accessibility pages, the footer and credit line, the social card and touch icon, Organization microdata, keyword titles, and noindex with no canonical link on the 404 page. Launch switches left off (no App Store link or banner, no source link). 123 site tests and the live checks on both hostnames passed, including the two new images. |
| 2026-12-16 | Both | `45aecaf2-bd10-44ea-9f72-58ee1d1605a5` (commit `4c71794`, first pushed as `8cfeb29` and re-authored the same day) | Run 49735362187 (its record was deleted with the re-authoring; the deployed Worker version is unchanged), after the repository became public: `sourceRepositoryUrl` enabled in `site/lib/src/launch.dart`, adding the Open source section on `/about` and the "Source code" link in the footer (`appStoreId` stays null until the listing exists). 124 site tests and live checks on both hostnames passed. |
| 2026-12-16 | Both | `65d77563-52fb-48fa-a73d-e3ede3f43b0e` (commit `3eb28d9`) | [Run 49855369646](https://github.com/radiofreelove/chairside/actions/runs/49855369646) after PR #2 merged: updates `/support` comfort scaling copy ("add two more steps up" for 1.0x, 1.2x and 1.4x) and passes all live checks on both hostnames. |
| 2026-12-18 | Both | `a8b82fee-9fe8-4d2f-b7a0-6ec9305f0b1b` (commit `6e27cdc`) | [Run 50327160295](https://github.com/radiofreelove/chairside/actions/runs/50327160295) after PR #7 merged: refines the home page (hero key facts, subgrid-aligned ergonomics cards with display figures, hairline card borders, plain-text Clinic Visit Prep preview) and updates the script-free app preview (full-width primary Save pill and centered resting card with direct Clinic Visit Prep trigger when saved). 126 site tests and all live checks passed on both hostnames. |

To try the production headers locally: `cd edge && npm ci && npx wrangler dev --config wrangler.jsonc --local`, then open `http://127.0.0.1:8787`. Restart it after each build, because it keeps the list of files it saw at start.

## Security headers

`edge/_headers` sends these on every response:

```text
Content-Security-Policy: default-src 'none'; script-src 'none'; style-src 'self'; img-src 'self'; font-src 'self'; manifest-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'; object-src 'none'; upgrade-insecure-requests
Strict-Transport-Security: max-age=31536000; includeSubDomains
X-Content-Type-Options: nosniff
X-Frame-Options: DENY
Referrer-Policy: no-referrer
Permissions-Policy: accelerometer=(), camera=(), display-capture=(), geolocation=(), gyroscope=(), magnetometer=(), microphone=(), payment=(), usb=()
Cross-Origin-Opener-Policy: same-origin
Cross-Origin-Resource-Policy: same-origin
```

Only the `/*` rule sets these. When several rules match a path, Cloudflare sends the headers of all of them, so a second rule with its own policy would send two policies, and browsers enforce every policy they receive. Narrower rules therefore add only caching: a year (immutable) for `/assets/*` and 30 days for `/fonts/*`.

The HSTS `preload` directive is left out until the owner agrees, because preload is hard to undo. The zone's own HSTS setting is also on, with the same values.

### The edition file

The edition is not part of the site build. A second Worker, `chairside-edition` (`edge/edition/wrangler.jsonc`), serves only `/edition/v1/latest.json`, from static assets with no script. It answers on the route `readchairside.com/edition/*`; on the same hostname a Worker route takes precedence over a custom domain, so every other path still reaches the website. The publish job deploys it with each new edition (see [editor-desk.md](editor-desk.md#publish-job)), so:

- publishing an edition never redeploys the website, and never puts unreviewed site changes live;
- deploying the website never touches the edition, so it cannot drop or roll back what readers get.

`edge/edition/_headers` sends `Cache-Control: public, max-age=300`, a policy that allows nothing to run (`default-src 'none'`), HSTS, `nosniff`, `no-referrer` and `X-Frame-Options: DENY`. Workers static assets sets `Content-Type: application/json` from the file name. No cookies are set. Any other path under `/edition/` is a plain 404.

The route is set up once, outside Wrangler, because the deploy token may upload Workers but not change routes (see [setup/accounts.md](setup/accounts.md)). Until it exists, or before the first edition, the address answers 404 and the app shows that no edition is available yet.

## No tracking

No analytics, tag managers, embedded media, third-party fonts, cookie banners (there are no cookies to consent to) or external requests of any kind. Every page, stylesheet, font and image comes from readchairside.com. What a visitor types in the app preview's text areas stays in the page: they are not inside a form, and the security policy (`form-action 'none'`) would block a submission anyway. Cloudflare's own request logs are the only record of visits. As the privacy page says, Cloudflare shows overall traffic totals, and they are never used to identify, follow or profile anyone; no analytics product reads them.

## Checks

| Check | Where | Runs |
| --- | --- | --- |
| No script tag, no `javascript:` URL, no inline style or event handler, no `<style>` element, on any page | `site/test/site_test.dart` | CI, every push |
| Language, title, description, canonical link (none, and `noindex`, on the not-found page), viewport; one `h1`; no skipped heading levels; header, navigation, main and footer landmarks; skip link first | `site/test/site_test.dart` | CI |
| Social card and touch icon tags on every page, with the right sizes and no transparency; `Organization` microdata; the Apple credit line; a home title that says "cancer research news" in at most 60 characters; the footer links every footer page | `site/test/site_test.dart` | CI |
| All three launch states: before launch, no Smart App Banner and no App Store or GitHub links; current launch (`sourceRepositoryUrl` set); after full launch, the banner on every page, the listing linked from home and support, the source linked from about and the footer, and the house style still holds | `site/test/site_test.dart` | CI |
| The corrections log: dates, newest first, the language rules and the 80-word limit on every note | `site/test/site_test.dart` | CI |
| Every internal link, anchor and resource resolves; no external reference except the canonical link, the current `Launch` links, and the sample stories' `https://doi.org/` links (links only, never resources) | `site/test/site_test.dart` | CI |
| Every form control has one visible label or an `aria-label`, never two labels; every radio and checkbox sits in a fieldset with a legend; no duplicate ids | `site/test/site_test.dart` | CI |
| One security policy that forbids scripts; the other security headers; noindex only on the preview hostname | `site/test/site_test.dart` and the CI build step | CI |
| Visible text: no exclamation marks, no en or em dashes, no curly quotes, no banned hype words (the editorial standards page is exempt from the word list because it lists the words) | `site/test/site_test.dart` | CI |
| Website palette contrast, no pure white, nothing past the blue ceiling | `site/test/site_test.dart` | CI |
| Sample stories: the editorial word, sentence, language and headline rules from `chairside_rules`, a DOI source link, and a filter that exists | `site/test/site_test.dart` | CI |
| The app preview shows every fixed app string from `AppCopy` word for word (except the network messages, which a preview never needs), and its filter matches `FeedFilter.choices` | `site/test/site_test.dart` | CI |
| axe-core accessibility rules on every page, at 1280 and 320 px wide; on the home page it also clicks through the app preview (comfort settings, study notes and card actions, next card and the end card, each sheet, Saved and an empty topic), checks what shows and hides at each step, and runs axe again; no horizontal overflow | `tools/site_a11y` | CI |
| Headers, status codes, no scripts and no cookies on a deployed hostname; noindex on the preview hostname and nowhere else | `site/tool/check_live.sh` | After each deploy |

The accessibility check loads axe-core into each page with the policy bypassed for the test only. It exits with a failure on any violation, and lists any result that needs a person to review. One such result is expected: with Clinic Visit Prep scrolled, axe cannot read the background behind the sheet's sticky header, which is the solid sheet color.
