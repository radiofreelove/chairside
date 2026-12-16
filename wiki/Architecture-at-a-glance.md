# Architecture at a glance

Four parts: a reader app that only reads, a static website that also serves the app its edition, a private editorial desk, and a nightly pipeline. People touch the system in exactly two places: the editor deciding in the desk, and a reader's device fetching the edition.

```mermaid
flowchart LR
  sources["Public sources"] --> pipeline["Pipeline<br/>Dart CLI on GitHub Actions"]
  pipeline <--> gemini["Gemini API<br/>public text only,<br/>spend guard"]
  pipeline --> desk[("Desk<br/>Supabase Postgres")]
  editor["The Editor<br/>Flutter web,<br/>behind Cloudflare Access"] <--> desk
  desk --> publish["Publish job<br/>re-check, sign, deploy"]
  publish --> edition["readchairside.com/edition<br/>static signed file"]
  edition --> app["Chairside app<br/>iPhone and iPad"]
```

| Part | Built with | Where |
| --- | --- | --- |
| Reader app | Flutter with `cupertino_ui` | `apps/reader` (Phase 5) |
| Website | Jaspr static generation, zero JavaScript | [`site`](../site) |
| Hosting | Three Cloudflare Workers serving static files | [`edge`](../edge) |
| Edition format and signature check | Dart | [`packages/chairside_model`](../packages/chairside_model) |
| Editorial rules, scoring and edition assembly | Dart | [`packages/chairside_rules`](../packages/chairside_rules) |
| Gemini client and spend guard | Dart, REST | [`packages/chairside_gemini`](../packages/chairside_gemini) |
| Pipeline, publish job, weekly sweep | Dart command line on GitHub Actions | [`tools/pipeline`](../tools/pipeline) |
| Desk database | Supabase Postgres with row-level security | [`supabase`](../supabase) |
| The Editor | Flutter web | [`apps/editor`](../apps/editor) |

## Three ideas that shape it

**One Dart codebase for the rules.** The pipeline, the Editor, the publish job and the app all import the same packages, so a rule is written once and cannot drift between the place that writes a story and the place that reads it ([decision 0001](../docs/decisions/0001-dart-pub-workspace.md)).

**A signed static file instead of an API.** The app needs no server, sends no identifiers, survives outages and cannot be fed a forged edition, because it verifies an Ed25519 signature on the device ([decision 0002](../docs/decisions/0002-static-signed-edition.md)).

**Least privilege everywhere.** The pipeline's database role can only write drafts. The publisher's role can only mark an edition published or failed. The editor needs Cloudflare Access, an email link and an authenticator code, and row-level security checks the second factor on every read and write. The deploy token can only upload Workers.

More: [architecture.md](../docs/architecture.md), the [decision records](../docs/README.md#decisions) and [privacy-and-security.md](../docs/privacy-and-security.md).
