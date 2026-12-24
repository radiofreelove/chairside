# Where the first version differs from its plan

- Status: accepted
- Date: 2026-12-23

## Context

The owner wrote a detailed plan before the first line of code. Some of it could not work as written, some facts had changed since, and in many places it left a question open. The plan asked the builder to decide such things without stopping.

This record lists those decisions, so that the owner and later maintainers can find each one and overrule it. The plan itself is not in the repository.

## Decision

Each table says what was decided, why, and what it costs if the decision is wrong. The first one matters most.

### The plan could not work as written

| Decision | Why | If it is wrong |
| --- | --- | --- |
| Every page says that Google keeps requests for 55 days to detect misuse. | The plan called this zero retention. Google's rules say otherwise. See [Privacy and security](../privacy-and-security.md). | The project claims less privacy than it has. |
| The expected cost is $3 to $10 a month. | The plan said $4.85. Real requests with real abstracts measured more. See [Spending caps](../spending-caps.md). | The rehearsal replaces the number. |
| On phones the dock has two level rows. | Six buttons of 56 points with 8 points between them need 404 points. Only the largest iPhone is that wide. | 64 points of a phone's screen. |
| Headlines stop growing at 56 points. All other text grows 3.1 times. | A word such as "chemotherapy" would be wider than the smallest screen. | Very large headlines are smaller than the reader's setting asks for. |
| Header rules of the website go to Cloudflare as part of the settings, not as a file. `deploy-site` then looks at the live answer. | Cloudflare leaves that file out, and the security headers would be missing. | The check after each deployment would say so. |
| The website is built by `dart run chairside_site`, and the code pages by `tool/api_docs.sh`. | The two commands in the plan do not work in a workspace. | Two names in the documents. |
| The smallest screen, 320 by 568 points, is tested in a smaller window of a debug build. | The iPhone SE in the plan measures 375 by 667. The smaller size is its Display Zoom, which a simulator cannot turn on. | The smallest size is tested through a debug setting. |
| The App Store gets pictures of the usual iPhone size, the largest iPhone, and the 13-inch iPad. | Apple now asks for the usual size, and the plan named only the largest. See [App Store](../app-store.md). | One set of pictures too many. |
| GOV.UK is asked with `filter_organisations`. | It ignores the name in the plan. | The MHRA source would show wrong items in its health report. |
| Mistral gets `guided_json` as its answer format. | Its own page documents that and not the plan's format. | The smoke test fails and the stand-in answers. |
| The token for the daily engine may read and edit Workers AI. | Cloudflare asks for both. The plan named one. | One right too many. |
| The Google Cloud project is `gen-lang-client-0965078933`. | The owner corrected the name in the plan. | Nothing. |
| Three engine files have longer names than in the plan. | Dart names a file after the class in it. | Three renames. |

### Design

| Decision | Why | If it is wrong |
| --- | --- | --- |
| One story stands on each page. Buttons turn the page, and no swipe does. | Nothing can be set off by a tired or numb hand, and the end is always near. | Readers who like to scroll through everything cannot. |
| From 600 points on the dock is one row. Above 2.0 times text size only the main button stays in it, and the others follow the story. For the left hand its two halves trade places. | Four full labels need room. | A condition for each platform. |
| Only the first story opens under the full header. Later ones start with the strip of 72 points. | It gives the space of the second dock row back to the story. | One condition for each platform. |
| A line of the header stays in full strength until the rail comes near, and then goes at once. | A reader can stop anywhere, and half faded words miss the contrast floors. | Three words disappear at once and not softly. |
| Stories fade out behind the dock, and long sheets above `Done`. At very large text the area behind the clock is covered only while the page moves. | Cut letters looked broken. | Cosmetic. |
| Contrast floors also hold on the dock, on the wash of light, and on the website. | Words stand there too. | Fewer colors to choose from. |
| High contrast follows the device and has no switch of its own. | The plan asks for automatic palettes. | One more choice in a sheet. |
| Numbers stand above their bars when a caption would get less than 162 points beside them. | A long number left no room for words. | A slightly taller card in rare cases. |
| A word that has to shrink gets half a percent to spare. | Drawn words can be a little wider than their size says. | Such a word is half a percent too small. |
| Words such as "at least" stay with a compared number. | Without them the number would claim more than the source. | Longer labels. |
| The panes and icons are lists of points in the core. The app uses Apple's symbols, and the twin draws its own. | One shape cannot drift apart in three programs. | Swift draws slightly different panes, and a test says so. |
| The sheets are the system's own, with our colors, corners, and button. | The plan asks for a native feel. | Nothing. |
| A low sheet is an eighth taller than its words need. | The next larger text size then fits at once, and Apple's audit expects words that fill a sheet to be cut off. | Some empty room above `Done`. |
| The study notes open with a button that says whether they are open. | VoiceOver called the control of the plan's `DisclosureGroup` plain text. The group itself is still there. | One view. |
| The fonts carry new names. Two came from npm packages, one from its source repository. | Two owners reserve their names, and the other repositories were out of reach. | The headline font is a copy of a copy. The source can be changed in one file. |
| The headline font holds Western European letters only, with tight lines built in. | The full font is five times larger, and SwiftUI cannot take space between lines away. | A rare letter looks different. |
| The words in `AppCopy` are more than the plan's table. Every string of that table is exact. | The screens need titles, empty states, and labels. | Wording changes in one file. |
| The tokens also hold sizes for the web and colors for a dark and a tinted icon. The icon pictures are drawn from them. | The website and the icon need them. | Extra tokens. |

