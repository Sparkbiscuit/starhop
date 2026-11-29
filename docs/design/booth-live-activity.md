# Booth's Live Activity

**Ruling: build it, for iPhone, for the 1pm build.** Booth keeps the screen awake while it's up, but the phone still locks, gets swiped away to djay, or sits on its side charging beside the decks. The Live Activity keeps the night in sight from all three: the Lock Screen, the Dynamic Island, and StandBy. It's a glance, like Booth, and it carries Booth's rules into the system's frames: black, key colour as the only colour, and the hop line between Now and Up Next.

Sources: docs/design/booth.md (the three things on screen, Up Next in detail, the hop line, colour), docs/design/art-bar.md.

## What it shows

Two songs and the line between them, and nothing else:
- **Now:** title, key, BPM, and the position estimate ("≈ 2:58 / 3:41"), as Booth draws it under Now.
- **Up Next:** title, key (the played key, `⑂ 2B`, when the transition shifts it) and BPM. Then one line of how:
  - **Proven:** the cues, then the technique: "Out 3:12 → In 0:32 · Echo out". A missing cue is left out, and so is a missing technique. With neither, there's no line.
  - **Untried** (a Could Work or requested pick): the band word in its colour, a colon, then Mix check's reason in `boothInk2`, trick first, as in Could Work. For example, "Needs a trick: ride the pitch, 115 to 120 BPM…".
- **No Up Next:** "UP NEXT  Pick what's next" in `boothInk2`, as Booth says it. There's no hop line and no how line.

Not shown: the options, the constellation, the note, flames, the set's name. The note is too long for a glance and flames don't help mid-mix. The rest is Booth's.

## Lock Screen and StandBy

```
┌────────────────────────────────────────────┐  boothBlack
│ NOW                          ≈ 2:58 / 3:41 │  11pt label · 15pt mono, boothInk2
│ ┃ brand new chanel$            [2B]  126   │  17pt semibold, boothInk
│ ┃                                          │  the hop line, 2B into 2B
│ ┃ UP NEXT                                  │
│ ┃ Wasted                     ⑂[2B]  112    │  17pt semibold
│   Out 3:12 → In 0:32 · Echo out            │  15pt mono semibold, boothInk
└────────────────────────────────────────────┘
```

- **Background:** `activityBackgroundTint(.black)`, Booth's black. `activitySystemActionForegroundColor` is `boothInk`. 16pt insets all round, with the whole frame under the system's 160pt.
- **Labels:** NOW and UP NEXT are 11pt semibold with 0.08em tracking, in `ink3`. That's Booth's label style, and its one allowed use of `ink3` (4.6:1 on black).
- **Titles:** 17pt semibold `boothInk`, one line, cut at the tail. Now and Up Next are the same size: on the Lock Screen they're read as a pair.
- **Key badges:** Booth's badge at 13pt mono semibold: the code in its key colour on a 16% tint, 6pt corners. The BPM beside each is 15pt mono `boothInk2`, a whole number.
- **The hop line:** 2pt, on the left margin, from Now's title row down to Up Next's. It goes from Now's key colour into Up Next's (the played key if shifted), solid for proven and dashed (5, 4) for untried. It's the same line as Booth's, and the only drawing on the card.
- **Position estimate:** top right, "≈ " then a running timer, " / " and Now's length. Leave it out for the first song of the night, as Booth does.
- **Always-On and StandBy at night** (`isLuminanceReduced`): leave the position estimate out, since it would be stale. Everything else stays.
- **StandBy:** the system scales this layout up. Nothing extra is needed, and it's the best place for it: the phone on its side, charging, beside the decks.

## Dynamic Island

| Presentation | Shows | Detail |
|---|---|---|
| **Compact leading** | Now's key | The code ("2B") in its key colour, 13pt mono bold. No badge tint: the island is already black. |
| **Compact trailing** | Up Next's key | `arrow.right` at 10pt in `boothInk2`, then Up Next's code in its colour (the played key if shifted). **No Up Next:** `headphones` in `boothInk2`. |
| **Minimal** | Now's key | The code in its key colour. When another app's activity shares the island, this is the one that's kept. |
| **Expanded** | Now and Up Next | The table below. |

