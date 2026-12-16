# Frequently asked questions

The hard questions people ask about Chairside, answered plainly. Each answer links the page or code that backs it up. If your question is not here, [SUPPORT.md](../SUPPORT.md) says where to ask.

## Trust and accuracy

### Isn't AI-written health news exactly the problem?

Unchecked AI-written health news is. Chairside's design starts from the assumption that the model will sometimes be wrong. The model only drafts, from the source's own public text. Deterministic code then checks every number, unit, endpoint, comparison and survival claim against that source, and a person reads every draft beside its source and approves, edits or rejects it. Nothing reaches readers without that approval, and the publish job runs every check again before signing. See [ai-use.md](ai-use.md).

### Who is the editor, and why should I trust one person who is not a clinician?

Chairside is run by one independent editor, who is not a doctor, nurse or pharmacist, and says so on the [About page](https://readchairside.com/about). The method does not ask you to trust their clinical judgment. It limits what a story may say to what the source says, checks that in code, links the source so you can read it, and sends every reader back to their care team for anything about their own treatment. Stories report what a regulator decided or what a study found; they do not interpret it for an individual.

### What do the code checks miss?

They check that a draft matches its source; they cannot judge the source. A well-grounded summary of a weak study is still a summary of a weak study, which is why stories state the evidence stage, the study design and a limit, and why the scoring gate demands strong evidence before a story can be approved (see [the gate](editorial-rules.md#the-gate)). The checks also cannot tell whether a summary that matches the source leaves out something important. That is the editor's job. And the checks match words and numbers, so a sentence can be misleading in ways no pattern catches; the fact-check pass and the editor are there for that.

### How do you know the checks themselves work?

Every rule has passing and failing test cases in [`packages/chairside_rules/test`](../packages/chairside_rules/test), and `rule_coverage_test.dart` fails if any rule lacks either. The same rule code runs in the pipeline, in the Editor while the editor types, and in the publish job, so there is one implementation to test. You can try them on your own sentence with `dart run packages/chairside_rules/bin/check.dart --source source.txt "Your sentence."`, which needs no key or network. If you find a sentence that should fail and does not, that is a bug worth reporting: open a rule gap issue with the sentence and the source text.

### What happens when a story is wrong?

It is corrected or retracted openly. A correction adds a dated note to the story; a retraction removes it from the next edition and tells the app to remove it from readers' saved lists with a short explanation. Every correction and retraction is listed on the [corrections page](https://readchairside.com/corrections). A weekly job re-checks published sources for retractions and trial status changes and puts anything it finds in front of the editor. See [editorial-rules.md](editorial-rules.md#corrections-and-retractions) and [operations.md](operations.md).

### Why not just link to the papers?

Every story does link its primary source. But most people in treatment will not read a trial abstract on a phone during an infusion, and the press coverage that does reach them tends toward hype. A short, plain, checked summary with the source one tap away serves both the reader who wants the gist and the one who wants to check.

### Why only six stories, and why does it end?

Because the reader is tired, and an endless feed is designed to keep people scrolling rather than to inform them. Six keeps an edition short enough to finish in one sitting and small enough for one person to review carefully every day. Two of the six slots are held for supportive care (living with treatment, not only new drugs) whenever approved supportive-care stories are waiting. When the edition ends, it says so: "You're all caught up for today. Rest easy."

## Privacy

### "Data Not Collected" is a strong claim. How can I check it?

The app makes one network request, a plain `GET` of `https://readchairside.com/edition/v1/latest.json`, identical for every reader, with no query string, no cookies and no identifiers. Everything else (topics, saved stories, questions, notes, settings) stays on the device. You can watch the traffic with any proxy once the app ships. In the repository, a check fails the build if an analytics, advertising, attribution or crash-reporting SDK is added (`tools/repo_check`), and the app's privacy manifest will declare no collected data types (the app is built in Phase 5). See [privacy-and-security.md](privacy-and-security.md).

### But Cloudflare sees my IP address.

Yes. Every web request carries an IP address, and the host needs it to send the file back. Apple's definition of "collected" excludes data used only to serve the request in real time. Chairside does not use Cloudflare's logs to identify, count or profile readers, and the request is the same for everyone, so it reveals nothing about what you read or save. See [privacy-and-security.md](privacy-and-security.md#why-the-app-store-label-is-data-not-collected).

### No analytics at all? How will you know if anyone uses it?

From the aggregate download figures App Store Connect gives every developer, and from the overall traffic totals Cloudflare's dashboard shows for the website, as the [privacy page](https://readchairside.com/privacy) says. Nothing per reader, nothing from the edition file's requests, and nothing added to the app or site to measure it.

### Why no notifications, accounts or sync?

Each one needs either a server that knows something about the reader or a channel back to them. Without them, there is nothing to leak, subpoena, sell or breach. The cost is that saved stories live on one device; the app's visit list can be shared or printed instead.

## Engineering choices

### Why is the edition a signed static file instead of an API?

A static file needs no server of its own, holds no keys, cannot identify a reader, survives back-office outages (readers keep the last edition, clearly dated) and costs nothing to serve. Signing it with Ed25519 means its integrity does not depend on the host: the app rejects any file that was not signed by a trusted key. You can [verify an edition yourself](verify-an-edition.md). See [decision 0002](decisions/0002-static-signed-edition.md).

### Why Flutter for an app that only runs on iPhone and iPad?

So that the rules, the edition format and the signature check are one Dart codebase shared by the app, the pipeline, the Editor and the publish job. A rule is written once, tested once, and cannot drift between the place that writes a story and the place that reads it. The app uses Apple-style widgets from the `cupertino_ui` package, Apple's accessibility signals and bundled fonts. See decisions [0001](decisions/0001-dart-pub-workspace.md), [0006](decisions/0006-iphone-and-ipad-us-only.md) and [0007](decisions/0007-cupertino-ui-package.md).

### Why no Android?

Scope. One person maintains this, App Review is the one store process to get right, and many readers use an iPad in the chair. The shared Dart core would make another platform possible later; nothing is planned.

### Why Gemini?

Price and batch processing. The nightly jobs run as batch calls at half price, and the whole month is projected at about $4 to $13. The client is a small REST client in this repository with a spend guard in front of every call, so changing providers would mean replacing one package. See [decision 0005](decisions/0005-gemini-with-spend-guard.md) and [costs.md](costs.md).

### What stops a malicious source from instructing the model?

Source text is XML-escaped and wrapped in a labeled block that the prompt calls untrusted data, and since every `<` and `>` is escaped, nothing inside can close the block. The model's output can only fill fixed JSON fields; it cannot choose a URL, a source or an action. Every number and comparison must be found in the source by code, and a person approves every story. See [editorial-pipeline.md](editorial-pipeline.md#prompt-injection-defenses).

### Why does the website have no JavaScript?

It does not need any, and a strict `script-src 'none'` policy removes a whole class of attacks and tracking. Even the interactive app preview on the home page is built from HTML form controls and CSS. See [decision 0003](decisions/0003-jaspr-static-site.md) and [website.md](website.md).

## The project

### Is this medical advice?

No. Chairside is educational news about research and regulatory decisions. It cannot tell anyone what a study means for them, and every edition points readers back to their care team.

### Who pays for it, and what is the catch?

The editor pays the running costs, which are a few dollars a month plus Apple's $99 a year (see [costs.md](costs.md)). There is no advertising, sponsorship, paid tier, data sale or mailing list. There is no catch to find in the code either: it is all here.

### Can I run Chairside for another field, or another language?

The code is MIT-licensed, so yes, under a different name and icon (the Chairside name and app icon are not covered by the code license). The wiki page [Run it yourself](../wiki/Run-it-yourself.md) lists what you would change: the source list, the cancer tags, the prompts and the rules that are specific to oncology.

### Was this written with AI?

The stories are drafted by a model and approved by a person, as described above. Much of the code and documentation was also written with an AI coding assistant, which the commit trailers show. Every change passes the same CI: formatting, analysis, tests, repository checks and accessibility checks.

### How can I help?

Report a factual error as the [corrections page](https://readchairside.com/corrections) describes, report an accessibility barrier as the [accessibility page](https://readchairside.com/accessibility) describes, try to break a rule with a sentence that should fail, or read [CONTRIBUTING.md](../CONTRIBUTING.md) before sending a change.
