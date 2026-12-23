# Questions and answers

The hard ones first. Shorter answers for readers are in the [wiki](../wiki/FAQ.md).

## About the news

### Why should anyone trust cancer news that no person has read?

You should not have to. Every story links to its source, every rule is public, and you can [check any sentence yourself](../README.md#verify-it-yourself-in-30-seconds). Chairside also refuses far more than it publishes: one doubt from one of 57 rules or from either auditor is enough.

That still leaves mistakes that nobody here can see. [What code cannot check](editorial-rules.md#what-code-cannot-check) lists the known ones.

### How often is it wrong?

Nobody knows yet. Before anything is published automatically, a person compares at least 30 cards with their sources and publishes the result with every error. The [roadmap](roadmap.md) shows whether that has happened.

### What happens when a story turns out to be wrong?

The owner can correct or withdraw it in minutes, and the change is public on the [corrections page](https://readchairside.com/corrections). When a journal retracts a paper, the weekly sweep takes the story down by itself. Saved copies on readers' devices get a note as well. See [Human exceptions](human-exceptions.md).

### Why is there nothing about mouse studies, or about the early trial that everyone talks about?

Most early results do not hold up, and hope that is taken back hurts. A phase 2 trial gets at most 16 of 25 points for evidence, and publication needs 20. Laboratory and animal studies are dropped before a model sees them.

### Isn't this medical advice in disguise?

The rules and the second auditor refuse sentences that tell a reader what to do. The app asks people to take questions to their care team, and it helps them write those questions down. If a sentence still reads like advice, please [report it](https://readchairside.com/corrections).

## About AI

### Why does Google's model write, if you do not trust it?

It writes clearly and follows a fixed form well. It is not trusted with facts. Those are compared with the source by code and by models that Google did not make. See [ADR-0005](decisions/0005-gemini-helium-with-cross-family-audit.md).

### Three models can be wrong together. What then?

They can. That is why the rules in code do not use a model at all, and why every claim needs a word-for-word quote that code finds in the source. A claim that is false but fits the numbers could still slip through. The review of 30 cards is there to find out how often that happens.

### Can a trap hidden in a web page take over the pipeline?

A trap can fool one model. It cannot publish. The models have no tools and no access to anything: they return text in a fixed shape. That text then has to match the source, pass the rules, and convince two other models. [Privacy and security](privacy-and-security.md#threats) has the details.

### Do the AI companies keep what you send?

Google keeps prompts and answers for 55 days to detect misuse, even with storage switched off. Cloudflare says it keeps nothing. What they get is public text and our drafts, and nothing about readers. [Sources and dates](ai-use.md#what-the-companies-keep) are on the page about AI.

## About money

### Who pays for this?

The owner. There are no ads, sponsors, grants, or donations. Hosting and checks fit into free plans, the writing model runs on a credit in a Google plan that the owner already has, and Apple's developer program costs $99 a year. [Costs](costs.md) has every line.

### What stops a bug from spending thousands of dollars?

Four limits that work separately: $0.05 for a call, $0.75 for a day, $15 for a month, and Google's own cap at $20. The cost of a call is written down before it is sent. If the ledger cannot be reached, nothing is sent. See [Spending caps](spending-caps.md).

### What happens when a free plan ends?

Calls fail and nothing is billed. The last edition stays up, and the owner decides whether to pay, to move, or to stop.

## About privacy

### Does Cloudflare see my IP address?

Yes, like every web host. It has to know where to send the file. The request says nothing else about you, and it is the same for every reader. We do not get a list of addresses.

### Can someone see from the outside that I read cancer news?

Someone who runs your network can see that a device contacted `readchairside.com`. They cannot see which story you read, because the app downloads one file with all of them. A person who picks up your unlocked phone can open the app.

### Why does the app have no crash reports from you?

They would need a component that sends data. If you share crash reports with developers in the iOS settings, Apple passes them on to us without your name.

## About the technology

### Why is the code in Dart and the app in Swift?

Dart runs the pipeline, the website, and the tests of every screen on Linux with one set of rules. The app has to feel and behave like an iPhone app for people who depend on VoiceOver or very large text, and Apple's own tools do that best. Generated code and shared test files keep the two in step. See [ADR-0003](decisions/0003-native-swiftui-plus-flutter-harness.md).

### What is the Flutter app for, if you do not ship it?

It shows the whole design on Linux, where the AI agents that maintain Chairside work. More than 200 tests of layout, contrast, and screen reader order run there in about a minute.

### Can I run my own copy?

Yes. The code is under the MIT license. You need your own keys, your own domain, and another name. Please keep the rules that protect readers. [Development](development.md) gets you started, and the example needs no key at all.

### What happens if the owner stops?

The app keeps showing the last edition and says how old it is. Nobody loses what they saved. The code, the rules, and these documents stay public, so someone else can carry on.
