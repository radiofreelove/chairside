# Modern 2027 design system: window light on a folded page

- Status: accepted
- Date: 2026-12-23

## Context

People read Chairside in infusion chairs, waiting rooms, and beds. Many are tired, some have migraines or shaking hands, and some share the device. The look has to be calm and unmistakable, and it has to hold up at 3.1 times normal text size on a 320 by 568 point screen.

An earlier look used brown and beige, left the top quarter of a small phone empty, and ended in a flat bar with five equal slots. None of that comes back. The checks refuse the retired colors by value.

The hard floors are fixed in advance: contrast, blue ceiling, target sizes, text scale, and motion. [`design_test.dart`](../../packages/chairside_core/test/design_test.dart) checks each one against [`config/design_tokens.json`](../../config/design_tokens.json), and it also proves that each check fails on a palette that breaks it.

## Decision

### The idea

Infusion rooms have windows, and people sit beside them for hours. Chairside looks like window light falling across a folded sheet of paper.

The window has six panes because an edition has six stories at most. The same six panes do four jobs:

- **Masthead:** a soft patch of light behind the date. It is a wash of color with full text contrast on top of it, not a picture.
- **Progress rail:** one small pane per story. Panes for stories read so far are lit, and a short bar marks the current one. The words `Story 2 of 6` always stand beside it. The second number is how many stories the day's edition has, so it is six at most.
- **Evidence meter:** four panes that rise like steps. Filled panes show how settled the finding is, and the words say the same thing.
- **End card:** the whole window, lit, above the words `You're all caught up for today. Rest easy.`

That is the one bold element. Everything around it stays quiet: no shadows, no gradients, no ornament.

### Two rules that decide most details

1. **Paper is square, touch is round.** Sheets have 3 point corners. Anything that can be pressed is a capsule. A reader never has to guess what responds.
2. **The page has a crease.** The first layer lies on the lit side of a fold. The shaded side holds numbers and study notes. Color marks the fold, and a line is never needed.

### Palettes

Daylight is a pale mineral gray with a trace of plum. Evening is a warm graphite with the same trace. Accents are moss, clay, and heather. Lit panes are warm ochre by day and straw in the evening. No surface is hospital blue, and nothing is pure black or pure white.

| Role | `daylight` | `evening` | `daylight_high_contrast` | `evening_high_contrast` |
| --- | --- | --- | --- | --- |
| Canvas | `#DCD6DA` | `#201B21` | `#F0ECEE` | `#110D12` |
| Card | `#ECE8EA` | `#2A242B` | `#FAF8F8` | `#1A151B` |
| Inset | `#E3DDE1` | `#352E37` | `#EAE5E8` | `#251F27` |
| Dock | `#F2EFF0` | `#3A323C` | `#FCFAFA` | `#2B242D` |
| Wash of light | `#EFE4D3` | `#43383A` | `#FBF0DA` | `#33292B` |
| Primary text | `#2F2131` | `#F0E7E3` | `#1C121D` | `#FBF6F2` |
| Secondary text | `#544452` | `#CDC1C8` | `#3A2D39` | `#E6DCE2` |
| Control border | `#7A6A77` | `#94858F` | `#58495A` | `#B8AAB5` |
| Lit pane | `#865D1B` | `#EBCB92` | `#714D12` | `#FFDC98` |
| Positive accent | `#36512F` | `#B1CAA1` | `#213C1C` | `#C9E3B8` |
| Attention accent | `#7F331F` | `#EDB09A` | `#672110` | `#FFCAB5` |
| Info accent | `#54407A` | `#CDBFEA` | `#3B2A5E` | `#E0D4F9` |
| Main button | `#3D2A40` | `#EBCB92` | `#2A1A2C` | `#FFDC98` |
| Main button label | `#F7EFE6` | `#2A2029` | `#FBF7F2` | `#1C121D` |

The website adds four surfaces per look: a lit page, a shaded page, and light on each. They are in `web_palettes` in the token file.

The lowest measured WCAG 2.2 ratio in each group, across every surface where that color appears:

| Group | Floor | `daylight` | `evening` | `daylight_high_contrast` | `evening_high_contrast` |
| --- | --- | --- | --- | --- | --- |
| Primary text | 7.0 | 10.61 | 9.24 | 14.62 | 13.11 |
| Secondary text | 6.0, or 7.0 in high contrast | 6.31 | 6.46 | 10.45 | 10.52 |
| Control border | 3.0 | 3.53 | 3.53 | 6.71 | 6.79 |
| Lit pane | 3.0, or 6.0 in high contrast | 4.08 | 8.45 | 6.09 | 12.23 |
| Accent text | 4.5 | 6.13 | 6.63 | 9.36 | 10.31 |
| Main button label | 7.0 | 11.50 | 10.09 | 15.35 | 13.82 |

The app follows the device's light or dark setting, and the Comfort sheet can override it. High contrast follows the device's Increase Contrast setting.

### Type

Ten display, seventeen body, and five monospace families under the SIL Open Font License were set side by side in real Chairside sentences. The body and monospace candidates also went through a blur test: each pair of easily confused characters was drawn at the same letter height, blurred, aligned as closely as possible, and compared. A larger difference means the pair stays easier to tell apart.

| Role | Bundled as | Made from | Why |
| --- | --- | --- | --- |
| Headlines | Chairside Display | Piazzolla | Sturdy strokes with little contrast survive glare and low light. It set the test headline in 4 lines where the other nine took 5. |
| Body | Chairside Text | IBM Plex Sans | Open shapes and a clear `Il1O0`. The blurred `5` and `6` differed by 0.08, against 0.04 for Atkinson Hyperlegible Next, and `l` and `1` by 0.14 against 0.06. |
| Numbers, badges, dates | Chairside Figures | Red Hat Mono | Its hardest pairs of figures stayed the most distinct of the five monospace families in the same test, and its letterforms are calm. |

