# UI and styling reference: "Paper and ink"

Replaces the earlier ring-based direction and its borrowed Kofe Flow palette (dropped). Behaviour principles from Kofe Flow still hold; the look is ours.

## Principles

1. **Time stays in sight.** The countdown is in the menu bar and on the iPhone Lock Screen. The app window is secondary.
2. **One tap when rhythm changes.** Start, pause, extend, skip, reset, stop: each one tap from the main surface.
3. **Quiet by default.** No badges, no streak guilt, no confetti. One loud colour, used only for the running focus.
4. **Time, not tasks.** A block has a free-text label. No task lists.
5. **Typographic, not dashboard.** The numbers are the interface. A serif countdown, a thin rule, plain words. No ring, no cards inside cards.
6. **Every block is signed.** You and your agents hold the same timer, so wherever a block is shown, it says in words who started it.
7. **Platform-native behaviour.** System controls, system materials, SF Symbols, standard tab bar and settings. The look is ours, the interaction is Apple's.

## Concept

A paper notebook with one red pen. Warm off-white paper, near-black ink, and a single vermilion accent that appears only while a focus block runs (the rule, the glyph, the primary button). Breaks are slate blue, calm and cool. Everything else is ink on paper.

## Tokens (source of truth: `spec/tokens.json`)

To change one, change `spec/tokens.json`, then run `checks/lib/tokens-write`. It makes `apple/shared/Sources/PomoUI/Tokens.swift`, which nobody edits by hand, and refuses a pair of colours in the `contrast` list that is too weak. A test runs `checks/lib/tokens-write --check`.

### Colour

| Token | Light | Dark | Use |
| --- | --- | --- | --- |
| `ground` | `#F5F0E6` | `#14110F` | Window and screen background |
| `raised` | `#FFFDF8` | `#1E1A17` | Panel body, sheets, text fields |
| `ink` | `#1B1613` | `#F3EDE2` | Primary text, ink buttons |
| `muted` | `#6F655B` | `#A39789` | Secondary text, idle rule track |
| `accent` | `#D63A22` | `#FF6A4D` | Focus phase: rule, glyph, Start button, the running block and the line for now in the week picture |
| `on-accent` | `#FFFFFF` | `#14110F` | Text on an `accent` fill |
| `break` | `#4D5B6B` | `#8FA3B8` | Break phase: rule, glyph |
| `danger` | `#A12A1B` | `#E5806C` | Confirm-destructive text only |
| `line` | `#1B161320` | `#F3EDE226` | Dividers, field underlines |

Rules: text on `ground` or `raised` is always `ink` or `muted` (both pass 4.5:1). `accent` is never body text; as a fill it carries `on-accent` text. Phase is never colour alone: the phase name and glyph always show.

### Type

Ordinary text is one of Apple's text styles, so it is 13 points on the Mac and 17 on iPhone and follows Dynamic Type without a second list. Only the countdown and the figures have a size of our own.

| Token | Face | Size | Use |
| --- | --- | --- | --- |
| `heading` | system sans | headline | The phase ("Focus", "Short break", "Paused") and headings; no capitals, no extra tracking |
| `body` | system sans | body | Labels, buttons |
| `small` | system sans | subheadline | Captions, footers, sync line |
| `title` | system sans | title2 | The label of the live block |
| `display` | system sans | largeTitle | Not used yet |
| `countdown-popover`, `countdown-phone`, `countdown-activity` | system serif (New York), monospaced digits, medium; bold in the Live Activity | 110, 144, 56 | The countdown: left-aligned; tabular so it never jitters; shrinks to the width it has instead of being cut |
| `figure` | system serif, medium, monospaced digits | 28 | Totals in Statistics |

