# 0015: A batch with no readable answer fails the run, not its candidates

- Status: accepted
- Date: 2026-12-16

## Context

Each candidate gets three attempts at each model step, and the third failure retires it as `failed` for a person to look at. That rule assumes a failure belongs to the candidate: a source the model cannot handle, or an answer code refuses.

The first scheduled live run (pipeline run 2, [GitHub run 49758835836](https://github.com/radiofreelove/chairside/actions/runs/49758835836), 16 December 2026) sent 12 drafts. Google returned all 12 as complete answers, and all 12 lacked the `self_scores` object the draft schema requires, so the schema had not been applied to the batch. Every candidate was charged an attempt for a fault in the request, the run was recorded as `succeeded`, and the Editor's queue stayed empty. Two more nights like that would have retired every one of those candidates, and the Health screen would have shown green each time.

## Decision

When a batch returns either:

- at least two answers and none of them can be read, or
- at least three unreadable answers making up at least half of the answers returned,

the pipeline treats the unreadable answers as a batch-level fault (an API error, no answer, or JSON without the fields the schema asks for):

- no unreadable answer costs its candidate an attempt (any readable answers in the same batch are still applied), and each stays where it was for a later run;
- the run counts `<step>_unreadable`, is recorded as `failed` with the most common error (grouped by base message regardless of key order), prints a GitHub error annotation and exits with code 1;
- scheduled follow-up runs later the same UTC day skip sending new batches for that step so sub-cap batches are not resent repeatedly against the same fault (manual runs pass `--retry-unreadable` to retry after a fix, still within the daily request limits).

Answers that read but that code refuses always cost an attempt, however many there are. One lone unreadable answer is still the candidate's own failure. Every reader error names what came back instead (missing, a list, blank, and the answer's field names), never the values.

## Consequences

- A request-side fault, such as a change in how Google reads a schema field, shows up the same morning as a red run and a stop reason on the Health screen (even if one or two answers happened to parse by chance), and costs no unreadable candidate its place.
- While such a fault lasts, a broken step is tried at most once per UTC day by scheduled runs (still within the daily limits of 60 triage requests, 12 drafts and 12 fact checks, and the monthly spend guard).
- A run that did all its work can now be `failed`. Anything that reads run status must treat `failed` as "look at the stop reason", not only as "the run crashed".

## Alternatives considered

- **Keep charging attempts.** Simple, but a request-side fault silently retires good candidates within three nights.
- **Do not count unreadable answers against the day's limits.** That would let a broken night be retried the same day, but the requests were still paid for, and the limits are the pipeline's cost ceiling. Raising or bending them is the owner's decision.
- **Stop the whole run on the first unreadable batch.** Later steps (for example fact checks of drafts made the night before) may still work, so the run carries on and reports the fault at the end.
