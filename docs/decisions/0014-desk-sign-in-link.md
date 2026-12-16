# 0014: The desk signs in with Supabase's standard email link, then TOTP

- Status: accepted
- Date: 2026-12-16

## Context

The Editor first signed in to the desk with a 6-digit email code from Supabase Auth, then an authenticator code (TOTP). Supabase puts the code in the email only when the Magic Link template includes `{{ .Token }}`. Its standard template holds a link and no code.

On 16 December 2026 the owner could not edit the Magic Link template of the `chairside-desk` project: Supabase lets new free-plan projects edit email templates only after a custom SMTP service is set up. A custom SMTP service means a new outside account and, for most providers, a new cost or a new party that sees desk email. The owner asked for the least work possible.

## Decision

- The Editor asks Supabase Auth for a sign-in link (`signInWithOtp` with `emailRedirectTo` set to the Editor's own origin, and sign-ups still refused). Supabase's standard email carries the link.
- The link opens the Editor in a new tab with the session in the address fragment (implicit flow). Before the app starts, the Editor reads that address once and removes the fragment from the address bar and the tab's history. It then finishes the session with `getSessionFromUrl`, keeps it in the tab's `sessionStorage` as before, and asks for the authenticator code.
- A link that has expired or was already used returns with an error in the fragment; the Editor says so in plain words and offers a new link.
- Supabase Auth's Site URL is `https://desk.readchairside.com`, so the desk accepts that address as the place to return to.

## Consequences

- No template change, SMTP service or new account is needed.
- The second factor and the row-level security checks are unchanged: every read and write still needs `aal2` and a row in `editors`.
- The link must be opened in the browser that already passed Cloudflare Access. A browser without an Access session would send the link through the Access login, which drops the fragment, and the editor would need a new link. The Editor's screen says to open the link on the same device and in the same browser.
- The session tokens pass through the address bar for a moment. The Editor clears them before it draws anything, the Editor's `Referrer-Policy` is `no-referrer`, and fragments never reach a server.
- Supabase's built-in mail still sends only a few messages an hour, and only to members of the project's organization.

## Alternatives considered

- A custom SMTP service so the template can show the code: new account, setup work and possibly a cost, for no gain in security.
- The PKCE flow (`?code=` in the query): the code verifier would have to survive in `localStorage` between the tab that asked and the tab the link opens, against the rule that desk sessions live only in the tab.
- Moving to a paid Supabase plan: a cost the owner has not approved.