Expanded, by region:
```
┌ leading ───┬ center ─────────────────┬ trailing ┐
│ [2B]       │ brand new chanel$  126  │ ≈ 2:58   │
├────────────┴─────────────────────────┴──────────┤  bottom
│ ┃ UP NEXT  Wasted               ⑂[2B]  112      │
│ ┃ Out 3:12 → In 0:32 · Echo out                 │
└─────────────────────────────────────────────────┘
```
- **Leading:** Now's key badge.
- **Center:** Now's title and BPM.
- **Trailing:** "≈ " and the running position, with no length (no room).
- **Bottom:** the hop line on the left margin, then UP NEXT, Up Next's title, key and BPM, and the how line. With no Up Next it's "UP NEXT  Pick what's next".
- **`keylineTint`:** Now's key colour, so the island's rim carries what's playing.

## Colour

- **Black**, white ink, and key colours, exactly as in Booth.
- **Band colours** (`bandGood`, `bandTrick`, `bandHard`) appear only in an untried how line.
- **No gold, except Mixed In in the expanded island** (below). Gold in Booth is Mixed In, the hop itself, and nowhere else.
- **Key colours come from the app's `KeyPalette` (dark)**, compiled into the extension as `StarhopLink` is. Don't copy them into a second table. The content state carries key codes, not colours.

## When it starts, changes and ends

- **Starts** when the night has a Now: Booth opened from a set or a song, or the empty state's first pick. Booth opened empty starts nothing.
- **Updates** on Mixed In, Up Next chosen or cleared, Back, and a route's next song. Every update is silent: no `alertConfiguration`, so it never lights the screen or buzzes in a dark booth.
- **The position runs by itself:** `Text(timerInterval:)` from Mixed In's time minus Now's in cue. The app never updates the activity once a second. Booth's gold out cue (30 seconds before) stays in the app, since the activity would need an update at that moment to show it.
- **Ends** on End Night, at once (`.immediate`). Keep Going leaves it alone.
- **Relaunch:** Booth's night persists, so on launch:
  - a night with no activity starts one;
  - an activity with no night (a crash after End) is ended.
- **ActivityKit's 8-hour cap:** if the system ends the activity in a long night, the next update starts a new one.
- **A tap anywhere** opens Booth on the night: a new `starhop://booth` link, which the quick action's `BoothRequests` already answers by resuming the night or showing the empty state.

## Accessibility

- **VoiceOver:** Now and Up Next read as one element each, with Booth's own words ("Now, brand new chanel$, 2B, 126 BPM, about 2 minutes 58 in"; "Up next, Wasted, played in 2B, out at 3 12, in at 0 32, echo out"). The compact key codes read "Now in 2B" and "Up next in 2B".
- **Dynamic Type:** the system caps an activity's text. Titles stay one line, cut at the tail. The how line is the first thing cut.

## Strings (new, DRAFT)

- `booth.activity.position`: "≈ %@ / %@" (the running time, then the length)
- `booth.activity.spokenNow`: "Now, %@"
- `booth.activity.spokenUpNext`: "Up next, %@"
- **Reused:** NOW, UP NEXT and "Pick what's next" are Booth's own (`booth.label.now`, `booth.label.upNext`, `booth.pickNext`). So are the band words and the reason line.

## What the gate checks

On starhop-phone, through `shoot.sh` once the plumbing lands, with a debug flag that starts Booth's demo night and locks the screen, or by hand:
1. **Lock Screen, Up Next proven:** both titles, both keys, the hop line solid in two colours, and the cue line.
2. **Lock Screen, Up Next untried:** the dashed hop line, and "Needs a trick: …" with the trick first.
3. **Lock Screen, no Up Next:** "Pick what's next", with no line.
4. **Dynamic Island**, compact and expanded, over another app.
5. **End Night:** the activity is gone at once.

## Booth's language, 2026-11-29 (art-bar.md rule 16; before launch)

**This supersedes the labels, key badges, hop line, mono type and Mixed In's capsule specified above and in the afternoon ruling.** The activity was drawn on 2026-11-18, before rule 16, and it still carries what Nick named on Booth: a coloured rail down its side (the hop line with no star at either end), tinted chips for the keys, and a filled gold pill. It's a launch feature on the Lock Screen, where people will see it, so it gets Booth's redesign now. It's one file (`Widgets/BoothLiveActivity.swift`) and no new strings. The mock, current on the left and new on the right, is [desk/2026-11-29-live-activity.png](desk/2026-11-29-live-activity.png).