### What readers do

| Decision | Why | If it is wrong |
| --- | --- | --- |
| A second press on Save removes the story and its question without asking. | A dialog would stand in the way each time. | A reader loses a question by accident. |
| A note for a visit holds up to 4,000 characters. | The plan gave no limit. | One number. |
| Damaged saved values are dropped one by one. | One bad value must not erase the rest. | A damaged item disappears quietly. |
| Corrections and retractions also reach saved copies. | A saved story must not stay wrong. | None known. |
| When a newer edition arrives, the page stays with the open story. A new day opens at its first story. Removing or filtering stories keeps the open one too, where it is still there. | Jumping pages lose the reader's place. | One rule in two languages. |
| Reading aloud stops when the open story changes. `Listen` is hidden while VoiceOver runs. The screen stays on while the app reads. | A voice must not go on with words that are gone, and two voices are too many. | A listener presses `Listen` again. |
| A retracted saved story warns before anything else is read aloud. | Listening is a way of reading. | Nothing. |
| `Done` stands on a bar of our own above the keyboard. | The system's bar is unreliable there. | 80 points of a small screen while typing. |
| Saved things are read when the first screen appears. | The system can start an app before the device is unlocked, when everything looks empty. | Nothing. |
| The download refuses redirects and ends after 60 seconds in all. | One fixed address is the privacy promise. | A very slow connection gets the calm notice. |
| Coming back within 3 hours takes an old line about the connection away and asks nothing. | The promise about requests has to stay exact. | A newer edition shows a little later. |
| On a full device the older edition makes way for the new one. | The app would refuse the older one anyway. | If the second attempt fails too, the next start without a connection shows a notice. |
| Only a missing connection counts as offline. Everything else that fails says that the edition could not be checked. | The plan names the sentences and not when each one shows. | The less fitting of two calm sentences. |
| A late edition without stories says so in its own words. | Nobody knows whether it is today's. | One more sentence to maintain. |
| The line about the audit shows short names of models. | The full identifiers mean nothing to readers. | A newer model shows the last part of its identifier. |
| Sharing and the request for a review use SwiftUI's own ways. | They do the same with less code. | One line each. |

### Rules for stories

