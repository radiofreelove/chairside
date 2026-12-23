# Gemini Helium writes, and models from other makers check

- Status: accepted
- Date: 2026-12-23

## Context

A model that grades its own work tends to like it, and models from one family tend to share blind spots. A wrong number in cancer news can do harm, so the check has to be independent.

The owner already pays for a Google plan that includes a monthly credit for the Gemini API.

## Decision

- **Gemini Helium** sorts studies and writes cards. It runs on the paid tier, where Google does not use the text to improve its products ([terms](https://aistudio.google.com/docs/terms), checked 2026-12-23).
- **Llama 4 Scout** from Meta splits each card into claims and copies the sentence from the source that proves each one. Code confirms that the sentence is there.
- **Mistral Small 3.1** from Mistral AI looks for spin, missing harms, unclear words, and advice.

Both auditors have to agree. Each has one stand-in from a maker other than Google. The 57 rules in code run first and do not depend on any model.

Every request to Gemini goes to version 1 of the Interactions API over plain HTTP, with `store: false`, a thinking level, a limit on output tokens, and the key in a header. There is no Google SDK in the project.

## Consequences

- One company's mistake or outage cannot publish a wrong story by itself.
- Three makers mean three sets of terms and three schedules for retired models. [Operations](../operations.md) has a plan for a change of model.
- Auditors refuse some good cards. A missed story is better than a wrong one.
- Mistral's model documents a different way to ask for structured answers than Meta's, so the client handles both ([model page](https://developers.cloudflare.com/ai/models/%40cf/mistralai/mistral-small-3.1-24b-instruct/), checked 2026-12-23).
- How often the three are wrong together is not known yet. The review of 30 rehearsal cards will measure it, and the result will be public.

## Alternatives considered

- **Gemini for every step.** Cheaper to build, but it would grade itself.
- **Open models for writing too.** They would cost nothing on the free plan, but the plan has room for the audits and not for the writing as well.
- **People for every check.** That is the best check there is. One person cannot do it every day of the year, and a tired reviewer who waves cards through is worse than a rule that says no.
