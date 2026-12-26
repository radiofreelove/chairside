# Website

[readchairside.com](https://readchairside.com) explains what Chairside is, how stories are made, and what has been corrected. It is plain HTML and CSS. There is no script on any page, and the browser is told to refuse all of them.

The website in this repository has not been published yet.

## Pages

| Address | What it is for |
| --- | --- |
| `/` | What Chairside is, with a phone to try out |
| `/editorial-standards` | The method, the limits, the models, and the review of 30 stories |
| `/corrections` | Every correction and retraction, from [`corrections.json`](../config/corrections.json) |
| `/privacy` | The privacy policy for the app, the website, and the pipeline |
| `/accessibility` | What works, what is not tested, and how to report a barrier |
| `/support` | Help with the app |
| `/about` | Who is behind it |
| Anything else | A page that says so, with status 404 |

There are also `robots.txt`, `sitemap.xml`, and `/.well-known/security.txt`.

## How it is built

[Jaspr](https://jaspr.site) turns Dart components into HTML. Numbers on the pages, such as the count of rules or the spending caps, come from the same constants that the pipeline uses. The sample stories run through the same 58 rules as real ones.

The phone on the front page reacts to presses without a script. Fragment links with `:target` turn the page, radio buttons and checkboxes hold the remaining state, and the CSS selector `:has()` shows the right colors, filters, and size.

- **CSS:** one file with a name made from its content, such as `/assets/styles.0123456789ab.css`. A browser may keep it for a year.
- **Fonts:** three WOFF2 files with the characters that Chairside uses, served from our own domain.
- **Same input, same bytes.** Building twice gives identical files, so an upload without changes sends nothing.

```sh
dart run chairside_site            # writes build/site
dart test apps/chairside_site      # reads every built page
python3 -m http.server --directory build/site
```

## What the tests check

Every page has one main heading, a language, a description, a working outline, and labels on every control. Every link leads somewhere. No page has a script, an inline style, a form, or anything from another server. Colors meet their contrast floors, and controls, focus outlines, and inline drawings keep system borders and contrast when forced colors (Windows High Contrast Mode) are active. The text follows the [house style](../CONTRIBUTING.md#writing).

## Headers

[`edge/site_headers`](../edge/site_headers) sets them. The important one begins with `default-src 'none'; script-src 'none'`. Everything that is not named is refused, including frames, forms, and connections. Others switch off referrers and force `https`.

## Publishing

[`site-deploy.yml`](../.github/workflows/site-deploy.yml) tests, builds, and publishes the website from `main`. It runs when someone starts it, and also after every merge once the repository variable `SITE_AUTODEPLOY_ENABLED` is `true`. Before publishing, both `site-deploy.yml` and [`publish-corrections.yml`](../.github/workflows/publish-corrections.yml) hash every file in `build/site` in deterministic `LC_ALL=C` order into `build/site-manifest.sha256`, write the file count and manifest SHA-256 digest to the workflow summary, and generate a signed GitHub build provenance attestation with a commit-pinned `actions/attest-build-provenance` step.

`dart run chairside_engine deploy-site` does the work:

1. It refuses a build with a script in it, or with header rules that differ from `edge/site_headers`.
2. It reads the live edition and refuses to go on if that edition holds a correction or retraction that the website would leave out.
3. It asks Cloudflare which files are new, sends only those, and switches all pages at once. The hashes use BLAKE3, in Dart. There is no Node.js in the project.
4. It reads every page back from `readchairside.com` and `preview.readchairside.com`. Each has to match the build byte by byte, with every header, no script, and no cookie.

The last step also notices when a Cloudflare setting adds a script. [Accounts](setup/accounts.md#2-cloudflare) lists the settings that must stay off.

`security.txt` carries an end date one year after the build, so the website has to be published at least once a year.
