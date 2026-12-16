# FAQ

The short answers. The full [FAQ](../docs/faq.md) has more questions and links to the evidence for each answer.

**Isn't AI-written health news exactly the problem?** Unchecked, yes. Here the model only drafts from the source's public text; code checks every number, endpoint, comparison and survival claim against that source; and a person approves every story. See [AI use](AI-use.md).

**Who edits it?** One independent editor, who is not a doctor, nurse or pharmacist, and says so. The method limits each story to what its source says, checks that in code and links the source, so it does not depend on trusting anyone's clinical judgment.

**What do the code checks miss?** They check that a draft matches its source. They cannot judge whether the study was good, or whether a faithful summary left out something important. That is the editor's job, and why every story states its evidence stage and a limit.

**How can "Data Not Collected" be true when Cloudflare sees my IP address?** Every web request carries one; the host needs it to reply. Apple does not count data used only to serve a request in real time. The request is identical for every reader and reveals nothing about what you read. See [Why no analytics](Why-no-analytics.md).

**Why a signed static file?** No server, no keys, no identifiers, nothing to breach, and a forged edition is rejected on the device. You can [verify an edition](Verify-an-edition.md) yourself.

**Why Flutter for an iPhone and iPad app?** So the rules, the edition format and the signature check are one Dart codebase shared by every part of the system.

**What happens when a story is wrong?** It is corrected or retracted openly, and listed on the [corrections page](https://readchairside.com/corrections). A weekly job re-checks published sources for retractions and trial changes.

**Who pays?** The editor: a few dollars a month plus Apple's $99 a year. No ads, sponsors, paid tier or data sales. See [Costs](Costs.md).

**Is it medical advice?** No. It is educational news and always points readers back to their care team.