| Decision | Why | If it is wrong |
| --- | --- | --- |
| The writer gives only the topic of a badge. Code adds the kind of evidence. | That label must never come from a model. | A change to a prompt. |
| A badge says phase 3 only when the title, the index, the registry, or the paper's own clear sentence does. | A passing mention is not a design. | A plainer label. |
| When the registry says that a study was not randomized, it wins over the text. | The registry describes this study and nothing else. | A trial with a wrong entry is held back. |
| The word "survival" alone in a source does not prove that people lived longer. | It can mean any kind of survival. | A true story is held back. |
| Several plain ways to say "cancer-free" count as that outcome, and a complete response is an outcome of its own. | The rules refused correct plain words, and accepted a wrong one. | A card gets a repair round. |
| "Better" needs a comparison between groups, and "half" needs a number that says so. | Both were accepted too easily. | A rare repair round. |
| A surrogate result is small when it gains less than 3 months and the hazard ratio is 0.78 or more. A missing number counts as small. | The plan left open whether one of the two is enough. | One condition. |
| A harm or a limit that the source names has to stand in a takeaway. | The plan asked for it in two places in two ways. | More repair rounds. |
| Any statement that an auditor finds unsupported stops the card. | The plan named only one kind of statement. | Good stories are held back. |
| "728 per 1000" counts as "728 of 1,000". Rates per person and year do not. | Reviews use the first form. | A true number is refused. |
| The rules also refuse beating, defeating, or conquering a cancer. | They are battle words. | A repair round. |
| A notice that names both routes of approval counts as a full one only when every early approval in it is an earlier one. | Real notices are written that way. | A converted approval keeps the more careful label. |
| "Today announced" is allowed in a regulator's own release, and safety warnings may name a cause of cancer. | They always use such words. | An extra sorting call. |
| On long public pages only the title and the first 100 words are searched for scares about causes. | One passing mention dropped good articles. | Sorting has to turn a scare away. |
| Raised figures are kept apart from numbers. | A million would otherwise read as 106. | A rare unit loses its power. |

### Sources

| Decision | Why | If it is wrong |
| --- | --- | --- |
| A regulator's decision is never a repeat of a journal story. Several records about one study join, and the best authority leads. | Both are news. | Two cards about one study on different days. |
| A trial's number blocks another paper for 90 days after its story, and only one card a day is written about a trial. | Later results of the same trial are news. | A repeat after three months. |
| A published correction holds a new study back, and only flags a story that is already out. | The plan's chart says so. | A corrected paper is skipped. |
| Trials also need words about cancer. | The search returned other illnesses. | A few records are skipped. |
| Results from ClinicalTrials.gov are read one trial at a time. | One trial can hold several megabytes. | 20 more requests a day. |
| A paper gets a trial from the registry only when enough words of the two titles agree. | On 116 papers this kept 93 of 100 right pairs and 2 of 100 wrong ones. | A story lacks registry facts, or rarely gets those of another trial. |
| Only pages on a source's own address are opened, also after a redirect. | The reuse terms cover that address. | An item that links elsewhere is skipped. |
| A paper is dated by its first appearance online, and a notice on GOV.UK by its first publication. | Issues are often dated in the future. | A date is a few days off. |
| A DOI that Crossref does not know waits. Unknown kinds of notices count as corrections. | Being careful costs little. | A paper from another agency is never covered. |
| A title that starts with "Retracted" is believed. A sentence such as "This is a protocol for" stops a record. | Both appeared in real records. | None known. |
| `sources.json` also holds the publisher, whether it is a regulator, and the pause between requests. | Pages and programs have to say the same. | A small edit. |
| Reasons for a refusal, dismissed notices, and the kinds of a paper are stored beside other facts in the database. | The plan's tables have no columns for them. | One migration. |
| The terms of Europe PMC link to EMBL-EBI, which runs it. | Its own page refuses automatic reading. | One address. |

### Models and money

| Decision | Why | If it is wrong |
| --- | --- | --- |
| A paid call is written down at its worst cost before it is sent, and corrected afterwards. | The plan wrote it down afterwards. A crash would have hidden it. | A crashed call counts too much until the next month. |
| A refused request costs nothing. A server error or a missing report counts at its worst. | The ledger may be too high, never too low. | It is slightly too high. |
| Settings on GitHub can lower a cap and never raise one. | A typing mistake must not cost money. | Raising a cap needs a commit, as planned. |
| Finished stories still go out after a budget stop. | Publishing costs nothing. | A story appears on a day whose calls were stopped. |
| A request over the cap for one call sets that study aside, and the run goes on. | One long text would stop every following day. | One long study is not covered. |
| No card is written that could not be audited on the same day. Sorting stops after 5 minutes, writing after 8. | Cards cost money, and a run ends after 12 minutes. | A study waits a day. |
| A study with an unusable answer gets one more try on another day. | The plan only said when a stage stops. | One more paid call. |
| Code checks each part of the sorting answer against the source. | The plan asked for checks without listing them. | A real study is dropped. |
| The first auditor writes one short entry for each sentence. | Its limit of 1,100 tokens is tight. | A long card fails safely. The remedy is one number. |
| `smoke` is a mode of the daily workflow, and also tries the two stand-in auditors. The settings name their answer formats and prices. | A retired model would show only when it is needed. | About 40 Neurons more. |
| Quotes from abstracts are deleted with the abstract after 14 days, at the start of a run. | They are words of the source. | Less to look back on. |
| Errors of models and of the database keep only a code in the log. | Their messages can repeat the text that was sent, and the log is public. | A maintainer looks the code up. |
| The standards page names both stand-ins and their makers. | A fourth company may see drafts on a bad day. | One line too much. |

