# Stories publish by agreement, and people handle the exceptions

- Status: accepted
- Date: 2026-12-23

## Context

A daily edition needs someone every day, or a process that can be trusted without anyone. The owner is one person. If every story waited for approval, there would be days without an edition, and approval would soon become a habit instead of a check.

## Decision

A story is published without a person when all seven gates pass:

1. The source is one of 12 public ones and brings news, not opinion.
2. No registry reports a retraction, a concern, or a trial that stopped early.
3. It matters to patients.
4. The answer of the writing model has the exact shape that was asked for.
5. All 57 rules in code pass.
6. Both auditors agree.
7. The scores are high enough: at least 20 of 25 for evidence and 80 of 100 in total.

Any doubt stops the story. Nothing is published to fill a day.

A person decides in five cases, listed in [Human exceptions](../human-exceptions.md). The owner can stop everything with one switch, `AUTOPUBLISH_ENABLED`.

The switch stays off until at least 30 rehearsal cards have been compared with their sources by hand. No number, unit, outcome, or survival claim may be wrong, no card may hold hype or advice, and at least 29 of 30 have to be without any error.

## Consequences

- Readers learn on every page how stories are made, because no person has read them first.
- Good stories are lost to strict rules. That is accepted.
- A phase 2 trial gets at most 16 of 25 points for evidence, so none are published. Early results can change when larger trials follow.
- A mistake can get through all gates. Then the weekly sweep, reader reports, and same-day corrections have to catch it.

## Alternatives considered

- **Approval of each story by a person.** Safer on a good day, and worse on all the days when nobody has time.
- **Publishing with a warning label.** A tired reader should not have to judge how much to trust a card.
- **Voting among several models without rules in code.** Models can agree on a wrong number. Code compares it with the source.
