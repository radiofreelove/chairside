# Product overview

## Who Chairside is for

Chairside is for adults living with cancer and the people who keep them company: partners, family, friends and caregivers. Many readers are sitting through infusions that last hours, often holding a phone or tablet in one hand with an IV line in the other arm, tired, and wary of both hype and doom. Chairside is written for that chair.

## What it does

Each day Chairside publishes one edition of at most six short stories about cancer research and regulatory news: new approvals, practice-changing trials, updated guidelines, safety notices and supportive-care advances. Each story has:

- a **badge** (a short label such as the evidence stage),
- a **headline** of one plain sentence,
- **why it matters**, a few sentences a tired reader can take in at a glance (Layer 1),
- **study notes**, a fuller explanation for those who want it (Layer 2), with study context and a glossary of terms,
- a link to the **primary source**: the regulator's notice, the journal article or the trial record.

Readers can filter by diagnosis (13 cancer tags, plus "All Cancer Advances" and "Saved"), save a story "for my oncologist", jot a private question for their next visit, collect saved stories and questions into a visit list to share or print, have a story read aloud on the device, and adjust comfort settings for palette, text size and which hand reaches the controls.

When the reader reaches the end of the edition, Chairside says so: "You're all caught up for today. Rest easy."

## What it never does

- It never gives medical advice, interprets a reader's own situation, or suggests a treatment or dose. It reminds readers to talk with their care team.
- It never collects data about readers. No accounts, no analytics, no advertising, no tracking, no notifications.
- It never publishes a story a human editor has not approved.
- It never uses hype or battle language ("cure", "miracle", "breakthrough", "warrior" and the rest of the banned list), exclamation marks, or scare framing.
- It never runs an endless feed.

## How a story gets made

1. Overnight, the pipeline gathers new items from public sources: regulators, the medical literature, the trial registry, and cancer institutes and societies.
2. Code filters out what does not belong (animal-only studies, opinion pieces, press releases, stale items) and merges duplicates so the most authoritative source wins.
3. Code checks integrity: retractions, trial status, and links between papers and trials.
4. Gemini triages what is left and drafts summaries from the public source text alone.
5. Code checks every number, unit, endpoint and comparison against the source, verifies survival claims sentence by sentence, caps the hope score for small surrogate gains, and scores the draft.
6. A second model pass maps each claim to its supporting sentence and flags anything unsupported.
7. The editor reads the source and the draft side by side, edits, and approves or rejects.
8. The publish job re-runs every check, assembles the edition, signs it and deploys it.

The details are in [editorial-pipeline.md](editorial-pipeline.md) and [editorial-rules.md](editorial-rules.md).

## Surfaces

| Surface | Who uses it | Where it runs |
| --- | --- | --- |
| Chairside app | Readers | iPhone and iPad, United States App Store |
| readchairside.com | Readers, App Review, the public | Cloudflare, static files |
| The Editor | The editor | Private Flutter web app behind Cloudflare Access |
| Pipeline | Nobody directly | GitHub Actions, nightly |

## Words used in these docs

| Term | Meaning |
| --- | --- |
| Edition | One day's set of at most six approved stories, published as a single signed file |
| Candidate | An item fetched from a source that has not yet been drafted |
| Draft | A model-written story awaiting the editor |
| Desk | The private database and the Editor app together |
| Layer 1 | "Why it matters": the short, always-visible summary |
| Layer 2 | Study notes: the fuller explanation behind a tap |
| Quiet nod | A private, on-device acknowledgment that a story was read; it is never sent anywhere |
| Supportive care | Care that eases symptoms and side effects, such as nausea, pain, fatigue or infection prevention |
| Spend guard | The code that refuses Gemini calls once the month's spend reaches set limits |
