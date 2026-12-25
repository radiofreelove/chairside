# Changelog

What has changed, newest first. Dates are in UTC. The form follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

Until the first build goes to TestFlight, changes are grouped by day. From 1.0 (1) on, each version with its build number gets its own part. **Retracted** lists stories that were withdrawn. The full list of corrections is at [readchairside.com/corrections](https://readchairside.com/corrections).

## 2026-12-25

### Added

- Native word-level pause and resume controls (`Pause listening` and `Resume listening`) for story read-aloud across `chairside_core`, the iOS app (`SpeechController`, `ReaderModel`, `StoryActions`), and the Flutter design twin: pausing releases the screen idle timer, backgrounding pauses active speech without auto-resuming on return, and system cancellations or navigation reset cleanly to `Listen` (PR #95).
- `.github/workflows/ci.yml` now runs a `lint` job with `shellcheck --severity=style` on all tracked `.sh` scripts and a checksum-verified `actionlint` v1.7.12 binary on `.github/workflows/*.yml`, and `All checks` waits for it (PR #44).
- Zero-dependency POSIX Git hooks in `.githooks/pre-commit` (format and codegen checks) and `.githooks/pre-push` (analysis, tests, and repository checks), enabled once per clone with `git config core.hooksPath .githooks` and documented in `docs/development.md`, `AGENTS.md`, and `CONTRIBUTING.md` (PR #51).
- Reader accessibility and workflow improvements across `chairside_core`, Flutter, and SwiftUI: inline story counts and live matching totals in the filter sheet (PR #56); inline manual-refresh checking feedback and persisted reading position across cold starts, resetting to story 1 on a new calendar day while staying at the end on same-day withdrawals (PR #57); main-screen retraction notices with Visit prep links and exclusion of retracted stories from shared and printed Visit prep exports (PR #58); inline confirmation before removing saved stories with a private question or from an earlier edition, paired with a non-expiring inline undo bar (PR #59); and `Read story` jump actions, saved dates, clinical citations, correction notes, summaries, takeaways, and source links in Visit prep (PR #60).

### Security

- Website deploys in `.github/workflows/site-deploy.yml` and `.github/workflows/publish-corrections.yml` now hash every file under `build/site` in deterministic `LC_ALL=C` order into `build/site-manifest.sha256`, record the file count and manifest SHA-256 digest in `$GITHUB_STEP_SUMMARY`, and generate a signed GitHub build provenance attestation with commit-pinned `actions/attest-build-provenance` before running `deploy-site`, using job-scoped `id-token: write` and `attestations: write` permissions passed through `daily-edition.yml`, `editorial-override.yml`, and `retraction-sweep.yml`.
- All macOS XcodeGen jobs in `.github/workflows/ios-ci-release.yml` (`parity` and `release`) now generate the Xcode project through the local `.github/actions/generate-xcode-project/action.yml` composite action, which installs a pinned, SHA-256-verified `yonaskolb/XcodeGen` release archive via `ios/install_xcodegen.sh` instead of unpinned `brew install xcodegen`. The `release` job records the SHA-256 digest of `release/export/Chairside.ipa` in the workflow summary and generates a signed build provenance attestation with a commit-pinned `actions/attest-build-provenance` step using job-scoped `id-token: write` and `attestations: write` permissions (PRs #37, #47).

### Changed

- Plain-language reader copy and model names (PR #52); mode-aware masthead, active filter banner, and dock status indicators (PR #53); and glossary term capsules surfaced in layer one with certainty spoken first when reading aloud (PR #55).
- The daily run schedule in `.github/workflows/daily-edition.yml` and matching docs and wiki pages moves from `08:17 UTC` to `10:17 UTC` so the initial run starts after these updates land.
- The iOS workflow (`.github/workflows/ios-ci-release.yml`) now compiles the `Chairside` scheme once in `parity` with `xcodebuild build-for-testing`, packs `ios/DerivedData/Build/Products` into a tar artifact with 1-day retention, and runs `screens` via `xcodebuild test-without-building -xctestrun` without installing XcodeGen or recompiling. Pull requests and `claude/**` pushes now run `screens` on `iPhone SE (3rd generation)` (`320x568`, audited), cutting pull request `macos-26` runner acquisitions from five to two, while pushes to `main` and `workflow_dispatch` runs still verify all four simulators and produce all three App Store screenshot sets before `release`. See [ADR-0019](docs/decisions/0019-ios-single-build-and-split-pr-matrix.md) (PR #46).
- The shared `.github/actions/set-up-dart/action.yml` action now caches the Flutter SDK (`cache: true` on `subosito/flutter-action`) and `~/.pub-cache` (via pinned `actions/cache` keyed by `runner.os` and `pubspec.lock`) across workflow runs (PR #39).
- The three publishing workflows (`daily-edition.yml`, `editorial-override.yml`, and `retraction-sweep.yml`) now share the local composite action `.github/actions/upload-corrections/action.yml` to check `config/corrections.json` and upload the `corrections` artifact under `!cancelled()` (PR #43).
- Core rule helpers and AI exports are deduplicated and group counts derived from `RuleId`: `fences.dart` removes the obsolete `visibleText` re-export (PR #36); `chairside_core` exports `invisibleFillerMarks` and `normalizeGlyphs` for `public_text.dart` and `quotes.dart` (PRs #38, #41); `commentary_title.dart` shares the commentary title pattern between `prefilter.dart` and `trial_design.dart` (PR #40); `endpoints.dart` exposes `sourceOutcomes` for `grounding.dart` (PR #45); and `RuleGroup` on `RuleId` drives the counts table on Editorial Standards (PR #48).
- Website layout, tests, and Markdown link helpers are cleaner and tighter: `PageVerifier` drops an unused `pages` getter and `_links` path argument (PR #33); `MarkdownLink` drops its unused `isImage` field (PR #34); `site.css` drops the unused `--inside` custom property and `style_test.dart` checks that local CSS custom properties are used (PR #35); `HomePage` shows pre-launch actions before an App Store URL exists and fits the sample phone above the desktop fold (PR #49); short phone frames compact the masthead and keep `.rail` static (PR #50); and desktop inner-page sidebars stay sticky and scrollable across viewport heights (PR #54).
- Core rule evaluation, D1 queries, spend reservations, and mobile clients now avoid redundant work and extra round trips: `migrations/0002_performance_indexes.sql` adds eight indexes and `spend_ledger.dart` and `study_store.dart` use sargable predicates (PR #19); `dedupe.dart` indexes study clusters by key (PR #20); `selectStories` uses an `O(1)` tie-rank map with direct field equality on edition and reader models (PR #21); `SpendBudgetGuard`, `NeuronBudgetGuard`, and `EditorialDesk.auditsLeft` check caps and reserve worst-case spend atomically in single D1 requests (PR #22); `chairside_core` shares a call-scoped `ParsedDraftContext` and hoists loop regexes across rule checks (PR #24); iOS verifies cached editions off the main actor with zero-re-encode `StrictBase64`, chunked `URLSessionDataDelegate` downloads, and unchanged-settings write skipping (PR #25); and Flutter and iOS isolate per-field note state with `InheritedModel<ReaderAspect>`, value equality on theme and layout objects, isolated `@Observable` `NoteDraft` slices, coalesced `LocalStore` writes with synchronous flush on leave and page turns, and cached `NSRegularExpression` instances (PR #30).
- Pipeline intake, daily runs, retraction sweeps, HTTP fetching, and documentation checks now avoid redundant work and extra D1 calls: `house_style.dart` and the docs checkers hoist repeated patterns and memoize repository reads (PR #23); `DailyRun`, `EditionPublisher`, `RetractionSweep`, `StudyStore`, and `StoryStore` defer `source_text` loading until studies are selected, reuse loaded `SignedEdition` records, and project narrow sweep metadata (PR #26); `SafeHttpClient` reuses keep-alive HTTPS connections with strict per-hop address checks and closes cleanly in `PipelineSetup.use`, while `worker_queue.dart` bounds concurrent checks to four workers in order (PR #27); and `Intake`, `RunLog`, `StoryStore`, and `StudyStore` batch D1 writes and hydration via `seenPages`, `recordSources`, `decideMany`, `recordChecks`, `byIds`, and `recordSweep` (PR #29).
- Prespecified Phase 3 interim analyses that pass settlement now carry the badge `Phase 3 interim analysis` (or `Phase 2/3 interim analysis` for combined phase 2/3). EMA, MHRA, and Health Canada regulatory decisions now carry `<Agency> approval`, `<Agency> conditional approval`, or `<Agency> decision` depending on the pathway. See [ADR-0017](docs/decisions/0017-round3-intake-and-evidence-stage-hardening.md).
- Engine, D1, alert, spend-ledger, HTML, and core model updates from Stitch Loop (non-CODEOWNERS batch): `safety_checks.dart` gates line scans with whole-file regex checks and hoists `_secretReference` and `_runLine` (PR #65); `checkLiveSite` runs HTTP probes with `runBounded(..., limit: 8)` in deterministic order (PR #66); `edition_vectors.dart` and `reader_vectors.dart` cache `sampleEditionSigner()`, `signedSampleEdition()`, and pre-opened immutable reader state (PR #67); `AlertDesk.raiseAll` batches alert creation per label with bounded concurrency across `DailyRun`, `RetractionSweep`, and `Watchdog` (PR #69); `pipeline_setup.dart`, `daily_run.dart`, `story_store.dart`, `run_log.dart`, and `watchdog.dart` batch schema migrations via `applySchemas`, reuse `revised.retractedIds`, batch `StoryStore.revise`, and run `Watchdog._look()` in two concurrent D1 reads via `RunLog.health()` (PR #74); `html_text.dart` and `fda_approvals_reader.dart` use single-pass `readArticle(page)`, `nodeText(Element)`, `maxItems` early exit, and `O(1)` boundary helpers (PR #76); `engine_context.dart` and `png_pixels.dart` reuse `encodeHex` from `chairside_core` (PR #79); `calendar_date.dart` deduplicates `utcEpochSecond` for `Edition` and `Story` (PR #80); `run_log.dart` and `study_store.dart` drop unused single-item `recordSource` and `recordCheck` (PR #86); and `spend_ledger.dart` removes non-atomic `reserveGemini` and `reserveNeurons` (PR #87).
- Website copy, print, layout, and scrim updates from Stitch Loop (PRs #72, #82, #89, #91, #92): `home_page.dart` and `editorial_standards_page.dart` describe `Words to know` in the first layer; `/support` opens FAQ `<details>` entries by default with `@media print` rules and desktop media queries scoped to `screen`; desktop grid tracks use `minmax(0, 1fr)` with fluid gutters and `overflow-wrap: anywhere` for 200 percent text resize; tall desktop viewports keep `.hero .sheet-page` pinned via `scroll-margin-top`; and open `.tool` sheets dim non-interactive `.sheet-page` text behind a scrim while hiding covered controls from tab order.
- CI, D1 index, spend guard, JSON parsing, core rule, and iOS service updates from Stitch Loop (CODEOWNERS batch): `migrations/0003_published_stories_indexes.sql` adds five indexes on `published_stories` while `StoryStore.waiting()` and `StudyStore.purgeExpiredSourceText()` switch to indexed join/exists plans (PR #63); `EditionDeck.follow`, `SavedStory.refreshed`, and `ReaderStateMachine.ingest` replace linear scans with `Set` and `Dictionary` lookups (PR #64); `ChairsideTheme` reuses resolved fonts per render, `Masthead` stabilizes scroll scaling, and `PageScroll` quantizes offsets in half-point steps while preserving endpoints (PR #68); `text.dart` optimizes `_endsSentence` without substring slicing (PR #70); `quantities.dart` splits word-number and pair tails out of `_scanner` (PR #71); `.github/actions/set-up-dart/action.yml` drops its redundant `~/.pub-cache` cache step (PR #78); `.github/workflows/ci.yml`, `.github/actionlint.yaml`, `safety_checks.dart`, `AGENTS.md`, and `docs/development.md` extend linting to `.githooks/*`, `.yaml` workflows, and composite action `inputs.*` interpolation (PR #81); `EditionFetcher.swift` removes unused `StayingPut` and tests `ChunkedDownloadDelegate` redirect refusal directly (PR #83); `text.dart` consolidates `anyCase` across rules and `approval_pathway.dart` (PR #84); `spend_guard.dart` drops unused `usedTodayNeurons` and `callsLeft` (PR #85); `house_style.dart` shares `longDashPattern` and `curlyQuotePattern` with `language.dart` (PR #88); and `JsonObject.parse` standardizes JSON format errors across core, engine, and storage loaders (PR #90).
- Study notes on iOS and in the Flutter design twin now render the shared source citation line (`publisher`, publication date, and available `NCT`, `PMID`, and `DOI` identifiers with non-breaking middle-dot separators), matching Visit prep cards while keeping read-aloud scripts unchanged (PR #97).

### Fixed

- Shadow rehearsal `51820336964` issues (`#101` to `#106`): raised `max_output_tokens` in `config/ai_models.json` to `2,400` for `audit_quotes` and `1,200` for `audit_editorial` (keeping all spend caps, the `8,000`-Neuron stop, and `8` daily calls unchanged) with `verified_on` set to `2026-12-25`; updated `isMedicineName` in `limits.dart` to recognize non-common four-letter FDA biologic suffixes and unambiguous oncology enzyme and biologic INN stems while rejecting false friends; stopped `checkVerbatimQuotes` in `quotes.dart` from emitting duplicate `verbatimQuoteUnmatched` findings on unsupported claims with empty quotes and unified Unicode `>=` and `<=` comparison signs; and clarified `prompts/audit_quotes.v1.md` and `prompts/audit_editorial.v1.md` for fenced metadata, regulatory pathway definitions, quote length minimums, and single-arm accelerated approvals. See [ADR-0020](docs/decisions/0020-auditor-output-limits-and-rehearsal-rule-fixes.md).
- Visit Prep programmatic focus anchors in Flutter set `skipTraversal: true` and render a 3px `FocusRing` after removing a saved story, and iOS `VisitPrepSheet` mirrors `EditionScreen`'s dual `@AccessibilityFocusState` and gated `@FocusState` handoff (PR #73).
- Reading-screen keyboard navigation visits active story controls in reading order before entering the dock in tool-to-turn order and scrolls focused controls strictly clear of the floating dock and its fade band via `FocusReveal` in Flutter and `.safeAreaInset` coordination in iOS (PR #75).
- The Filter sheet close button shows `Done (0 saved stories)` (`filterDoneSavedZero`) when the Saved filter is active with zero saved stories on iOS and Flutter, while keeping `Done (0 stories today)` for empty topic filters (PR #93).
- `EditionScreen` centralizes VoiceOver notice announcements above the `.id(page)` subtree through `NoticeAnnouncementPlanner`, coalescing simultaneous notices in priority order and queuing them politely after focus handoff or closed sheets instead of repeating on page turns (PR #94).
- Removing the only or final saved story while reading in Saved mode keeps the non-expiring inline undo bar visible on the empty Saved notice page and the Saved resting page (hidden behind open modal sheets), suppresses the resting-page review prompt timer while an undo record is active, and jumps directly back to the restored story and its private question on Undo (PR #96).
- Retracted saved story notices and the `Review Visit prep` action appear on every story page and on the resting page in both Flutter and SwiftUI, and the Visit prep dock button shows an attention-styled count label (`Visit (N)`) across one-row, two-row, and stacked layouts until all retracted stories are removed (PR #98).
- Variable-height sheet close buttons (`MainButton` with `height == nil` on iOS and `onOneLine: false` in Flutter `ReaderSheet`) now wrap whole words across lines at large text sizes with matching sheet detent height calculation, and `AuditedScreen.visibleWords` maps spoken control labels back to their drawn text before measuring Dynamic Type room.
- `publish-corrections.yml` no longer declares `CLOUDFLARE_API_TOKEN` under `on.workflow_call.secrets`, and `daily-edition.yml`, `editorial-override.yml`, and `retraction-sweep.yml` no longer pass it from caller jobs without an environment, so the `website` job reads the token directly from the `site` GitHub Environment (PR #42).
- `tool/api_docs.sh` now records and waits on each background `dart doc` PID individually so non-zero exit codes are never missed, and `ios/collect_pictures.sh` counts screenshots with a bash `nullglob` array instead of parsing `ls` output (PR #44).
- Mobile and design-token accessibility improvements from Stitch Loop are integrated across Flutter, iOS, and the website tokens: saved story question fields and remove buttons in visit prep now carry headline-scoped accessible labels, announce removals, and move focus to the next card or empty notice (PR #16); dock keyboard focus order stays consistent for either thumb side with visible focus rings on buttons and fields and lifecycle-scoped page focus handoff (PR #17); and `light` in `config/design_tokens.json` is recalibrated to warm ochre (`#865D1B` in `daylight` and `#714D12` in `daylight_high_contrast`) with `TokenRule.lightContrast` enforcing at least 3.0 to 1 in standard palettes and 6.0 to 1 in high-contrast palettes against `canvas` and `inset` (PR #18). See [ADR-0018](docs/decisions/0018-daylight-lit-pane-contrast-and-validator-rule.md).
- Five website accessibility improvements from Stitch Loop are now integrated together with zero scripts: editorial tables sit inside keyboard-focusable `.table-scroll` regions with native table display (`editorial_standards_page.dart`); `site.css` adds transparent structural borders and `@media (forced-colors: active)` rules for controls, focus rings, inline drawings, and the dock while hiding decorative washes; `html` drops `text-size-adjust: none` and `.device` / `.page-end` / `.rest` use a viewport-bounded flex column layout so text zoom and short screens never clip the resting card; `DeviceStudio` replaces hidden `studio-page` radios with focusable fragment links (`nav.turns`) and CSS `:target` rules (with `.page-end:target` staying `display: flex`) plus `aria-labelledby` story regions; and `.sheet-page` / `.sheet-body` declare `scroll-padding` while open `.tool` sheets hide covered `.sheet-page` controls with `visibility: hidden` so background elements leave the tab order without losing scroll position.
- A Round-3 adversarial audit on the real Dart VM (3.14.5) at `ca896bc` closed gaps across all five previously uncovered surfaces while keeping 58 code rules. `approval_pathway.dart` now recognizes Japanese conditional early approval, Australian provisional approval, EU marketing authorisation under exceptional circumstances, and Canadian `NOC/c`, requires a conversion verb for replacement clauses, and binds past years directly to each early approval mention instead of borrowing unrelated readout years. `trial_design.dart` and `decision.dart` now recognize randomized phase 3 design inside subordinate report clauses and "by chance" allocation, while blocking subgroup-only, post-hoc, exploratory, unplanned, and early-cutoff (below 50 percent of planned events) analyses from `phase3_trial`. `freshness.dart` and `decision.dart` now recognize pooled analyses of trials, systematic literature reviews, and unhyphenated meta analysis titles, stop trailing background review clauses from mislabelling primary randomized trials, and refuse empty reviews that found no eligible trials. `prefilter.dart` now catches investor subdomains and paths, unparenthesized stock tickers, unhyphenated forward looking statements, corporate boilerplate, present-tense corporate announcements, company releases under `nci_*`, present-tense protocols, recruiting registry statuses, in-body "trial in progress" text, power-calculation-only design papers, and "this trial will evaluate" protocols paired with earlier trial results.

## 2026-12-24

### Security

- `visibleText` and `publicText` now strip Unicode variation selectors (`U+FE00` to `U+FE0F` and `U+E0100` to `U+E01EF`) and other invisible filler marks. `normalizeClinicalText` and verbatim quote matching share the same `visibleText` filter.
- Added the two Ed25519 public signing keys (`2027-01` and `2027-02`) to `config/edition_keys.json` and generated the Dart and Swift contracts from them.

### Added

- A 58th rule in code (`directMedicalAdvice`) refuses direct treatment or dosing instructions addressed to readers in any field of a story card. See [ADR-0016](docs/decisions/0016-adversarial-rule-hardening-and-medical-advice-rule.md).
- Every screen passes Apple's accessibility audit on four simulators, from the smallest iPhone to the 13-inch iPad. [Accessibility](docs/accessibility.md#when-apples-audit-is-wrong) says which complaints do not count.

### Changed

- Apple's accessibility audit now runs on the smallest phone (`320x568`) and the 13-inch iPad at the standard and `3.1x` largest text sizes across all four palettes and Reduce Motion, while all four simulators continue to run every reader journey and take App Store screenshots.
- A low sheet is an eighth taller than its words need, so that the next larger text size still fits.
- Complaints of Apple's accessibility audit about clipped words and about words without a name are measured too. The log names each complaint that does not count, with the reason.
- Where Apple's audit does not finish, the page moves a little before the audit starts again.
- On a branch, a newer commit stops the older run of the iOS tests. On `main` nothing does. The four devices take turns on two of GitHub's Macs.

### Fixed

- A Round-2 adversarial audit of 24 invented cases closed gaps across editorial rules, classification gates, and quote matching. `provesLongerSurvival` now refuses noninferiority, worse survival direction, shared-verb progression/survival splits with crossing intervals, and positive biomarker subsets when the full population did not improve, while `survivalClaimIn` ignores unrelated "no difference in side effects" caveats and reads `X of Y` death count pairs. `directMedicalAdvice` catches bare dosing orders, third-person mandates, and medicine names while allowing subject phrases such as "Lower doses of..."; `hypeCure` catches contractions (`won't`, `cannot`); and `isDoubted` strips completed leading concessions (`Although ...,`). `grounding.dart` now catches `"42 percent of melanoma patients"` and `"dropped 42 percent"` relative framing, keeps safety absolute measures working for safety relative claims, strips `"disease control"` before checking comparator synonyms, and flags `"chance decided"` and `"more than with standard treatment"` on single-arm studies. `balance.dart` stops treating `"early breast cancer"` or `"small cell"` as study limits, adds fatal and hospitalization harms, and recognizes symptom occurrence wording. `numbers.dart` and `quantities.dart` preserve negative signs, require a true 50 percent reduction for `"cut in half"`, and strip criteria version labels such as `RECIST 1.1` before reading ratios. `endpoints.dart` treats present-tense `"live N months"` as survival, recognizes `"delayed the growth"` as progression-free survival, and keeps number lists bound to their own clause. `quotes.dart` matches ISO publication dates, publisher names, and text containing hidden marks. `freshness.dart`, `prefilter.dart`, `trial_design.dart`, `scoring.dart`, and `approval_pathway.dart` now reject `"Guideline-concordant"` cohorts, `"Comment on"` titles, single-arm lead-ins over combined registry metadata, earlier-trial progression ratios, and `"first accelerated approval"` or trial-start-year notices while allowing cancer recurrence risk trials and multi-line ClinicalTrials.gov progression ratios.

- An adversarial audit of 20 invented oncology cases exposed gaps in the deterministic editorial rules. Code now splits coordinated `and` clauses before checking survival significance, carries subgroup limits across an introducing sentence, treats bare landmark alive percentages and unadjusted raw death counts as survival claims, refuses birthday/milestone longevity promises, checks hazard ratio complements framed as a risk level, matches absolute group numbers against the same outcome family, recognizes "ahead of" and "against" comparators and "winner" wording, refuses invented randomization or placebo descriptions, blocks separate-sentence promises that cancer will not return, and requires a real harm or limit in a takeaway's text rather than only its label. A 95% to 99% hazard ratio confidence interval wholly below 1.0 now counts as survival proof, and a final mature survival analysis supersedes a clearly historical interim immature look.
- Cloudflare D1 sends JSON numbers to SQLite as floating-point values, so recording a retry with `json_set` wrote `1.0` instead of `1` and stopped the next run when it read pending studies back. `StudyStore.tryLater` now casts the retry count to an integer, `StudyStore` accepts whole floating-point retry counts written earlier, and `FakeD1` binds numbers as floating-point values in tests.
- In the first live rehearsal, Gemini Helium ran out of its output limit while thinking: five of nine sorting calls stopped at 400 tokens, and all three card drafts at `medium` thinking used all 2,400 tokens before writing JSON. Both stages now use `low` thinking with limits of 1,600 and 4,000 output tokens, still within the $0.05 cap for one call.
- On the first page, "Story 1 of 6" slipped out of sight while the header folded.
- On the first page, the folded header still counted as an open one for assistive technology. On a small screen the system then said that buttons in plain sight could not be pressed.
- The note about a failed run of the iOS tests was missing when there was too much to say.

## 2026-12-23

The first version. Nothing has run live, and nothing has been published.

### Security

- Editions are signed with Ed25519, and the app checks the signature before it reads the content.
- Two trusted keys, so that one can replace the other. Both are marked placeholders until the owner makes the real ones.
- Every call to Gemini is sent with `"store": false`, the key in a header, and a limit on its output.
- Four spending caps, with a ledger that must answer before a call goes out.
- The web client accepts only public addresses, `https`, and port 443, and checks each redirect again.
- Every GitHub Action is pinned to a commit. Secrets reach single steps and only on `main`.
- Each build of the app is searched for test code, sample stories, code from other companies, and calls that could tell one device from another.

### Added

- `chairside_core`: the edition format, 57 editorial rules with passing and failing tests, budget math, contrast math, and the logic for readers.
- `chairside_engine`: readers for 12 public sources, checks for retractions, clients for Gemini Helium and Workers AI, the daily run, the weekly sweep, overrides, reports, and a publisher written in Dart.
- `chairside_site`: the website without scripts, with a demonstration of the app in plain HTML and CSS.
- The iPhone and iPad app in Swift 6 and SwiftUI, without any package.
- `chairside_flutter`: a twin of the app that tests every screen on Linux.
- The design "window light on a folded page", with four palettes and three open fonts.
- Workflows for tests, the daily edition, the sweep, overrides, costs, the website, the wiki, and releases to TestFlight.
- Documentation, 13 decision records, a wiki, three guides for maintainers, and ten checks that keep them true.

### Changed

- The expected cost of Gemini is $3 to $10 a month, measured from real requests. The plan had expected $4.85.
- The pages say that Google keeps requests for 55 days to detect misuse. The plan had called this zero retention.
- The rules also refuse beating, defeating, or conquering a cancer, and a break through written as two words.

### Fixed

A review with fresh eyes found faults in the pipeline before its first live run. Each got a test that failed first.

- A claim of longer survival in other words, such as "survival improved" or "less likely to die", got past the rule.
- "Half of the people" was accepted whenever the source gave any median.
- A false "this was not reported" did not stop a card, even when an auditor had noticed it.
- An earlier trial could be called phase 3 because its text said that a phase 3 trial was planned.
- A study that was still looking for people could pass as news when it mentioned earlier results.
- A notice that names a full and an accelerated approval could get the label of the full one on a model's word.
- A study could wait so long for its turn that it was no longer news.
- The second paper about a trial was lost, or had its own story next to the first one.
- Tables from ClinicalTrials.gov were counted out of the wrong number of people, and long ones pushed out side effects and deaths.
- An edition whose upload could not be confirmed was forgotten, together with its stories. The next run now sends it again.
- A second notice about the same story opened no issue, and dismissing the first one dismissed both.
- One damaged page or one failed secure connection ended the whole run, and two broken pages hid the rest of their source for weeks.
- The cap for a single call in the settings file could not be lowered.

A second review looked at the app for iPhone and iPad.

- A retracted story among the saved ones was read aloud without its warning.
- An edition without stories hid the lines about a missing connection, a failed check, or a late edition.
- On a full device the new edition was lost, and the older one was refused at the next start without a connection.
- "You're offline" stayed after the reader came back with a connection, and a return during the first request was forgotten.
- A long number such as "more than 11 months" left no room for the words under its bar.

Tests on simulators, with Apple's accessibility audit among them, found the rest.

- The app stopped when the filter for saved stories had nothing to show.
- The lines under the name rested half faded when a reader stopped in the middle of folding the header.
- VoiceOver called the control for the study notes plain text, and a finger that explores the screen found only its words.
- On an iPad, `Done` left a sheet open once a story was saved, because the app took a small difference between two sizes for a keyboard.
- In a small window on an iPad, the buttons of the window covered the first letters of the name.

A third review looked at the website, the twin, and the workflows.

- The job that updates the corrections page would have run without its key.
- A retraction that got stuck on its way reached readers a day later, while the corrections page said nothing about it.
- A retraction that waited for another run could be cancelled by a newer one.
- Two runs could replace the website at the same time, and the older one could win.
- Among the saved stories, removing one could open another in place of the story on the screen.
