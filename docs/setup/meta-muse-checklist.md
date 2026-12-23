# Checklist for the account setup

Meta Muse set up Cloudflare and GitHub in December 2026 from the owner's plan. This is the same list as a checklist. Use it to look over the settings, or to set up a copy of the project under another name.

It never touches a key. Tokens are shown once, on the screen of the owner, who pastes them into GitHub.

## Cloudflare

- [ ] The free account holds the domain `readchairside.com`
- [ ] A redirect rule sends `www.readchairside.com` to `readchairside.com` with status 301
- [ ] Email Address Obfuscation is off
- [ ] Rocket Loader is off
- [ ] The automatic setup of Web Analytics is off
- [ ] The Worker `chairside-site` has the custom domains `readchairside.com` and `preview.readchairside.com`
- [ ] The Worker `chairside-edition` has the route `readchairside.com/edition/*`
- [ ] One D1 database is called `chairside-state`, in Eastern North America
- [ ] The token `chairside-site-deploy` can edit Workers scripts and nothing else, and ends after a year
- [ ] The token `chairside-daily-engine` can edit Workers scripts and D1, can read and edit Workers AI, and ends after a year

## GitHub

- [ ] `radiofreelove/chairside` is public, under the MIT license, and shares no history with an older project
- [ ] The environments `site`, `publish`, and `ios-release` allow only the branch `main`
- [ ] The variables from [Accounts](accounts.md#3-github) exist, and `AUTOPUBLISH_ENABLED` is `false`
- [ ] Private vulnerability reporting, Dependabot alerts, Dependabot security updates, secret scanning, and push protection are on
- [ ] Workflows get read permissions by default
- [ ] The wiki is on, only people with write access can edit it, and it has a first page
- [ ] The rules for `main` ask for a pull request, a linear history, and passing checks

## Report

Report the account id, the database id, and which settings are done. Never report a token. Delete nothing without the owner's answer to one question about exactly that thing.

## Look over it without changing anything

```sh
dig +short readchairside.com
curl -sI https://www.readchairside.com | grep -i "^location"
curl -s https://readchairside.com | grep -c "<script"
```

The second command prints the address without `www`. The third prints `0`.