The blur test is a comparison made for this project on drawn letters. It is not a study with readers.

In the app, text grows to 3.1 times its size. Paragraphs grow in full. A headline stops at 56 points, and never before it has doubled. When its longest word is wider than the column, a headline or the label of a button shrinks until that word fits, to 1.75 times its size at the least, so that words stay whole. `TextScaleTokens` holds both rules, and the shared test vectors carry them to the iOS app.

The website sets the same three families larger. Body text runs from 17 to 18 pixels and grows with the window, and the main headline runs from 40 to 64. Nothing on the website is smaller than 15 pixels.

All three families are under the SIL Open Font License 1.1. IBM reserves the name `Plex` and Red Hat reserves the name `Red Hat`, so the shortened copies carry new names. Digests, sources, and changes are in [`assets/fonts/fonts.json`](../../assets/fonts/fonts.json), and [`fonts_test.dart`](../../packages/chairside_core/test/fonts_test.dart) reads the names out of the files.

### Page

An edition is a short stack of pages, one story on each, with the resting card as the last page. Nothing scrolls without end. Pages turn with the buttons in the dock. There is no swipe between pages to learn, or to set off by accident.

The first page opens with the masthead and room to breathe: name, date, presence line, and the notice that this is automated and educational. It is under a quarter of the smallest screen. As the reader scrolls it collapses to a 72 point strip with the name and the rail. A line stays in full strength until the rail comes near and then goes at once, because a reader can stop anywhere and nothing may rest half faded. Later pages start with that strip, so their stories get the space. Above 2.0 times text size the strip scrolls away with the page.

Text runs in one column of at most 680 points. Below 360 points the side margin drops from 20 to 16.

When a story's first paragraph compares two numbers in the same unit, a pair of bars repeats them on the shaded side of the fold. The captions are exact pieces of the story's own sentence. Assistive technology skips the bars, because the sentence already says it.

### Dock

The dock floats 8 points from the edges. It is level, with the same corner on every side, and that corner follows the curve of the buttons inside it. The thumb decides where a button stands, not how the dock is shaped: what a reader presses most is closest to the thumb.

It holds six buttons, each at least 56 points wide and high with 8 points between them. They are `Filter`, `Comfort`, `Visit prep`, `About`, `Previous`, and `Next story`. Nothing hides behind a menu. The first story has no `Previous`, and on the last page the main button says `Back to top`.

| Room | Arrangement |
| --- | --- |
| A phone held upright | Two rows. The four tools stand above `Previous` and the main button. |
| 600 points of width or more | The same two groups side by side. On the first story, the main button also fills the place of `Previous`. |
| Text above 2.0 times, or too little width for four full labels | The main button stays in the dock by itself. The other five follow the story as full-width rows. |

Six buttons of that size need a screen 404 points wide before their words need any more, so they cannot share one row on most phones. `DockTokens.layoutFor` holds the rule, and the shared test vectors carry it to the iOS app.

The main button sits on the side of the reader's thumb. For the left hand, `Previous` and the main button trade places on a phone, and the two groups trade places on a wide screen. The tools keep their order, and none of them moves from one page to the next, so a reader can learn their places. A screen reader hears the tools, `Previous`, and the main button in that order for either hand.

The dock is slightly translucent, and solid when Reduce Transparency is on. A story fades out behind it and never shows below it. A long sheet fades out the same way above `Done`.

### Motion

| Moment | Seconds | With Reduce Motion |
| --- | --- | --- |
| Light arrives once, when an edition opens | 0.9 | 0.0 |
| Study notes unfold | 0.32 | 0.0 |
| The edition moves to another story | 0.42 | 0.0 |
| A control answers a press | 0.12 | 0.0 |

Nothing else moves.

### Icon

An open, folded sheet with three panes of light on each side. The light changes direction at the fold. It shows no ribbon, cross, heart, or pill, and it says nothing about health to someone who glances at a shared device. The name under it is `Chairside`.

It has a standard, a dark, and a tinted version, because iOS asks for all three. All of them come from one drawing in the token file, and the website uses the standard one.

## Consequences

- One file, `config/design_tokens.json`, feeds the website, the Flutter design twin, and the iOS app through generated code. The panes and the line icons are drawn from one list of shapes in `chairside_core`, and the shared test vectors carry the panes to the iOS app.
- The token file has to pass seventeen design rules before a change can merge.
- The panes carry meaning, so they never appear as decoration elsewhere.
- Two rows take 64 points more of a phone than one row would. The short strip on later pages gives that space back to the story.
- Renamed fonts are less recognizable to designers. The notices name each original.

## Alternatives considered

- **Stone and botanical monograph.** Calm, but close to many wellness products, and it gave the progress rail and the evidence meter nothing to say.
- **A long vertical feed with a stop.** Easier to build. One story per page makes the end visible from the start and keeps each story whole.
- **A dock whose top edge slopes toward the thumb.** The slope was meant to point to the main button. In review it looked crooked, so the dock is level.
- **A `Menu` button that holds the four tools.** It fit every phone in one row, but it hid most of the dock and put each tool one press further away. In review it looked worse.
- **One row, with `Previous` somewhere else.** It saves 64 points. It also moves `Previous` out of the thumb's reach, and four tools with their words fill a 320 point screen by themselves.
- **Source Serif 4 with Atkinson Hyperlegible Next.** Both were in the comparison. The chosen display face set shorter, and the chosen body face separated more of the hard pairs.
