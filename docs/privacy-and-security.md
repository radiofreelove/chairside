# Privacy and security

Chairside collects nothing about its readers. This page shows what that claim rests on, what could go wrong anyway, and which secrets exist.

The promise to readers is the [privacy policy](https://readchairside.com/privacy). Report a security problem in private, as [SECURITY.md](../SECURITY.md) describes.

## What "Data Not Collected" rests on

Apple counts data as collected when it leaves the device in a way that lets the developer or a partner read it for longer than answering the request takes ([App privacy details](https://developer.apple.com/app-store/app-privacy-details/), checked 2026-12-23). Chairside stays below that line by how it is built:

| Fact | Where to see it |
| --- | --- |
| The app sends one kind of request, a `GET` for one fixed address. It has no parameter, no cookie, no account, and no header of its own, and it follows no redirect. | [`EditionFetcher.swift`](../ios/Chairside/Services/EditionFetcher.swift), tested in [`EditionDeliveryTests.swift`](../ios/Chairside/Tests/EditionDeliveryTests.swift) |
| Every reader gets the same file, so the request does not say what someone wants to read. | [Edition format](edition-format.md) |
| Topics, saved stories, questions, notes, and nods stay in the app's own storage. | [`LocalStore.swift`](../ios/Chairside/Services/LocalStore.swift) |
| There is no code from other companies in the app, and no analytics, ads, or crash reporter. | [`project.yml`](../ios/project.yml), [`PrivacyInfo.xcprivacy`](../ios/Chairside/Resources/PrivacyInfo.xcprivacy) |
| The app never asks the system for things that could tell one device from another, such as the time of its last start or its free space. The only call for which Apple wants a reason is the one that keeps the app's own settings. | [`check_release.sh`](../ios/check_release.sh) looks inside every finished app |
| The website has no scripts, cookies, or forms, and the browser is told to refuse all of them. | [`site_headers`](../edge/site_headers) |
| The pipeline has no way to receive anything from readers. | [Autonomous pipeline](autonomous-pipeline.md) |

A check fails when a tracker, an analytics tool, or a script appears in the repository: `dart run chairside_engine check zero_banned_vendors_and_secrets`.

What remains is what every download has. Cloudflare sees the IP address that it sends the file to. iOS adds the version of the app and the language to the request. Apple shows totals from the App Store.

## Threats

| Threat | What stops it | What is left |
| --- | --- | --- |
| Someone changes the edition on the server or on the way | Ed25519 signature, checked before the content is read | Readers get no news until the good file is back |
| Someone serves an old edition again to hide a correction | The app refuses anything older than what it has accepted | A new device accepts the old file until it sees a newer one |
| The signing key leaks | A second key is trusted from the start | Until readers update, their app also trusts the leaked key. [Operations](operations.md#5-the-signing-key-leaked) has the plan. |
| A model invents a fact | 58 rules, word-for-word quotes, two auditors from other makers | A wrong statement that matches the numbers. [What code cannot check](editorial-rules.md#what-code-cannot-check). |
| A source hides instructions for the models | Text is escaped and fenced. Models have no tools. Their answers must fit a fixed form and the source. | A misleading but accurate card |
| A link in a feed points into a private network | [`safe_http.dart`](../packages/chairside_engine/lib/src/http/safe_http.dart) accepts only public addresses, `https`, and port 443, and checks every redirect again | None known |
| A loop or a mistake spends money | [Four caps](spending-caps.md), written down before each call | $0.75 a day and $15 a month |
| The Gemini key leaks | It stands only in one environment and goes only into a header. Google's cap ends at $20 a month. | Up to that cap, plus about 10 minutes of delay |
| A Cloudflare token leaks | Two tokens with few rights that end after a year | The website could be changed until someone notices. An edition without a signature reaches nobody. |
| A package or a GitHub Action turns bad | One lock file with hashes, installed as written. Actions are pinned to a commit. The app uses no packages at all. | A bad update that a review misses |
| A pull request tries to read secrets | Secrets belong to environments that only `main` can use. Workflows never check out code from a pull request with secrets. | None known |
| Someone picks up a reader's unlocked phone | A quiet name and icon, no notifications | They can open the app and read the notes |

## Secrets

Secrets exist only in GitHub environments and in the owner's password manager. They never go into a file, an issue, a log, or a chat.

| Environment | Secret | What it can do |
| --- | --- | --- |
| `site` | `CLOUDFLARE_API_TOKEN` | Publish static files |
| `publish` | `CLOUDFLARE_API_TOKEN` | Publish static files, use the database, call the auditors |
| `publish` | `GEMINI_API_KEY` | Call Gemini in one project |
| `publish` | `EDITION_SIGNING_KEY` | Sign editions. This is the one that matters most. |
| `ios-release` | `APPLE_CERTIFICATE_P12`, `APPLE_CERTIFICATE_PASSWORD`, `APPLE_PROVISIONING_PROFILE` | Sign the app |
| `ios-release` | `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY` | Manage the app in App Store Connect. The release job only uploads builds. |

Cloudflare's permission for publishing covers every Worker in the account. So the token for the website could also replace the edition file, but without the signing key no app would accept it.

A secret reaches only the one step that needs it, never a whole job. [`workflows_test.dart`](../packages/chairside_engine/test/docs/workflows_test.dart) checks that. A workflow that starts another one names the single secret it hands over. The Gemini key goes into the header `x-goog-api-key` and never into an address, because addresses end up in logs.

GitHub scans every push for known kinds of secrets. Our own check looks for private keys, tokens, and `.env` files on top of that.

## What the pipeline keeps

The database holds public facts: which studies were read, what was decided, what each call cost, and every signed edition. Source text that is not in the public domain is deleted 14 days after the decision about it. Google keeps requests for 55 days to detect misuse, as [How Chairside uses AI](ai-use.md#what-the-companies-keep) explains.

Issues, logs, and error messages never carry source text, drafts, or keys.

## Email

Mail to `editorial@readchairside.com` goes to the owner. It is used to answer and to fix errors, and it is deleted on request.