### Publishing and corrections

| Decision | Why | If it is wrong |
| --- | --- | --- |
| `run` without an option rehearses until automatic publishing is switched on. Commands refuse stray words. | The schedule needs one command before and after the launch. | A rehearsal where a live run was meant. |
| An edition is recorded before its upload. The next run sends it again when readers do not have it. | A retraction always has to find a story that may be live. | After an outage, readers could see the stories of one day twice. |
| The live edition is always rebuilt from the database, also on days without news and after a change of keys. | A retraction must reach readers without waiting for a person. | One more upload. |
| Stories that waited overnight are checked again. | A notice can appear in between. | A few more requests. |
| The daily run, the sweep, and an override all update the page with corrections, and offer a branch with the changed list. Words that the owner improved there are kept. | A correction that stands only in a database would be lost with the next website. | One more job may push a branch. Until it is merged, the page is published again each day. |
| `deploy-site` refuses a website that leaves out a correction of the live edition. | An old branch could erase one. | A deployment waits for a merge. |
| An override works only on published stories. Dismissing a notice needs its name. | Nobody can have reported a story that waits, and no notice may be dismissed unread. | One more field to fill in. |
| Each new notice about a story opens an issue. A dismissed one stays quiet. Closed issues stay closed, except the one about the pipeline. Issues are built from fixed parts and take no free text. | The plan did not say how often, and issues are public. | One more issue a week. |
| An FDA item whose label contradicts the source opens an issue. | An approval must not vanish in silence. | A few extra issues. |
| A run in which no source answers has failed. The watchdog also reports 48 hours without a working run, and two weeks without a sweep. | An empty day must not look healthy. | An unneeded issue. |
| The watchdog starts at 22:07 UTC and not at 22:00. | GitHub says that runs at the full hour can be late or left out. | One number. |
| The sweep on Mondays may take 20 minutes. | A full year of stories needs 9 minutes of pauses alone. | A stuck sweep ends 10 minutes later. |
| Everything that can change the live edition waits in one line. | A run must not stop between upload and check. | A slow day ends early. |
| `review-packet` makes a private worksheet, and `check-sentence` takes your own sentence. | Phase 4 and the form for rules need them. | Two things to delete. |
| Placeholders for the public keys are never trusted. | Without the owner's keys nothing may verify. | Nothing. |

### Website

| Decision | Why | If it is wrong |
| --- | --- | --- |
| A merge publishes the website only when `SITE_AUTODEPLOY_ENABLED` is `true`. | The plan wants the owner's yes first, and the address already shows something. | The owner sets one variable. |
| Four switches in `launch.json` change the pages at the launch. | A release is then one line. | Four values to move. |
| Icons and the picture for links stand at the root. | Browsers and previews expect fixed names. | An old picture stays for a while. |
| The phone on the front page shows only what works without a script, and says "Sample edition". | Nothing may pretend to work. | It shows less of the app than it could. |
| Sources with the same terms share one entry. Apple's trademarks get one line. | The same paragraph eight times is noise. | A source is harder to find. |
| The list of corrections has a format of our own. | The plan names only the file. | One reader and one page. |

### Building and testing

