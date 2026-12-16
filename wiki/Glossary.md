# Glossary

Terms used in Chairside's code and documentation, in plain words. The documentation's own list of terms is in [overview.md](../docs/overview.md#words-used-in-these-docs).

**Absolute measure.** A result given as an amount in each group, such as median survival in months or the percentage of people who responded. Chairside requires one beside any relative figure.

**Badge.** The short label at the top of a story, such as "FDA approval, lung cancer".

**Desk.** The private database where candidates, drafts, decisions and editions live, and the Editor app used to work in it.

**DOI.** Digital Object Identifier: a permanent ID for a published paper. Used to merge duplicates and to ask Crossref about retractions.

**Edition.** One day's set of at most six approved stories, published as a single signed file.

**Endpoint.** What a trial measures to decide whether a treatment works, such as overall survival or progression-free survival.

**Envelope.** The outer JSON of the edition file: the format, version, key ID, the edition's bytes in base64 and the signature over them.

**Gate.** The minimum scores and zero rule findings a draft needs before it can be approved.

**Hazard ratio.** How often an event (such as the cancer growing, or death) happened in one group compared with another, over the course of a trial. A hazard ratio of 0.72 means the event happened at 72 percent of the rate. It is a relative measure.

**Layer 1 and Layer 2.** A story's two levels: a few lines on why it matters, readable at a glance, then study notes with how it was done and the numbers.

**NCT number.** A trial's ID on ClinicalTrials.gov, such as NCT01234567.

**Overall survival.** How long people lived. The endpoint that matters most, and the one Chairside is strictest about.

**Phase 1, 2 and 3 trials.** Successive stages of testing a treatment in people: phase 1 for safety and dose in a small group, phase 2 for early signs that it works, phase 3 for comparison with the standard treatment in a large group.

**PMID.** A paper's ID in PubMed.

**Primary source.** The original record a story is based on: the regulator's notice, the journal article or the trial registry entry.

**Progression-free survival.** How long people lived without their cancer growing or spreading. It can improve without people living longer.

**Relative risk.** A result given as a proportion of another group's risk, such as "28 percent lower risk". It can make small effects sound large on its own.

**Retraction.** A journal's withdrawal of a published paper. A retracted paper is never drafted, and a published story based on one is retracted openly.

**Shadow mode.** The pipeline running for real but writing only drafts that no reader sees, while its output and costs are checked.

**Supportive care.** Care that helps people live with cancer and its treatment, such as relief from nausea, pain or fatigue. Two of each edition's six slots are held for it when approved stories are waiting.

**Surrogate endpoint.** A measure that stands in for whether people live longer or better, such as progression-free survival or response rate. Small gains on one are capped so they cannot sound like more than they are.

**Systematic review.** A study that gathers and weighs all the trials on a question, such as a Cochrane review.

**TOTP.** Time-based one-time password: the six-digit code from an authenticator app, the editor's second sign-in factor.
