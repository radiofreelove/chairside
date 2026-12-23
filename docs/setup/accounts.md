# Accounts

What the owner sets up once. It takes about an hour, most of it waiting. Keys go straight from the place where they are made into GitHub and into your password manager, never into a chat, an email, or a file in this repository.

The state of each part is in the [roadmap](../roadmap.md#changes-to-accounts-and-services).

## 1. Google AI Studio

1. Sign in to [AI Studio](https://aistudio.google.com) with the personal account that holds the Google AI subscription.
2. Claim the monthly credits, and switch on that future credits are applied by themselves.
3. Use a project that nothing else uses. Chairside runs in `gen-lang-client-0965078933`.
4. Choose the paid tier. Buy the smallest prepaid balance, which is usually $5. **Leave auto-reload off.**
5. Set the monthly spend cap of the project to $20.
6. In the Google Cloud console, add budget emails at $5, $10, $15, and $20.
7. Create an API key and restrict it to the Gemini API. The console may call it "Gemini API" or "Generative Language API", depending on the kind of key.
8. Set the limit of requests to 15 a minute.
9. Keep the key in your password manager until step 5.

## 2. Cloudflare

The free plan is enough. Meta Muse went through this with its [checklist](meta-muse-checklist.md).

1. The domain `readchairside.com` is on the account, and `www` redirects to it.
2. Three settings stay **off**, because each adds a script to the pages: Email Address Obfuscation, Rocket Loader, and the automatic setup of Web Analytics.
3. Two Workers exist: `chairside-site` for `readchairside.com` and `preview.readchairside.com`, and `chairside-edition` for `readchairside.com/edition/*`.
4. One D1 database exists: `chairside-state`. The first run creates its tables.
5. Two API tokens exist, each valid for one year:

   | Token | Rights | Goes to the environment |
   | --- | --- | --- |
   | `chairside-site-deploy` | Workers Scripts: Edit | `site` |
   | `chairside-daily-engine` | Workers Scripts: Edit, D1: Edit, Workers AI: Read and Edit | `publish` |

   Cloudflare asks for both rights to Workers AI when a token is made by hand ([guide](https://developers.cloudflare.com/workers-ai/get-started/rest-api/), checked 2026-12-23). If the first live test says that an auditor refused the token, look here first.

   Since September 2026 a token can also be limited to [one single Worker](https://developers.cloudflare.com/workers/authorization/workers/) with the role Editor. That is stricter than Workers Scripts: Edit and worth using when the tokens are replaced. Nobody has tried it with Chairside yet.

## 3. GitHub

1. Three environments exist under **Settings, Environments**: `site`, `publish`, and `ios-release`. Each allows deployments from `main` only.
2. These variables exist under **Settings, Secrets and variables, Actions**:

   | Variable | Value |
   | --- | --- |
   | `AUTOPUBLISH_ENABLED` | `false` until phase 4 is signed off |
   | `CLOUDFLARE_ACCOUNT_ID` | The id of the account |
   | `CLOUDFLARE_D1_DATABASE_ID` | The id of the database |
   | `GEMINI_DAILY_HARD_CAP_MICRO_USD` | `750000` |
   | `GEMINI_MONTHLY_HARD_CAP_MICRO_USD` | `15000000` |
   | `GEMINI_MONTHLY_WARN_MICRO_USD` | `12000000` |
   | `SITE_AUTODEPLOY_ENABLED` | `true` after the first deployment of the website, if every merge should update it |

3. Under **Settings, Actions, General**, workflows get read permissions by default.
4. Private vulnerability reporting, Dependabot, secret scanning, and push protection are on.
5. The rules for `main` ask for a pull request, a linear history, and the check **All checks**, and they forbid force pushes and deletion.
6. The wiki is on, and only people with write access can edit it.
7. These labels exist, because the issue forms use them: `bug`, `rules`, `a11y`, `release-blocker`, `operations`, `spend`, and `task`. The pipeline creates its own labels.

## 4. Make the signing keys

You need OpenSSL 3. On a Mac, install it with `brew install openssl@3` and use the full path that Homebrew prints, because the built-in `openssl` is a different program.

Work in a folder that no backup or cloud service copies. On Linux, `/dev/shm` exists only in memory:

```sh
mkdir -p /dev/shm/chairside-keys && chmod 700 /dev/shm/chairside-keys
cd /dev/shm/chairside-keys
openssl genpkey -algorithm ED25519 -out chairside-2027-01.pem
openssl genpkey -algorithm ED25519 -out chairside-2027-02.pem
```

Print the public halves. Each is one line of 44 characters:

```sh
openssl pkey -in chairside-2027-01.pem -pubout -outform DER | tail -c 32 | base64
openssl pkey -in chairside-2027-02.pem -pubout -outform DER | tail -c 32 | base64
```

1. Save **both** `.pem` files in your password manager, and one more copy offline. Without them nobody can publish an edition.
2. Hand over **only** the two public lines. They go into [`config/edition_keys.json`](../../config/edition_keys.json) in place of the placeholders, and their ids leave the list `placeholder_key_ids`. Then `dart run chairside_engine codegen` carries them into the apps.
3. When both files are saved, delete the folder. On Linux: `shred -u /dev/shm/chairside-keys/*.pem && rm -r /dev/shm/chairside-keys`

## 5. Paste the secrets

Open **Settings, Environments** on GitHub and add each secret there. Do not use the page for repository secrets.

| Environment | Secret | Value |
| --- | --- | --- |
| `site` | `CLOUDFLARE_API_TOKEN` | The token `chairside-site-deploy` |
| `publish` | `CLOUDFLARE_API_TOKEN` | The token `chairside-daily-engine` |
| `publish` | `GEMINI_API_KEY` | The key from step 1 |
| `publish` | `EDITION_SIGNING_KEY` | The whole text of `chairside-2027-01.pem`, with its first and last line |

## 6. The first live test

After the first merge into `main`, open **Actions, Daily edition, Run workflow** and choose `smoke`. It makes one tiny call to each service and costs less than half a cent. It also says whether the signing key belongs to a public key that the apps trust.

Then choose `intake-only`, which reads all sources without calling a model, and `shadow`, which does everything except publish.

## 7. Apple

Needed for phase 5 and 6. See [App Store](../app-store.md#steps-to-a-release).

1. Join the Apple Developer Program for $99 a year.
2. Register the bundle id `com.readchairside.app` and create the app in App Store Connect.
3. Create an API key for App Store Connect with the role App Manager, and a certificate for distribution.
4. Paste them into the environment `ios-release`. [App Store](../app-store.md#steps-to-a-release) names each secret.