| Decision | Why | If it is wrong |
| --- | --- | --- |
| The Swift code is compiled and tested only on GitHub's Macs. On a branch a newer commit stops the older run. On `main` nothing does. The four devices take turns on two Macs. | The builder works on Linux, and GitHub gives out only a few Macs at a time. It cancels a job that waits for one longer than a quarter of an hour. | Mistakes show later. |
| Whatever a test may set in the app stands in one file of debug builds. A script searches each release build for it. | The plan forbids hidden modes. | A test setting ships. The script is tried against a debug build each time. |
| The release is signed with a certificate and a profile that the owner makes once. | Apple's other way needs a key with more rights. | The owner renews both once in a while. |
| Complaints of Apple's audit are judged as [Accessibility](../accessibility.md#when-apples-audit-is-wrong) says. | It guesses colors, and was wrong about words with 9 to 1. | A pale word could pass there. The twin measures every word too. |
| A complaint that words "may be clipped" counts only when they have too little room at the largest text size. | The audit does not look. It said so about the words on a low sheet, which grows with them. | One missing line could pass there. Three other tests look for it. |
| A complaint about words that the audit cannot name does not count when it is gone with the page a little higher and also with the page a little lower. | The edge of the dock cuts a line in two, and the audit reads one half of it. | Hidden words could pass if they leave the screen on one side while a drag is lost on the other. |
| The way through all screens presses a button once more when nothing has happened for 10 seconds, and the log says so. | GitHub's simulators lose a press now and then, with the button in plain sight. | A button that needs two presses passes there. The tests that use the app as a reader does press once. |
| Where Apple's audit does not finish, the page moves a little before the audit starts again. The standard text size is audited last. | On an iPhone 17 the audit never finished at one place of the study notes. After four such attempts the simulator was about ten times slower. | A fault that shows only at that one place is left to the twin. |
| The audit sees the evening colors at two text sizes, and the high contrast ones only on a device that asks for more contrast. | The plan wants all four palettes at every size. Colors do not change with the size, and every pair of them is checked by numbers. | A fault that shows only at a middle size in the evening is left to the twin. |
| For the evening audits, the test chooses `Evening` in the comfort sheet, as a reader does. | A simulator with iOS 26.5 stays light even when it says that it is dark, and so does Apple's own Settings app on it. | That the app follows the device is checked inside the app, not from outside. |
| The order in which VoiceOver reads is asked inside the app. | A test from outside gets a list of its own, in another order. | The question needs a private switch of the simulator. Without it the test fails and says so. |
| Contrast in the twin is measured from the design's own colors against the pixels around a word. | Flutter's check reads thin letters as paler than they are. | Nothing. It is stricter. |
| Tests on the Mac make a simulator for each size and change its own settings for motion and contrast. Small pictures are printed into the log. | The image has no iPhone SE, and nothing in the app should pretend. | One line for each device. |
| XcodeGen comes from Homebrew without a fixed version. | It installs in seconds, and only the project file depends on it. | A version to fix. |
| 41 pictures show each screen once, and measurements cover all combinations. A difference of 8 of 255 in a color passes. | Nobody can look through hundreds of pictures. | A purely visual flaw is found later. |
| The folding iPhone and a small phone on its side are tested too. | Apple sells the first and will ask for its pictures. | 40 seconds. |
| The twin has no folders for platforms and uses one package from the Flutter team. | It never ships. | One more command to look at it. |
| The sample edition holds six real studies, summarized by hand. It is never in a release. | Tests need real shapes. | Pictures show older studies. |
| CI ends in one job, `All checks`. Every workflow sets Flutter up in the same way. | One name to require. | A rename. |
| `yaml` and `sqlite3` were added for checks and tests. `intl` and `jaspr_builder` were left out. | The checks read workflows, and the tests run real SQL. | A line for each. |
| `codegen` writes 21 files where the plan named 3. | One command keeps every copy the same. | A larger set to review. |
| The script that builds the fonts is written in Python. | The font tools are. It runs only when a font changes. | One foreign file. |
| Patterns that Dart and Swift share spell out where a word ends. | The two languages read the short form differently. | Longer patterns. |
| Packages are credited by owner and license, without version numbers. | The notices would otherwise change every week. | A version has to be looked up. |
| The checks also read comments in code, compare the colors on the design page, and refuse advertising words in the listing. | Such things grow old first. | A rule to loosen. |
| The guides for maintainers were tried step by step by the builder, not by a second agent. | The owner had not asked for one. | A gap shows when the next maintainer uses them. |
| The points of health journalism were written from general knowledge. | Both websites were out of reach. The page marks them as unverified. | One table to correct. |

## Consequences

- The owner can overrule any line. Most of them take one small change.
- A later change to one of these points gets a record of its own, and this list stays as it is.
- Reviews with fresh eyes found 31 faults after all of this was written, four of them in tests that judge the app. The [changelog](../../CHANGELOG.md) names those that readers could have met.

## Alternatives considered

- **Asking each time.** The owner wanted the first version without interruptions, except at the gates in [Agent handoff](../agent-handoff.md#what-needs-the-owners-yes).
- **Leaving the reasons in the chat.** Chats are lost, and the next maintainer starts from the repository.