- **Stars, not a rail.** Each song gets its star in a 20pt gutter at the card's leading edge. Now's star is ringed, in its key colour; Up Next's is its dot alone, in its key colour (the played key if shifted), filled when proven and hollow when untried (the gate on 2026-11-29, below). The hop line runs between them, from star to star, 2pt, in Now's key colour into Up Next's, solid for proven and dashed (5, 4) for untried. With no Up Next there's no second star and no line, and "Pick what's next" sits under the Up Next label in `boothInk2`.
- **Labels as Booth's:** "Now" and "Up Next" in title case, 13pt semibold, `ink3`, with no tracking and no capitals (booth.md's label style).
- **Codes bare:** the code is in its key colour, 15pt SF Pro semibold with monospaced digits, with no tint, no chip and no corners. The played key keeps its `tuningfork` glyph in the key colour. The BPM beside each is 15pt SF Pro with monospaced digits, in `boothInk2`.
- **No SF Mono anywhere.** The timer ("≈ 0:18 / 3:10") and the cues ("Out 3:12 → In 0:32") are SF Pro with monospaced digits (`.monospacedDigit()`). The cues are 15 semibold `boothInk`, and the technique after the dot stays in the same face.
- **The expanded island**, by its regions:
  - **Leading:** Now's ringed star and its code.
  - **Trailing:** the timer.
  - **Center** (under the camera housing): Now's title and BPM.
  - **Bottom:** Up Next's star in the same gutter as Now's, under it, then "Up Next", the title, and the code and BPM trailing. Then Back and Mixed In.
  - The hop line joins the two stars where the regions allow, drawn by the bottom region from its top edge down to Up Next's star. If the regions break it, the two stars carry the hop alone: never a line without a star at each end.
- **Mixed In is Booth's, not a pill.** The hop's arc (68pt wide, a 2pt `starGold` stroke, its ends dotted in the two key colours) sits over the word "Mixed In", 17pt semibold `goldText`. There's no fill. The button is the trailing half of the row, at least 44pt tall. Back is its glyph and the word, 17pt `boothInk2`, leading.
- **Compact:** already right (bare codes, "→ 8B"). The leading code is semibold, as now.

The gate: the Lock Screen proven, untried (dashed) and with no Up Next; the expanded island with and without Up Next; compact; StandBy; and Increase Contrast. Each passes the template test first: no rail, chip or fill.

## Afternoon ruling, 2026-11-18: one interactive place, the expanded island

**Yes to Mixed In, with Back beside it, in the expanded Dynamic Island only. No to Listen. The Lock Screen stays a glance.**

- **Why the expanded island.** It takes a long press to open, so a tap there is deliberate. A pocket or a sleeve doesn't long-press. Mid-mix, with Booth's screen off or djay in front, it's one squeeze and one tap.
- **Why not the Lock Screen.** Its buttons take a single tap on a lit screen, which is how false mixes happen. It also has no room under its 160pt for a button row without losing the how line.
- **Why Back is beside it.** A Mixed In you didn't mean must be undone where it happened. Booth's Back always undoes the last Mixed In, so it's always valid here. That's the same pair as Booth's bottom bar.
- **Why not Listen.** The microphone needs the app in front, and in a booth two tracks blending won't match (docs/design/listen.md, Later). Listen in Booth is a later design.
- **Not "Played".** The app's word for the hop is Mixed In, and the island uses the app's words.

Expanded, with the buttons:
```
┌ leading ───┬ center ─────────────────┬ trailing ┐
│ [2B]       │ brand new chanel$  126  │ ≈ 2:58   │
├────────────┴─────────────────────────┴──────────┤  bottom
│ ┃ UP NEXT  Wasted               ⑂[2B]  112      │
│ ┃ Out 3:12 → In 0:32 · Echo out                 │
│  ↶ Back                 ┏━━━━━━━━━━━━━━━━━━━━┓  │
│                         ┃     Mixed In       ┃  │  starGold, goldInk, 36pt
│                         ┗━━━━━━━━━━━━━━━━━━━━┛  │
└─────────────────────────────────────────────────┘
```
- **Mixed In:** trailing, a capsule half the width, 36pt tall. `starGold` fill with "Mixed In" in `goldInk`, 15pt semibold. It's the activity's one gold, and never white on gold.
- **Back:** leading, plain, `arrow.uturn.backward` and "Back" in `boothInk2`, 15pt. It has the same 36pt height as a hit area.
- **When there's no Up Next,** Mixed In is gone (not greyed out). The bottom reads "UP NEXT  Pick what's next" with Back alone.
- **On the first song of the night,** Back is gone too: there's nothing to go back to.
- **Room:** if the island's height runs short, the how line goes first, never the buttons.
- **What a tap does:** each runs a `LiveActivityIntent` in the app's process: `BoothModel.mixIn()` or `back()` on the persisted night, then the activity's update. The app's haptics don't fire (the system gives its own), and Booth's motion plays the next time it's opened. Booth's 5-second "Back to …" pill isn't drawn here, since the Back button is always there.
- **VoiceOver:** "Mixed In, Wasted" and "Back to brand new chanel$".
- **Strings:** reused, `booth.mixedIn` and `booth.back`. No new ones.
- **The gate:** a shot of the expanded island with and without Up Next, then Mixed In tapped. Now becomes Wasted, Up Next reads "Pick what's next", and Booth opened shows the same night.

