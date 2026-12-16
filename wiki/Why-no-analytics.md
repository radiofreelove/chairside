# Why no analytics

Chairside's readers are people in cancer treatment and their families. What they read about, which cancer they filter for and what they save for their oncologist is health information. The safest way to protect it is never to have it.

## What the app does instead

- **One request.** The app fetches one public, signed file, the same URL with no parameters for every reader. Nothing in the request says who you are or what you read.
- **Everything else stays on the device.** Topics, saved stories, questions, visit notes and settings are stored locally and never sent anywhere.
- **No accounts, analytics, advertising, attribution, crash reporting, remote configuration or push notifications.** A repository check fails the build if any such SDK is added.
- **No AI sees reader data,** because there is none outside the device.

The App Store privacy label will read Data Not Collected. Apple says data processed only on the device is not collected, and data used only to serve a request in real time is not collected either. The edition request carries the IP address every web request carries, which Cloudflare needs to send the file back; Chairside does not use Cloudflare's logs to identify, count or profile anyone.

## The website

readchairside.com sets no cookies, runs no JavaScript (its security policy forbids it), loads nothing from other sites and has no analytics. The working preview of the app on the home page is built from HTML form controls and CSS.

## What it costs Chairside

No per-reader numbers, no funnels, no A/B tests and no crash reports. Chairside learns how it is doing from the aggregate download figures App Store Connect gives every developer, the overall traffic totals Cloudflare's dashboard shows for the website (never the edition file's requests), and what readers choose to write to editorial@readchairside.com. That is a deliberate trade.

More: [privacy-and-security.md](../docs/privacy-and-security.md) and the [privacy page](https://readchairside.com/privacy).