Two faces are written in Swift, because they are a style and not a value: `numeral` (New York at body size, monospaced digits: today's total, lengths, ranked times) and the signature.

Numbers are always upright. Italic is used for the signature and nothing else, so italic means "signed".

### Signature

"started by ***claude***", "started by ***you***": New York italic in full `ink`, directly under the label, in the same words everywhere. The name is the one in the block's Source. It stays on one line; a name that is too long is cut in its middle, the words before it never. At accessibility text sizes the line wraps instead. VoiceOver reads it as one phrase. No icon or colour stands for an agent, because either would have to be learned.

### Shape and spacing

- Spacing steps 4, 8, 12, 16, 24, 40. Screen margins 24 (iPhone), 16 (Mac panel).
- Corner radius: 10 for controls and fields, 14 for the panel and sheets. The buttons of the Timer are capsules on both platforms, as Apple's own are.
- The progress **rule** is 3 pt tall (4 pt on iPhone), square ends, full width. It starts full and shortens from the right as time passes; the idle track is `line`. No ring anywhere.

### Motion

- The rule length and the line for now in the week picture move continuously with the clock (no easing jumps). Phase change is a 200 ms cross-fade of colour and glyph. Reduce Motion: the rule updates once per second, the line for now steps without animation, and the cross-fade becomes an instant swap.

### Icons

SF Symbols. Phase glyph: filled circle (focus, `accent` colour), open circle (idle, and a block that has reached its end, `ink`), pause bars (paused, `muted`), cup (break, `break`). In the menu bar every glyph is a template image, so the system colours it.

## Surfaces

### Mac panel (width 300, padding 16)

It opens under the menu bar item, takes typing at once without bringing Pomo to the front, and closes on Escape, ⌘W, a click elsewhere or a second click on the item. It opens and closes without motion. Everything down to the main button has one height in every state, so the button never moves. Top to bottom:

1. The state: "**Focus** until 10:25", "**Paused**, Focus", "**Ready**".
2. Countdown, 110 pt serif at most, left-aligned, as wide as the panel allows, and the 3 pt rule under it.
3. Idle: the field "What are you working on?" with an underline, and the cursor in it. Live: the label in `title`, semibold, with the signature under it. A live label is text until you click it or press ⌘L, so nothing typed can rename a block an agent just started.
4. Main button, a capsule 32 pt high: "Start focus" in `accent`; "Start short break", "Pause", "Resume" in `ink`, and at `00:00` a disabled "Finishing…" until the timer closes the block. The global shortcut stands at its right. Return presses it; Return held down does nothing more.
5. Under it: Apple's segmented control for the kind while idle, or +5 min, Skip, Reset, Stop while live. Stop asks no confirmation.
6. A thin line, "Today" with its total, then Statistics, Settings and Quit in words.

When the timer cannot be reached, the upper part says so in plain words and the main button is "Try again".

**The Pomo window** has the same content under a title bar. It opens at the first launch, with one more line that says where Pomo lives, and whenever Pomo is opened again, because the system may hide the menu bar item.

Every action has a key, the same in the panel, the Timer menu and the tooltips. Settings lists them.

### Mac menu bar item

Glyph plus `mm:ss` in the menu bar's system font, monospaced digits. Idle: glyph only. It is one width while running, paused and in a break, so nothing beside it moves.

### iPhone Timer screen

Two tabs, Timer and Stats, in Apple's own tab bar with nothing painted behind it, tinted `ink`. Settings opens as a sheet from a round gear button at the top right of both. The Timer has no title and no bar: the page scrolls as one, the gear with it. Top to bottom:

1. The phase line, 44 pt high: "**Focus** until 10:25", "**Paused** Focus", "**Ready**", "**Completed**".
2. Countdown, 144 pt serif at most, as wide as the screen allows, and the 4 pt rule 12 pt under the line the digits stand on.
3. One place with the same height in every state, so the main button never moves. Idle: the field "What are you working on?" with a `muted` underline. Live: the label in `title`, semibold, with the signature under it. The label of a block you started can be edited there ("Add a label" while it has none), and shows its underline only then; an agent's is plain text. A long label shrinks to 0.8 and then ends in "…".
4. Main button, a capsule 52 pt high: "Start focus" in `accent`; "Start short break", "Pause", "Resume" in `ink`, and at `00:00` a disabled "Finishing…".
5. Under it, 44 pt: the segmented control for the kind while idle, or four grey capsules while live: +5 min, Skip, Reset, Stop. The grey is `line`; with Increase Contrast it is `raised` with an `ink` outline.
6. "Today" with its total at the right, then the signed blocks of today.
7. One `muted` sentence, only when the other devices could not be reached. When all is well there is no word about Sync.

When the timer's data cannot be opened, the phase line says "Timer unavailable", with the reason under it and "Try again". "Offline" is only for the network.

At accessibility text sizes the phase takes two lines, the label and the signature wrap, and the four buttons stand two by two or under each other.

### Stats

Mac: a window on `ground`, 780 × 640 at first and never smaller than 720 × 440. The week picture, `full`, fills it. A column of 184 pt at the right holds the live block with its time left, the last seven days with blocks and streak, "Who started it" and "Labels"; only the column scrolls. The window reads the blocks again by itself. An empty week is one sentence in the middle.

iPhone, under the large title "Stats":

1. Three figures over `small` captions: last 7 days and today, each with its number of blocks, and the streak. All three have one size, the largest up to `figure` that fits the width. At accessibility sizes they stand under each other.
2. The week picture, `small`, 300 pt high. A day is always chosen, today at first. On a 320 pt screen it reaches to 4 pt from the edges, so that each day stays 44 pt wide, and the hours stand in one line of words under it.
3. The chosen day with its total and its signed blocks.
4. "Who started it": the signature, blocks, time, and a bar 8 pt high, solid for yours and striped for an agent's. Then "Labels", and "Projects" only when a block has one, with bars of 4 pt in `ink`. The longest bar is the full width.

Before the first read the page is empty, with the room of the figures and the picture kept. After an error it says so in one sentence at the top and keeps the data it had.

### List of signed blocks (both platforms)

Finished focus blocks, newest first. Each row has a thin line above it, then the start time in `muted`, the label with the signature under it, and the length in `numeral` at the right. A block without a label says "No label". On iPhone a label takes at most two lines; on the Mac one, and the tooltip has all of it. A block that was skipped or stopped says so in a word after its length. With no blocks, one plain sentence says what will appear. At accessibility text sizes a row becomes a column and nothing is cut.

### Week picture (both platforms)

Seven days ending today, side by side, with one hour axis for all of them. The axis runs from the earliest to the latest block of the week in whole hours, at least five. A block is drawn from its start to its end on the clock, so its height includes pauses; its focused time is said in words. A block over midnight is split between its two days. The totals above the days are the Daemon's: a block counts on the day it started, and a live block only up to its last pause or resume.

- **Yours:** solid `ink`, nearly square corners (2), label in `ground`.
- **An agent's:** `raised` with an `ink` outline, a striped left edge, corners of 8, label in `ink`, and the agent's name in the form of the signature. Too low for an outline, it is stripes alone.
- **Running:** outlined in `accent` to its planned end and filled up to now, solid or striped by the same rule. Its words stand under it.
- **Now:** an `accent` line across today, wider than the blocks. It is left out when now lies outside the axis.

Words appear as the height allows: label and name, then the label alone, then none. The tooltip on the Mac and the VoiceOver label always give everything: label, signature, day, start, end, focused time and how it ended. Hour lines are `line`. No vertical lines, no cells, no empty days ahead: it is a record, not a calendar.

Two densities. `full`, for a window: day names with totals, and words in the blocks. `small`, for iPhone at about 345 points: shapes only, and a tap on a day selects it, and a tap on the selected day keeps it (a target at least 44 wide; the selected day gets a bar under its name and a `raised` ground).

### Settings and Devices

iPhone: a sheet with a Close button, closed by a swipe down too. Apple's form in Apple's colours, nothing painted: durations, a row that pushes Devices, and About. The scanner is pushed inside Devices. `danger` only for revoke and for errors.

Mac: Apple's own Settings window in Apple's colours, with four pages: Timer, General, Shortcuts, Devices. Each is as high as its rows; only a long list of devices scrolls. The pairing QR is always black on white with a 4-module quiet zone.

### Live Activity and widgets (iPhone)

Every colour is the dark one, whatever the system's appearance. Between two updates only the system's timer text and timer bar move, so everything else is worded to stay true: "until 10:25", never "17 minutes left".

**Lock Screen**, on `ground`, padding 14 and 18, never higher than 160:
1. The countdown at the left, and at the right one round button, 44, `ink` with a `ground` symbol: Pause, or Resume in the same place. On the dimmed Always-On screen it is an outline.
2. The rule, 4 pt. The system draws the running one and gives it rounded ends; the paused one is square and `muted`.
3. The label in semibold with the signature under it, and at the right the phase glyph with "Focus until 10:25" or "Paused". Without a label the signature takes its place. When label and phase do not fit side by side, the phase moves beside the signature, then loses its name ("until 10:25"), then everything but its glyph. The digits and the button never give way.

Text there stops growing at xxxLarge, because the system cuts what is below 160 points.

**Over while the app was closed:** "Done", "ended 10:25", an empty rule and no button.

**Dynamic Island.** Compact: glyph, and `mm:ss` in bold, no wider than its digits. Smallest: the time left in small bold digits over a short rule, or over a pause glyph while paused. Expanded: the Lock Screen's content, digits and button beside the camera. Compact and smallest do not follow the text size.

VoiceOver reads the whole as one sentence ("Focus, 17 minutes left, Review the sync tests, started by claude"), then the button.

**Home widget:** today's focus total in the `figure` size on `ground`, a vermilion dot when a block is running.

## Accessibility

- All controls labelled for VoiceOver. A pause and a resume are announced with the time left, and the end as such; never every second.
- 44 pt minimum touch targets on iPhone.
- Contrast: `ink` on `ground` and on `raised`, `muted`, `break` and `danger` on both, and `on-accent` on `accent` all at least 4.5:1; `accent` as a shape or line on `ground` and `raised` at least 3:1 (the `contrast` list of `spec/tokens.json`).
- Dynamic Type on iPhone: text follows the text styles. The countdown already fills the width, so it does not grow; the few words inside the week picture stop at xLarge, and VoiceOver has them in full.
- Reduce Motion, Increase Contrast (thin lines become `muted`; outlines, stripes and the line for now in the week picture get thicker), and both appearances supported.

## Not in the design

Rings, gradients, shadows beyond the system's own under the panel, cards within cards, task lists, account screens, upsell badges, onboarding carousels.