## Not now

- **Mixed In on the Lock Screen.** The island has it (above). The Lock Screen stays a glance, for the reasons given there.
- **The out cue turning gold** in the activity. It needs a scheduled update, or push, which waits for sync's server.
- **iPad and the Mac.** iPad has no Dynamic Island, and Booth's Mac window is already its own glance.

## The gate, 2026-11-18 13:10

**Pass. One small fix and one polish, neither blocking the 14:30 build.** Branch `worktree-agent-a5ad7f5d5968ef3c3` at f8a995e. Shots are in that worktree's `build/live-shots/`.

**Lock Screen:**
- Proven: both titles, ⑂ keys and whole BPMs, "≈ 0:18 / 3:10", the solid hop line from 2B into 3B, and "Out 3:12 → In 0:32 · Echo Out".
- Untried: the dashed line, and "Needs a trick: cut rather than blend, …" with the trick first.
- No Up Next: "UP NEXT  Pick what's next", with no line.
- The tint is black. The system draws its own translucency over the wallpaper, which is the system's to draw.

**The island:**
- Compact: Now's code in its colour leading. Trailing is "→ 3B", "→ 11B", or headphones with no Up Next.
- Expanded: Now's badge, title and BPM, and "≈ 0:10"; then Up Next and the how line beside the hop line.
- `keylineTint` is set.

**End Night:** the island is gone in the next frame.

**The position** stops by itself: the timer runs over `start...start + length`.

**The agent's two calls, both accepted:**
1. **NOW lines up with the titles,** not with the hop line. The line reads as joining the two songs either way, and the labels line up with what they label.
2. **"Echo Out" as the app writes it.** Booth's own card says "Echo Out", and the activity uses the app's words.

**Small fix:** with no Up Next, the expanded island centres "UP NEXT  Pick what's next". Every other state starts that line at the leading edge, beside where the hop line would be. Lead-align it, so the empty state reads as the same place with nothing in it.

**Polish, for the 5pm build if there's time:** only the cues are monospaced, "Out 3:12 → In 0:32". The technique after the dot ("Echo Out") goes in the proportional face at the same size and weight. In mono it reads as code.

**Not covered:** a real iPhone, Always-On, the minimal island, VoiceOver and StandBy. Please check them by hand on Nick's phone from the TestFlight build. The minimal island needs a second app's activity alongside, such as a timer.

## The gate, ruling c, 2026-11-18 14:45

**Pass.** Branch `worktree-agent-a5ad7f5d5968ef3c3` at 3441b97. Shots are in that worktree's `build/live-shots/`.

**What passed:**
- **Expanded island:**
  - Mixed In is the island's one gold fill, a `starGold` capsule with `goldInk` words. Back is white, with its glyph.
  - With nothing up next, Mixed In goes, Back stays, and "Pick what's next" lines up on the left.
  - On the night's first song, Back goes and Mixed In keeps its half width at the trailing edge, where the thumb expects it.
- **The press:**
  - **Mixed In:** Now becomes Up Next, Up Next empties, and Booth shows the same night.
  - **Back:** Wasted comes back with its first start time, so "≈ 0:35" reads as how long it's actually been playing, and Booth agrees.
- **Lock Screen polish:** only the cues are mono; "Echo Out" is in the proportional face.

**Ruling: the how line stays out of the expanded island, for good.** It isn't a next-build item.
- **The Lock Screen is the glance:** it carries the cues and the trick.
- **The island is the hand:** two buttons for the moment the mix lands.
- Squeezing the how line in would mean smaller words or smaller targets, and both cost more at a dark booth than the line is worth there. The Room rule already put it first to drop, which is right.

**Polish, any build:** the separator in the how line has lost its space on the left, so it reads "In 0:32·Echo Out". Put a normal space on each side: "In 0:32 · Echo Out".

## The gate on Booth's language, 2026-11-29 12:50

**Pass, with one fix to the stars.** Shot from main after 42064f0: `shots/live-activity/` (start at `contact-lock-and-island.png`; every shot is `phone-live-*`), with Increase Contrast, Always-On and light mode.

Every frame passes the template test: no rail, no chip, no fill. The card is Booth on the Lock Screen.
- **Lock Screen:**
  - "Now" and "Up Next" are in title case in `ink3`, and the titles are 17pt semibold.
  - The codes are bare in their key colours, with the tuning fork on a played key, and the BPMs are in `boothInk2`.
  - The timer and the cues are SF Pro with monospaced digits, and "Out 3:12 → In 0:32 · Echo Out" has a space each side of the dot.
  - The hop line runs from star to star in Now's key colour into Up Next's, solid when proven and dashed when untried.
  - With no Up Next, there's Now's star alone and "Pick what's next".
- **Always-On:** the timer goes and everything else stays. **Light mode:** the card stays Booth's black.
- **The expanded island:**
  - Now's ringed star and code are leading, the timer trailing, and the title and BPM under the camera.
  - Up Next's star sits under Now's, in the same column.
  - Back is its glyph and the word. Mixed In is the gold arc over gold words, its ends in the two key colours.
  - With no Up Next, Back stands alone and "Pick what's next" starts on the left. On the night's first song, Mixed In stands alone at the trailing edge.
- **Dropping the island's hop line is right,** and it's the spec's own fallback. Where the regions broke it into a stub, that was a line with no star at its end.
- **Compact:** bare codes, "→ 8B", and the headphones with no Up Next.

1. **Fix: the stars sit on tinted discs.** Up Next's star is its dot on a flat disc at 28%, and Now's ring is filled at 20%. At this size a flat disc doesn't read as a glow: Up Next's star looks like a radio button, a second ring beside Now's. Booth's stars have neither. In `BoothActivityStar`:
   - Up Next's star is its dot alone, at 7pt. That's a touch bigger than Now's 6pt dot, which has its ring to hold it.
   - Now's ring is the stroke alone round its dot, with no fill inside it.
   - The Lock Screen's hop line ends at the dot's edge, where it now ends at the disc's.
2. **Ruling (the lead's question): the untried Up Next star is hollow.** Booth's rule decides it: a guess is drawn hollow "so a guess never looks like your own work", as on the map and in Could Work. "Plain" in the spec meant without Now's ring, and was written before the untried case was considered.
   - The hollow star is a 7pt ring in the key colour, with a 1.5pt stroke (2pt with Increase Contrast), on the Lock Screen and in the expanded island.
   - In the island it's the only sign that the pick is untried, since the island has no dashed line.
   - Mixed In's arc ends the same way: its trailing end is hollow for an untried pick.

**Reshoot after the fix:** the Lock Screen proven, untried, and untried with Increase Contrast; the expanded island proven and untried. Nothing else moves.

**Not covered:** StandBy (the Simulator has none) and a real iPhone. Check both by hand on Nick's phone from the TestFlight build, as before. The "Allow Live Activities" prompt under each card is the system's, shown once per install.

## The recheck, 2026-11-29 15:50

**Passes.** Shot from main after 5befb35: `shots/live-activity/gate-fix/` (start at `contact-gate-fix.png`).
- **The stars have no discs.** Up Next's star is its 7pt dot alone, and Now's ring is a stroke round its dot with the night inside it.
- **Untried is hollow** everywhere the brief said:
  - on the Lock Screen, a 7pt ring at the end of the dashed line;
  - in the expanded island, beside "Up Next";
  - at Mixed In's trailing end.

  With Increase Contrast the ring's stroke is heavier and the dashes firmer. A proven pick keeps its filled dot and its solid line.
- **The hop line** leaves Now's ring at its edge and stops at the dot's edge, or at the hollow ring's.
- **Compact** is unchanged ("2B → 8B" in the key colours). It has no star, so it doesn't show whether the pick was tried, and that's right at its size.

Still not covered: StandBy and a real iPhone, by hand on Nick's phone from TestFlight.
