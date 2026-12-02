# Booth

> **Cleared 2026-12-01:** the pictures of superseded rounds that this page names were removed to declutter the repo. Each is still in git: `git show dcaf0f2:<its path>` brings one back.

The app on the night. The phone or iPad sits beside the controller in a dark room, and Nick glances at it between mixes. Everything here serves one glance and one thumb.

Sources: docs/spec/design.md ("Booth (Pro)"), docs/spec/product.md item 8, docs/spec/mix-check.md. The language is the Star Map's (docs/design/star-map.md), turned down to what survives a dark booth.

**Redesigned 2026-11-28 evening** after Nick's note on the store frames: "it looks incredibly stereotypically vibecoded. All of the buttons, all of the boxes, and especially the colored rail on the side." The first version (2026-11-17) put a bordered card round every option, a coloured rail down each card's side, a tinted box round every key, a gold slab for Mixed In and a filled pill for Request. All of that is gone. What it's for hasn't changed: a dark booth, one glance, one thumb. The mocks and the before and after are in `booth-redesign/`; `mocks.swift` there draws them.

## Booth v3 (2026-11-30): waiting on Nick

**Proposed, not yet approved: don't build it until Nick has seen the mocks.** On the second social cut, with Booth's frame in front of him, Nick said it "looks pretty AI, especially the Mixed In part at the bottom and the caption under Glasshouse", and that he isn't pleased with Booth itself either. He chose a redesign for the app and the video. iOS 1.0 shipped with v2; v3 goes in an update. The mocks are in [booth-v3/](booth-v3/); `mocks.swift` there draws them.

![v2 and v3, iPhone](booth-v3/before-after-iphone-portrait.png)

What changes from v2 (everything not listed stays as below):
- **The map is the top band.** The constellation strip goes. The top 270pt (iPhone portrait) is the Star Map itself, StarMapRenderer as the map draws it, framed on Now and Up Next and fading to black over its last 60pt. Now wears the selection ring. The planned hop, Now to Up Next, is a full-strength map line; Now's other options are its quieter lines (dashed for guesses); the night so far is the route line in its keys' colours, leading in to Now. Now and Up Next are named in the map's label type, and no other star is. End and the clock sit over the band's top corners. Nothing moves at rest.
- **Up Next is the hero.** Up Next's title goes to 40pt bold, Now's comes down to 26pt bold on one line with its key and BPM trailing, the artist and the position estimate under it at 17pt. The order stays Now, then Up Next.
- **The note is plain words,** with no quotation marks, in `boothInk2` at 20pt, two lines. The technique line keeps the bars ("Blend, 32 bars"), so the note doesn't repeat them.
- **Mixed In is one gold word.** No arc, no stars, no shape: "Mixed In" in 26pt semibold `starGold`, centred between Back and Request, on a target of at least 150 × 84pt. With no Up Next the word is at 40%. Its hop is drawn in the band instead.
- **On Mixed In** the planned hop draws on in gold in the band (0.3s), then the band glides to frame the new Now (0.4s, Booth's spring), and the hop settles into the night's route line in its keys' colours. Up Next rises into Now as before. Reduce Motion: the band cuts to the new framing and the hop appears drawn.
- **iPad, the Mac and landscape** take the band across the top of both columns at 220pt. The tabletop's standing half keeps its strip until it's mocked; that's the next mock if Nick likes this one.

![After Mixed In](booth-v3/iphone-portrait-after-mixed-in.png)
![The Mixed In moment in the band](booth-v3/mixed-in-moment.png)

### v3.1, the second pass (2026-11-30, late): in 1.0.1 (branch release-1.0.1), gated before it merges

Nick on v3: "booth looks better", but "the captions and 'Mixed In'" still read stereotypically AI, and "the flames are quite AI/vibecode-coded everywhere they appear". He left Mixed In to the art director, with the lead consulted; the lead's constraints are folded in below. v3.1 keeps v3's map band and changes three things:

![v2, v3 and v3.1](booth-v3/v2-v3-v31-iphone-portrait.png)

- **A cue sheet, not labelled blocks.** There's no grey label over every block. A 70pt time column on the leading edge says what each line is, and the two clocks differ in kind, not only in place:
  - **Now** shows Now's mark (the map's ring round a dot in its key colour, 15pt) and its running position, which ticks (17pt semibold, `boothInk2`). Under it is the time left, counting down ("−1:15", 14pt, `ink3`).
  - **Up Next** shows the out cue, fixed (26pt semibold, monospaced digits, gold within 30 s of it as before), over the in cue ("in 0:00", 15pt). "5:22 Glasshouse" reads as "at 5:22, Glasshouse". With no out cue the column is empty.
  - **Titles** take the content column: Now 24pt bold, Up Next 40pt bold, each with its artist under it and the key and BPM trailing. Then the technique line with its tally, and the note.
  - **VoiceOver** still says "Now playing" and "Up next": the strings stay, as accessibility labels.
  - **The gate tests it** at arm's length in a dark room: which song is playing has to be clear in one second.
- **The note, as typed.** The user's own words, in their own case, in italic `boothInk2` at 19pt, two lines, with no quotes and no label. The italic is its own treatment, so a note never reads as a title.
- **The options, unlabelled.** No In the Set, Proven or Could Work, and no dots.
  - The set's next song is first, with "set" in the time column (15pt medium, `ink3`).
  - Proven mixes follow, best first, with their tally trailing.
  - Guesses come last, the title at 70%, with their band in its colour on a second line ("should work", "needs a trick"). Once a guess is picked, its reason moves to Up Next's technique line.
- **Mixed In is a crossfader.** It's a better DJ gesture than a button, and it's felt more than seen. It sits above Back and Request, full width less 16pt.
  - **Layout:** Now's key code at the leading end and Up Next's at the trailing end, in their key colours. Between them, a 1.5pt hairline track with four ticks under it. The track's ends sit 72pt in from the screen's edges, so the cap's bounce never reaches the key codes.
  - **The legend:** "Mixed In" sits under the track's middle (15pt semibold, `boothInk2`), as a mixer prints one under its fader. It says the fader logs a mix and doesn't play sound, it names the control for Voice Control, and it goes gold when the cap snaps to the far end.
  - **The cap:** 30 × 42pt, `boothInk` at 94%, with its 2pt index line. Cap and track take touches 44pt tall at least, in a field of 96pt as Mixed In has today. A tap on the bare track doesn't jump the cap.
  - **A toggle, not a slider** (Nick: "intensely springy… pretty clear that it's a binary toggle despite the form factor"). It has two states, home and Mixed In, and the cap never rests anywhere between them:
    - **Dragging:** the cap follows the finger with resistance, rubber-banded at 0.6 of the finger's travel. Call that the drag position, 0 at home and 1 at the far end. The thresholds below are measured on it, never on where the cap is drawn, so a snap moving the cap can't cross a threshold by itself.
    - **The commit point:** when the drag position passes 50%, the cap stops following and snaps to the far end on its own, on a stiff spring that overshoots (response 0.26 s, damping 0.5). It snaps home only when the drag position falls below 40%. Between the two it stays where it last snapped, so a finger resting near halfway doesn't make it chatter. Each snap gives one selection tick.
    - **The soft stop:** the ends of the track are soft. Any overshoot past either end, from a snap or from the spring home, goes through a scroll view's rubber-band curve before it's drawn: an overshoot of `o` (a fraction of the track) draws as `(1 − 1 / (0.55 · o / 0.04 + 1)) · 0.04`. However hard the spring throws, the cap goes at most 4% past the end. This spring's peaks draw at about 2% (the snap from halfway, about 8% raw) and 3% (the spring home after Mixed In, about 16% raw). The cap presses into the stop, bounces back, and is settled in about 0.4 s.
    - **Letting go** at the far end completes it, with `.success`. A flick toward the far end completes it from anywhere past a third. Letting go at home does nothing.
    - **After Mixed In:** Up Next rises into Now. The cap springs home on the same overshooting spring, under the new Now's key, ready for the next mix.
    - **Only the hop's overlay** in the band follows the cap (MixedInHop's `drawn`, 0 to 1). The map is never laid out again per frame, because it has a 25 ms budget.
    - **Reduce Motion:** no springs. The cap and the hop crossfade between the two ends.
  - **No Up Next:** the cap, track and legend are at 35 to 50%, there's no trailing key, and the fader doesn't move.
- **Mixed In by other means:**
  - **The action:** a plain action named "Mixed In" covers VoiceOver (first in the rotor), Voice Control and Switch Control ("tap Mixed In"; neither can drag), and ⌘Return on the Mac.
  - **Back** still undoes it, ⌘Z too.
  - **The Live Activity's** expanded island keeps its plain Mixed In button (BoothMixInIntent), and its labels.
  - **UI tests:** UITests/BoothTests and BoothLiveActivityTests move to the action.
- **Ratings are one star, lit a point at a time,** here and everywhere ([rating-mark.md](rating-mark.md), D; it replaced the tally on 2026-12-01).

![The crossfader: planned, mid-drag, mixed in](booth-v3/v31-mixed-in.png)

## The look, in one paragraph

Booth is a star chart's page, not a dashboard. Type on black, grouped by space, with each song led by its star: a dot in its key colour, as the Star Map draws it. Now's star wears the selection ring. A proven option's star is filled, a predicted one is hollow (the map's "not tried yet"). Keys are their code in the key colour, never a box. There is no card, no border, no rail, no tinted chip and no filled pill anywhere on the screen. The one gold thing is Mixed In, and it's drawn as the hop itself: Now's star and Up Next's star joined by a gold arc, the words under it.

*(picture removed: `booth-redesign/before-after-iphone-portrait.png`)*

## Calls

| Question | Call | Why |
|---|---|---|
| A fourth tab on iPhone? | **No.** Booth is a mode you enter for the night, as a full-screen cover. | Tabs are places you visit every day. Booth is used a few nights a month, and when it's up it must own the whole screen: no tab bar, no toolbar, no player bar. |
| Where it starts | **A set page, a song, or the Home Screen.** | A set page is how most nights start. A song covers the night with no plan. The quick action is for the walk to the booth. |
| How it starts | **Both.** From a set, Now walks the set and the set's next song leads the list. From a song, Now is that song and there's no set. | Nights drift from the plan; Booth has to follow either way. |
| iPad | The same full-screen cover, in two columns when landscape. | The same mode, more room. |
| Mac | **Its own window** (a single `Window` scene), which can go full screen. | A laptop beside the decks, or a second display. |
| The night sky | **Pure black, no stars, no nebulae, no bloom.** Key colour is the only colour, and the night so far draws a constellation across the top. | Behind text, a field costs legibility. The sky survives as a drawing of what you played. |
| Pro gating | **Agree: ungated for TestFlight.** Build the entry points so a paywall can sit in front of the cover later. No "Pro" badge anywhere until StoreKit exists. | A badge on something free is noise, and testers should use it. |
| Sound | **Booth never makes sound.** Entering stops any preview and hides the player bar. | The sound is the controller's. A preview leaking into the booth monitors would be a disaster. |

## Entry points

- **Set page:** a toolbar button, `headphones`, labelled "Booth". It starts at the set's first song. A set row's context menu has "Start Booth Here", which starts at that row.
- **Song page and the Star Map's nameplate:** "Start Booth Here" in the More menu. It starts from that song, with no set.
- **Home Screen quick action:** "Booth". It resumes the night if one is open, and otherwise shows the empty state.
- **iPad:** the same three. Booth is **not** a sidebar row (the spec's sidebar had one): rows are places, and Booth isn't one.
- **Mac:** View ▸ Booth ⇧⌘B opens the Booth window, starting from the selected song or set, or resuming.

**Resume:** the night persists (Now, Up Next, the route, the history) until End. Reopening Booth after a crash or a swipe away puts you back exactly where you were.

## The three things on screen

1. **Now:** what's playing. Advanced only by hand.
2. **Up Next:** the one song you've picked to mix into, with how: cues, technique, notes, the played key. This is the screen's reason to exist; it's what you read while your hands are busy.
3. **Options:** what could follow Now, in this order:
   1. **In the set** (only with a set): the set's next song, one row.
   2. **Proven:** your saved transitions from Now, best rating first.
   3. **Could work:** Mix check's predictions, at most five. "Unlikely" is never shown.

Tap an option and it becomes Up Next. Tap **Mixed In** (the gold button) when the mix is done: Up Next slides up into Now, the options recompute, and a star joins the constellation.

Why two steps and not one: you choose the next song while the current one plays, then mix it, sometimes over a minute. Up Next holds your plan through the mix. And a stray tap on an option only changes the plan; it never claims something played that didn't.

## iPhone, portrait

```
┌──────────────────────────────────┐
│ End          ·───·───◉  11:41 PM │  the night so far, the clock
│                                  │
│ Now                              │  15pt label, ink3
│ ◉ Paper Lanterns                 │  Now's star, ringed, in the gutter; 40pt bold
│   Elodie Fenwright               │  20pt, boothInk2
│   8B  122            ≈ 0:12/3:34 │  key code in its colour, BPM, the position
│                                  │
│   Up Next                7B  120 │
│ • Golden Mile                    │  its star (filled: proven); 32pt bold
│   Out 3:12 → In 0:32             │  28pt semibold mono
│   Echo out, 8 bars  🔥🔥🔥🔥       │  20pt
│   "drop the vocal before the     │  20pt, two lines
│   hook, then ride the filter…"   │
│                                  │
│   In the Set                     │
│ • Night Ferry          9B 124 🔥🔥🔥│  23pt semibold; 56pt rows, no dividers
│   Proven                         │
│ • Tidewater            8A 124 🔥🔥 │
│ • Lemonade Lido        7B 115 🔥  │
│   Could Work                     │
│ ○ Gold on Your Collar  9B 118    │  hollow star: predicted; 21pt
│   Needs a trick: ride the pitch… │  band word in its colour, then the reason
│                                  │
│ ↶ Back     •⌒⌒⌒•      Request ⌕ │  the hop: Now's star to Up Next's, gold arc
│            Mixed In              │  24pt semibold gold
└──────────────────────────────────┘
```

*(picture removed: `booth-redesign/after-iphone-portrait.png`)*

- **The star column.** A 26pt gutter on the leading edge holds each song's star; every title starts at the gutter's edge, so Now, Up Next and the options share one left line. The stars are discrete dots, never joined by a line down the side.
- Now and Up Next stay pinned at the top. The options scroll under them.
- **With no Up Next,** its block collapses to one line, "Pick what's next" (28pt, `boothInk2`), and the options rise. Mixed In's arc then runs from Now's star to a hollow ring, and the control is disabled (the words at 40%).
- **The bottom row:** Back (`arrow.uturn.backward` and the word, `boothInk2`, 20pt medium) leading, Mixed In centred, Request (the word and `magnifyingglass`, `boothInk`, 20pt medium) trailing. No fills, no pills, no borders: Request is brighter than Back because it's used more, and that's the whole difference. Each target is at least 88 by 64pt. The options scroll under the row and fade into black over 40pt above it.
- **End** (top leading, text button, ink2) opens the end sheet. The cover can't be swiped away (`interactiveDismissDisabled`), so a pocket can't end the night.
- **Landscape on iPhone:** two columns, as on iPad, with the type at 0.82 of portrait (Now 32, Up Next 27, cues 24, note one line). Now and Up Next keep the left half, top to bottom, and Mixed In sits at the foot of that half, under Up Next; it never covers it. The options and Request take the right half. Fixes the old landscape, where Mixed In hid Up Next.

*(picture removed: `booth-redesign/before-after-iphone-landscape.png`)*

## iPad and the Mac window

Landscape (and any Mac window wider than 900pt) is two columns:
- **Left, 55%:** Now, Up Next, and Mixed In at the column's foot with Back leading it. Larger: Now 56pt, Up Next 44pt, cues 36pt, the gutter 32pt.
- **Right, 45%:** the options, with Request at the column's foot, trailing.
- The night's strip and the path line run across the top, over both columns.

*(picture removed: `booth-redesign/before-after-ipad.png`)*

The Mac window is the same at 1.1 (mock: `after-mac-window.png`), with the title bar hidden and 40pt of top inset for the window buttons.

iPad portrait is the iPhone layout at 1.25× the type sizes.

**Mac keys:**

| Key | Action |
|---|---|
| ↑ ↓ | Move through options |
| Return | Make it Up Next |
| ⌘Return | Mixed In |
| ⌘F or R | Request |
| ⌘Z | Back |
| ⌘. | End |

Space does nothing in Booth: there's no sound to play.

## Type and colour

The one place the night goes fully black, because the room is.

| Role | iPhone | iPad, Mac | Weight, colour |
|---|---|---|---|
| Now title | 40 | 56 | Bold, `boothInk` #FFFFFF |
| Up Next title | 32 | 44 | Bold, `boothInk` |
| Cues | 28 | 36 | Semibold, monospaced digits, `boothInk` |
| Note | 20 (ruled at the gate, 2026-11-28: 22 took a third line) | 26 | Regular, `boothInk2` #C9CED8 |
| Option title | 23 (predicted 21, at 85%) | 28 (26) | Semibold, `boothInk` |
| Option facts (key, BPM) | 18 | 20 | Key: monospaced semibold in the key colour, no box. BPM: monospaced digits, `boothInk2`. Both in fixed trailing columns (key 40pt, BPM 36pt, flames 52pt) |
| Section labels (Now, Up Next, In the Set, Proven, Could Work) | 15 | 16 | Semibold, title case as written, no tracking, no capitals, `ink3` #6F7581 |
| Reason line (predicted) | 16 | 19 | The band word semibold in its band colour, then ": " and the reason in `boothInk2`, one line |
| Stars | Now 11, Up Next 9, options 7 | ×1.25 | Filled in the key colour; predicted ones hollow (1.5pt stroke); Now's with a 1.5pt `boothInk` ring at 1.9× |

- **Background** `boothBlack` #000000, and nothing else: **no cards, no borders, no surfaces, no rails, no tinted chips, no capsules, no dividers.** Groups are made by space (30pt between Now, Up Next and the options; 14pt above each option label) and by type size. This is the rule that broke last time; the gate checks it first (art-bar.md rule 16).
- All sizes are `@ScaledMetric` relative to `.title`, so Dynamic Type still scales them. At accessibility sizes, titles wrap to two lines rather than truncate, and the trailing key and BPM columns move under the title.
- **Contrast:** `boothInk` on black is 21:1, `boothInk2` 13:1, and `ink3` 4.6:1 (only on labels, which are never the only cue). Every key colour is above 4.5:1 on black.
- **Gold** is Mixed In (the arc and its words) and the flames, and nothing else, apart from the cue nearing (below). Mixed In is the hop, and gold means the hop.
- **Keys** at Booth size: the code alone in its key colour, monospaced semibold. The played key shows as `⑂ 2B` beside Up Next's key when the transition shifts it.

## Mixed In, the hop

The one control that matters at the decks, so it's Starhop's own and not a template's:
- **What it is:** Now's star (its key colour, 9pt) on the leading end and Up Next's star on the trailing end, joined by a gold arc (3pt, round caps, rising 22pt over a 112pt span on iPhone, 130pt in landscape, ×1.25 on iPad), with "Mixed In" under it in 24pt semibold `starGold`. No fill, no border, no shape behind it.
- **The target** is the whole field round it, 136 by 84pt on iPhone (at least), centred in the bottom row and in the thumb's reach. Its press state lifts the field to `surface1` for the press only (the 0.2s press to 97%).
- **On Mixed In:** the arc draws gold from Now's star to Up Next's (0.3s, `.drawOn`), Up Next's star travels up into Now's place, and the strip at the top gains the star. Then the arc resets between the new Now and the new Up Next.
- **Disabled** (no Up Next): the trailing star is a hollow ring and the words are at 40%.
- **VoiceOver:** "Mixed In, button", first in the rotor, as before. **Increase Contrast:** the arc goes to 4pt.

## Carrying the sky

- **The constellation strip** (top, 44pt): the night so far, as stars on one line. Each played song is a 6pt star in its key colour, joined by the hop lines (the Star Map's line language: weight by rating, dashed if untried). Now is 10pt with the selection ring. It scrolls to keep Now at the right edge. Tap it for the night's list, where Back can go further.
- **No line down the side.** The old vertical hop line between Now and Up Next was a rail; the hop now lives in Mixed In, between the same two stars.
- **Nothing moves at rest.** The clock and the position estimate change once a second, and that's all.

## Up Next in detail

What you need mid-mix, largest first:
1. **The song,** with `⑂ key` if shifted.
2. **The cues:** "Out 3:12 → In 0:32" from `outAt` and `inAt`. A missing cue is left out ("In 0:32" alone), never a guessed time. With neither, the line is left out.
3. **How:** the technique, bars and flames on one line ("Echo out · 8 bars"), each left out when empty.
4. **Your note,** in quotes, two lines, with the rest one tap away (the note expands in place; nothing else moves but the options under it).
5. **Untried** (a predicted pick): the band and the reason line in place of flames and note.

**The position estimate** ("≈ 2:58 / 3:41" under Now) is Now's in cue (zero if none) plus the time since Mixed In. It's labelled ≈ because it's an estimate. When it comes within 30 seconds of Up Next's out cue, the out cue turns gold: the hop is coming. With no out cue, nothing turns gold. Hide the estimate entirely for the first song of the night, since nothing was mixed in.

## Predicted under proven

Could Work rows are deliberately quieter than proven ones, so a guess never looks like your own work:
- **A hollow star** in the key colour where a proven row's is filled. That's the map's untried.
- **The title at 21pt** (two smaller than proven), in `boothInk` at 85%.
- **The band and the reason** on a second line under the title: the band word ("Should work", "Needs a trick", "Hard") semibold in its band colour (`bandGood` #61DA92, `bandTrick` #FF9044, `bandHard` #D68D98), then ": " and the reason verbatim from Mix check in `boothInk2`. One line, ending at the last whole clause that fits ("126 to 128 BPM (+1.6%), 8A to 9A" rather than "…8A to 9A, ene…"); only a first clause too long for the line truncates. At accessibility sizes, two lines. No capsule, no tint.
- **"Needs a trick"** names the trick ("ride the pitch", "pitch it down two semitones").
- **No flames,** since nothing was rated; the flames column stays empty, keeping its width.

A predicted pick that gets Mixed In is drawn dashed in the constellation, and it's offered at End.

## Request

Request opens a sheet with a 28pt search field, focused. It searches the library first, then Apple Music if there are no library results. Rows are 64pt, title 22pt.

Picking a song runs RouteFinder from Now to it:
- **A route found:** a path line appears under the constellation, plain text on black with no box: the path glyph, "Path to **Levels**, 3 hops" (the song in `boothInk` semibold, the rest `boothInk2`, 17pt), and ✕ (`ink3`, a 44pt target). Then and the route's first song becomes Up Next with a small `point.topleft.down.to.point.bottomright.curvepath` mark. Each Mixed In along the route advances it. The strip clears on arrival, and "Levels" gets the route mark in the constellation.
- **No proven route:** predicted hops are used, dashed, as Find a Path does. The line says "Path to Levels, 3 hops, 1 untried".
- **No route at all:** the requested song becomes Up Next on its own, marked untried, with the band for Now into it. The DJ might just play it.
- Picking an option other than the route's next song **keeps the route** and recomputes it from the new Now after Mixed In. ✕ drops it.

## Back and End

- **Back** undoes the last Mixed In: Now returns to the previous song, and the song you'd mixed in returns to Up Next. It goes one step at a time; the night's list goes further. Up to 5 seconds after Mixed In, Back's own words read "Back to brand new chanel$" (truncating the title, and swapping in sequence, rule 8), then return to "Back". No pill, no toast.
- **End** opens a sheet:
  - The night's constellation, large, with the count: "14 songs, 2h 10m".
  - "Save as a Set" (primary): a set named with the date ("Nov 17 night"), in played order.
  - "Save New Transitions" when untried pairs were played (pick from a list; each saved with status Played).
  - "End Night" ends it; "Keep Going" returns.
  - Ending without saving keeps the night in Booth's history for 7 days, so nothing is lost.
  - **Recent Nights** (2026-11-24) lists those nights under Booth's search while nothing is typed, and under the End sheet's buttons. Each night reads "Tonight, 9:40 PM" for a night that started today, "Last night, 11:05 PM" for yesterday, else "Sat, Nov 22, 9:40 PM", over "14 songs, 2h 10m", with Save as a Set and Resume (the End sheet offers Save as a Set only). A night where nothing was mixed in isn't kept, and doesn't ask before a new night replaces it.

## The empty state

When Booth opens with no song: the constellation strip is empty, and the centre reads "Pick what's playing" (the spec's draft) above a 28pt search field. It's the same search as Request; picking a song makes it Now. Under the empty field a quiet line says what to do, as Request's does: "Booth shows what can follow it." (2026-11-25; the title already says to pick what's playing.)

## Screen and system

- **Screen awake** while Booth is up: `isIdleTimerDisabled` on iOS, `ProcessInfo.beginActivity(options: .idleDisplaySleepDisabled)` on the Mac. Restore on End or leaving the app.
- **Status bar hidden** on iPhone (`statusBarHidden`). The clock in the strip replaces it.
- **Orientation:** all. **Reduce Motion:** Mixed In crossfades instead of sliding.
- **Haptics:** `.success` on Mixed In, `.selection` on making an option Up Next, and none elsewhere.
- **VoiceOver:** Now and Up Next read as one element each ("Now, brand new chanel$ by Slayyyter, 2B, F sharp major, 126 BPM"; "Up next, Wasted, played in 2B, out at 3 12, in at 0 32, echo out, 8 bars, 4 flames, note: ..."). Mixed In is the first action in the rotor.
- **Increase Contrast:** `ink3` labels go to `boothInk2`, hollow stars to a 2pt stroke, and Mixed In's arc to 4pt.

## Motion

| Moment | Motion |
|---|---|
| Making an option Up Next | The option's star and title move up into Up Next's place (matched geometry), growing to Up Next's size; the old Up Next fades. Spring 0.35s, damping 0.85. |
| Mixed In | The arc draws gold star to star (0.3s), then Up Next slides up into Now (0.4s, the same spring), the old Now fades out, the new star joins the strip, and the options crossfade. |
| Back | Mixed In in reverse. |
| Entering and leaving | The system's full-screen cover. |

Nothing else animates. No pulsing on Mixed In, no shimmer, no twinkle.

## Tabletop: the iPhone Duo half open

Written 2026-11-28 from track B's proposal. A Duo half open on the booth's table is a stand that needs no stand: the upper half faces the DJ like a monitor, and the lower half lies flat under the hands. Booth is the one screen where that's worth a layout of its own. Art director's call; Nick may overrule.

**When:** `UIHingeInteraction` (iOS 27.1) says half open, the fold runs across the screen (on the Duo that's the inner screen upright, in portrait: each half is about 669pt wide), and the angle is between 60° and 150°. The state is debounced 300ms so a wobble doesn't flip the layout. Anything else is today's layout. It sits behind `BoothTabletop.isEnabled`, on since 2026-11-28 after it was shot half open on the Duo simulator (shots/duo-tabletop). The hinge angle sensor itself still needs a real device.

```
┌────────────────────────────────────────────────────────────┐
│ End   ·─●─·─·─◉                                   11:42 PM │  standing half
│ Now                              Up Next              ⑂ 2B │
│ brand new chanel$                Wasted                    │  44pt / 32pt bold
│ Slayyyter                        Out 3:12  →  In 0:32      │  20pt / 28pt mono
│ ◉ 2B  126      ≈ 2:58 / 3:41     Echo out, 8 bars  🔥🔥🔥🔥    │
│                                  "drop the vocal before…"  │  one line
├────────────────────────────────────────────────────────────┤  the fold: plain black
│   In the Set                                               │  flat half
│ • Ritual           2B 115 🔥🔥🔥          •⌒⌒⌒⌒⌒⌒⌒⌒•          │
│   Proven                                  Mixed In         │
│ • Saving Up        2A 130 🔥🔥                              │
│   Could Work                          ↶ Back    Request ⌕  │
│ ○ Levels           3B 126                                  │
└────────────────────────────────────────────────────────────┘
```

**The standing half** is for reading from a step back, never for touching:
- The constellation and the clock along its top, End top leading (it's the one control here, and it asks before it ends anything).
- Now in the leading 52%: title 44pt bold, artist 20pt, key badge, BPM and the position estimate.
- The two blocks sit as one region centred between the strip and the fold, a little above centre. The region is as tall as a full Up Next block at the current text size (title, cues, technique, note), so Now never moves when Up Next comes and goes. At least 32pt between the columns.
- Up Next in the trailing 48%: title 32pt bold with the played key, the cues 28pt mono, technique and flames, and the note on one line (the rest of it is a tap away on the flat half's Up Next card, below). With no Up Next it reads "Pick what's next" in 28pt `boothInk2`, and nothing else.
- No scrolling: both blocks fit or shrink their type to 85% before anything truncates, and titles then go to two lines (Now's to three, which the half has room for).

**The flat half** is for the hands:
- The options sit in the leading 62% and scroll. Each is a one-line row as above (star, title, key, BPM, flames), 56pt tall. A guess's band word goes under its title as its reason line, always, so the half has one row shape and the key keeps its edge (Booth round 3's gate). The reason itself shows on the standing half once the guess is picked. The list starts at In the Set, and Up Next isn't repeated: the pick keeps its place in its group, its star a ring in its key colour, with "Up Next" in `ink2` as its reason line. A tap on it opens the whole note on the standing half, as a tap on Up Next does (Booth round 2's gate, 1).
- The trailing 38%, anchored to the bottom edge: Mixed In, the hop (the arc at the column's width less 24pt, the field 96pt tall), then Back and Request side by side under it as words with their glyphs, 56pt, no fills. The group sits at the near edge, by the DJ's hand and away from the fold, so a tap never presses on the hinge. (Built so on 2026-11-28; it was the right reading of "away from the hinge".)
- Back and Request keep their words where the column is 220pt or wider (the inner screen); narrower, they go to glyphs with their words as VoiceOver labels and tooltips.
- At accessibility sizes the standing half scrolls and Mixed In may drop to its text's height, never under 56pt.

**The fold:** the hinge's own rect (from the hinge interaction) plus 6pt each side is plain `boothBlack`. Nothing is drawn across it, not even the hop line.

**Book posture** (half open with the fold vertical): the existing two-column Booth, with the split moved to the fold instead of 55%.

**Motion:** the layouts swap with a 0.25s crossfade (`Motion.standard`), Now and Up Next keeping their place in the hierarchy so the eye finds them. Reduce Motion: the swap is instant. Folding never changes Booth's state (Now, Up Next, the night), as B's work already guarantees.

**No new strings.**

**Shots that prove it** (`starhop-duo`, half open at 110°, landscape): Booth with an Up Next and three options; with no Up Next; at AX3; and book posture. The gate: nothing on or across the fold, Now readable at 3× the shot's scale from across a desk (44pt holds), Mixed In the only gold and the largest target on the flat half, no box or rail anywhere, and the swap clean in a screen recording of the fold opening from 180° to 110°.

### The recheck, round 3 (2026-12-01, night): Booth v3.1 passes

**Verdict: pass.** With round 2's sidebar and long titles, every fix from v3.1's gate is seen working. Booth v3.1 is cleared for 1.0.1.

Shots in the art director's worktree, `build/gate-101/shots-fix3/`, from release-1.0.1 at ec0d040 on the demo library, shot with `Tools/promo/review/gate-shots.sh` (routes `build/gate-101/recheck3.txt`, `recheck3-duo.txt`), which waits for the demo library before the first shot.

- **"Lemonade Lido" whole on the 17 Pro** (`phone-upnext.png`): passes. "Night Ferry", "Tidewater" and "Lemonade Lido" each on one line at full size; the round 2 miss was the empty first launch, not Booth.
- **The Duo flat** (`duo-flat.png`, the inner screen, 2853 × 2007): passes. "Night Ferry" and "Tidewater" on one line, "Lemonade / Lido" broken at the space, no word split anywhere (round 1's "Tidewate / r" is gone). The Duo was opened with the simulator tool's `set_posture` first and closed again after; its screenshot needs `--display=3`, the inner screen (gate-shots.sh does it). Up Next's note doesn't show at this height, as in rounds 1 and 2.
- **The long set on the 17 Pro** (`phone-long.png`): as round 2, "Slow Motion Su…" and "Spätkauf Roma…" cut at full size because they don't fit even at 85%. The rule as built.
- **Polish, later:** on the phone, the lit line into Now's star runs under the start of its name on the band ("Paper Lanterns"). Into art-gaps.md.

### The recheck, round 2 (2026-12-01, night), part done

Shots in the art director's worktree, `build/gate-101/shots-fix2/`, from release-1.0.1 at ec0d040 (82612a9's fixes, c2bd794 and 504d574) on the demo library. The lead asked for a hold partway, so the round stopped. **Verdict so far: the sidebar passes and the phone's long titles follow the rule. The Duo flat and "Lemonade Lido" on the 17 Pro are still owed.**

**Passes:**
- **One Show Sidebar on every root shot.** The Star Map with the sidebar hidden and the Library with it showing, on starhop-ipad (26.5, ours) and starhop-ipad13 (27.2, the system's). There's one button each time. The lead's SidebarTests cover both orientations.
- **iPhone portrait, the long set** (`phone-long.png`):
  - Up Next's "Gold on / Your Collar" breaks at the space, at 85%.
  - "Slow Motion Su…" and "Spätkauf Roma…" are cut at full size, the same size as "Treppenhaus" under them. That's the one-column rule as built (full size, then 85% on one line, then the cut), for titles too long even at 85%. Pass.
- **The iPad 11" in portrait** (`ipad-land-upnext.png`, which came up in portrait): one column, every option title whole at full size.

**Owed:**
1. **The Duo flat** (`duo|flat` in `build/gate-101/booth-fix-duo.txt`).
   - This round's shot is black: the Duo was left closed, so its inner display drew nothing.
   - Open it first with the simulator tool's `set_posture` (`open`), then shoot.
   - The check: "Night Ferry" and "Tidewater" on one line, "Lemonade / Lido" broken at the space, and no word split anywhere. In round 1 these broke inside words (`shots-fix/duo-flat.png`).
2. **"Lemonade Lido" whole on the 17 Pro** (`phone|upnext`). This round's shot came up as the empty library's welcome, not Booth.
   - It was the first launch after a fresh install, and the demo store wasn't in yet.
   - The second launch, `phone|long`, was fine.
   - It's likely the same cause as One Song's empty take through take.sh. A throwaway launch first, as take.sh does, or a longer wait, should get past it.

### v3.1's fixes, the recheck (2026-12-01, evening)

Shots in the art director's worktree, `build/gate-101/shots-fix/`, from release-1.0.1 at 58e67a6 (4556f7a) on the demo library: iPhone 17 Pro portrait (Up Next, a long title, AX5) and landscape (Up Next, none, a long title), the 17 Pro Max, the iPad, and the Duo flat and tabletop. **Verdict: fixes 1 to 3 pass; fix 4 fails on the Duo flat, and fix 2 cost the options their width. Two small fixes.**

**Passes:**
- **iPhone landscape (fix 1):** nothing scrolls. Now, Up Next's title, artist, out cue and in cue all show with the band above them, the long titles too ("Gold on Your Collar" on one line at full size). The options scroll in their column and fade at its foot.
- **One left edge (fix 2):** Up Next with no out cue ("Pick what's next"), the cue sheet and every option start on the content column, on the phone in both orientations and on the iPad. The in cue sits only under the out cue.
- **Now's and Up Next's titles (fix 3):** one line at full size where it fits; "Gold on / Your Collar" at 85% on two lines in portrait.
- **AX5:** the leading column scrolls and fades out above the fader; Back and Request go to glyphs.

**Fixes, most severe first:**
1. **The Duo flat breaks option titles inside words** ("Tidewate / r", "Lemonad / e Lido", `duo-flat.png`). Before 4556f7a they wrapped at words and "Tidewater" fit on one line (`shots-duo/duo-flat.png`). The time column fix 2 added (about 90pt) now sits in the options column, so a 28pt title gets about 115pt, and neither 85% nor the word wrap fits, so the last fallback breaks the word. The fix:
   - In two columns, the options column's leading column is only as wide as its widest label ("set") plus 8pt, about 40pt. Its rows still share one left edge; they don't need to line up with the cue sheet in the other column. On the phone, where the options sit under the cue sheet, the 70pt column stays.
   - A title never breaks inside a word. The order stays one line at full size, one at 85%, then two lines at 85% broken at words. If a single word is still wider than the column at 85%, that line scales down to fit (to 70%) rather than break.
   - The check: on the Duo flat, "Night Ferry" and "Tidewater" on one line, "Lemonade / Lido" broken at the space, and no word split anywhere.
2. **iPhone portrait cuts option titles at full size** ("Lemonade Li…", "Slow Motion…", "Spätkauf Ro…", `phone-upnext.png`, `phone-long.png`). They lost 70pt to fix 2, and the one-column options still go straight from full size to the cut. They should try one line at 85% before cutting, as Now and Up Next do; the rows stay one line so the list scans. The check: "Lemonade Lido" whole on the 17 Pro.

**Unchanged and still later:** the tabletop's labelled blocks, with "set" tight against "Night Ferry" and the titles that have a mark in the gutter starting 28pt right of those that don't (`duo-tabletop.png`). That's the tabletop's own mock, already in art-gaps.md.

**For the App Preview's Booth take:** `-StarhopBooth "Friday at Kiln" -StarhopBoothMixed 5 -StarhopBoothUpNext "Kalimba Rain" -StarhopBoothClock "11:41 PM"` (`max-try-a.png`). It gives Now Low Orbit at 0:25 with its clock running, Up Next Kalimba Rain with "Should work", the set's next slot, and Back, and nothing advances inside a 20-second take. The store's 04-booth flags (`-StarhopBoothDemo after`) move Now on to the next song in about 15 seconds. `-StarhopBoothUpNext proven` with Mixed 5 finds no proven partner and shows "Pick what's next" (`max-try-c.png`).

### v3.1 and the star's gate (2026-12-01)

Shots in the art director's worktree, `build/gate-101/` (`shots/`, `shots-ipad/`, `shots-duo/`), from release-1.0.1 at d69fdce on the demo library: iPhone 17 Pro portrait and landscape (Up Next, none, a guess, a long title, from a song, a request, empty, AX5, Increase Contrast), the 17 Pro Max, iPad 11" in both orientations, the Duo flat and in its tabletop, and the star in Jot on the phone and the iPad. No Mac (it wasn't awake). **Verdict: send back, with three fixes. The star passes.**

**The departures from the mocks:**
- **The fader's 96pt field and the 64pt Back and Request pass** in portrait and on the iPad. They're touch area, not ink: on the 17 Pro the track, the "Mixed In" legend and Back's words sit at the mock's exact heights (766, 802 and 857 of 900). In iPhone landscape they take 72pt and 52pt (fix 1).
- **The band scrolling with the cue sheet on short landscape screens fails.** At a scroll of 0 on the 17 Pro in landscape, Up Next isn't on screen at all: the band, Now's row and then 50pt of black above Back (`shots/phone-land-upnext.png`).
- **The fader under the leading column in two columns passes** (iPad landscape, the Duo flat): it sits under Now and Up Next, with Back under it and Request at the trailing edge.

**Fixes, most severe first:**
1. **iPhone landscape: Up Next must show without scrolling.** When the window is under 500pt tall, nothing scrolls at the top level. The band gives way first: it takes the height left after Now's row, Up Next's title, artist and both cues, the fader and the bar, which is about 140pt on a 17 Pro. The fader's field there is 72pt (its track 30pt down, the legend under it), and Back and Request are 52pt. The technique line and the note scroll inside the leading column, and the options inside theirs. The check: Now, and Up Next's title, artist, out cue and in cue, all show on a 17 Pro in landscape, with the long titles too.
2. **Every title takes the content column.** The 70pt time column is on the leading edge of every row, empty when it has nothing to say, so the cue sheet and the options share one left edge. Today, Up Next with no out cue starts at the margin while its technique line and note are indented (`phone-predicted`, `phone-song`, `phone-request`), and every option except the set's starts at the margin while its reason line is indented (`phone-upnext`, `shots-ipad/ipad-land-upnext`). That reads as a ragged edge: a title hanging left of its own lines.
3. **Now's title cuts on one line in portrait** ("Bis die Sonne ko…", `phone-long.png`). The rule since 2026-11-28 holds in every layout: shrink to 85%, then take a second line, and cut only after two.

**The star passes.** In Jot it's 50pt where the flames' row was, with four gold points and one dark, and the seams are cut. On Up Next and the options it's small and reads as a rating, not a decoration.

**Later (into art-gaps.md):**
- The tabletop still has the labelled blocks ("Now", "Up Next", "Out 3:12 → In 0:32", the pick ringed in the options with "Up Next" under it). That's as specified: the standing half keeps its strip until it's mocked (v3, above). But these are the captions Nick called AI, so the tabletop in v3.1's language is the next Booth mock.
- On the Duo flat, option titles wrap to two lines ("Night / Ferry") in a narrow column. They should shrink to 85% before wrapping, as Now and Up Next do.
- The band's name under the current star can sit on its own route line and a far star's dot ("Paper Lanterns").

**What the gate couldn't see:** the cap mid-drag (a still can't hold a drag, and the recording missed it), the springs' feel and the haptics, Reduce Motion, VoiceOver, and the Mac. These go on Nick's hand-check list.

### Booth round 3's recheck (2026-11-29, 11:50)

Shots in `shots/booth-3/fix/`, from main at fba0e6f (9ebb993). **Passes.**
- **The iPad's fade at AX5:** the cues show whole, then there's clear black down to the arc, with no half line.
- **The tabletop:** a guess's band word is the reason line under its title at every size.
- **The widget and the Live Activity:** the codes and BPMs are now SF Pro.

What the lead found outside the gate's scope goes in before launch: the Live Activity's rail, chips, gold pill and remaining SF Mono. That's booth-live-activity.md's new section, "Booth's language, 2026-11-29".

### Booth round 3's gate (2026-11-29, 11:25)

Shots in `shots/booth-3/`, from main at 4cee6da (7e230d9). **Verdict: passes, with one small fix to the iPad's new fade.**
- **The tabletop:** Up Next shows once, on the standing half. The lying half starts at In the Set, with the pick ringed in its key colour and "Up Next" as its reason line (`duo-tabletop-110-upnext.png`; `-predicted.png` for a guess). The standing half reads as a composed monitor with a pick and without one. AX5 and Increase Contrast hold.
- **One key edge:** with four flames in the list, the codes share a right edge and the BPMs a left edge down every list (phone, tabletop, iPad, the Mac render). The title takes the cut ("brand new ch…" on the phone), as the polish asked.
- **Codes in SF Pro across Booth:** 10B and 11A now match 2B and the BPMs beside them.
- **The reshoots:** iPad landscape breaks the long title before "(The Magician Remix)". Book posture and open flat wrap titles at words, with no six-letter cuts. iPhone portrait after Mixed In keeps Back on one line.

1. **Fix (small): the iPad's new fade still draws half a line against the arc** (`ipad-booth-landscape-long-title-ax5.png`). At AX5, "Echo Out, 8 bars" and its flames show at about a third of full strength, cut flat at the column's foot, which sits on the arc's top. The fade should reach nothing at the column's bottom edge, and the column should end 12pt above the arc's top (as Plans' fades end at their controls), so no line meets the arc half-drawn.

Ruled:
- **A guess's band word under its title on the tabletop:** it stands.
  - In the flames column it cost the row its key edge. Under the title is where the iPad and the set page already put a relation, and where the pick's "Up Next" goes.
  - It goes under the title always, not only when the row is tight, so the lying half has one row shape.
  - On the narrow half it's the band word alone; the reason shows on the standing half once the guess is picked.
  - The tabletop section's flat half (above) now says so.
- **BoothLiveActivity and TryNextWidget still in SF Mono:** agreed as a small follow-up. On the Lock Screen a code beside a BPM reads as another face, just as it did in Booth.
- **The Mac:**
  - The long-title render passes: it breaks before "(" and keeps one key edge.
  - The selected row's white code is still owed on a real capture. The render shows the unfocused `surface3` selection, where the key colour is right. With `macAccent` (m0-screens.md, call 6) the focused selection is the deep gold, so the check is now the code in white on `macAccent`.
  - The white sidebar in the render is the snapshot, as in group G.

### Booth round 2's gate (2026-11-29, 00:10)

Shots in `shots/booth-rows-2/` (booth-long/, duo/), from main at 8869bea (booth-rows-2, f1e8146). **Verdict: passes, with one fix for the tabletop to take in the next Booth pass.** The 21:50 gate's eight all landed: on iPhone landscape Up Next drops whole lines (the technique line goes with the long title, the cues clear the arc); the standing half's blocks sit centred a little above the middle and Now holds still when Up Next comes and goes; 32pt and more between the columns; the column heads share a baseline; Now takes three lines on the standing half; the title breaks before "(The Magician Remix)"; the option titles now wrap at words (the agent's own catch, "Lemonad / e Lido", is gone). Book posture and open flat cut the long title at two lines, and iPhone portrait after Mixed In keeps Back on one line.

1. **Fix: on the tabletop, Up Next shows twice** (`duo-halfopen-110-upnext.png`: Golden Mile with its cues and note on the standing half, then again, with the note, as the lying half's first block). The standing half is the monitor; it carries Up Next. The lying half starts at In the Set, and the pick stays where it was in its group, so picking changes a mark, not the list: its star drawn as a ring in its key colour, and "Up Next" in `ink2` as its reason line (where Needs a trick's reason goes). A tap on it does what a tap on Up Next does now. The note shows once, on the standing half. Everywhere else (one screen, no fold) Up Next keeps its block.

Ruled: the iPad "landscape" long-title shot is portrait (the simulator wouldn't turn); owed with the next iPad run, with the Mac reshoot this round didn't take. The long title is a real song: gate shots only, never anything public.

### The long-title and tabletop reshoot gate (2026-11-28, 21:50)

Shots in `shots/duo-tabletop/long-title/` (20:38 to 20:43) and the 20:20 tabletop set. **Verdict:** the 20:15 fixes landed (the standing half at this section's sizes, the note row, the fade above the home indicator, "Back" on one line), and the long title now takes two lines in every two-column layout, with Back's one-line rule holding on iPhone landscape, iPad, the Mac and the tabletop. One send-back, iPhone landscape showing part of a line. Two fixes on the tabletop's standing half. Then polish. All in Booth's files.

Send back:
1. **iPhone landscape shows part of a line.** With Now on two lines, Up Next's technique line is cut through its middle: the tops of the four flames sit as gold specks between "Out 3:12 → In 0:32" and Mixed In's arc (`iphone-landscape-long-title.png`). A line shows whole or not at all. When height runs out, Up Next drops whole lines from the bottom, the note first, then technique and flames; the title and the cues never drop, and the last line clears the arc by 12pt. What's dropped is a tap away on Up Next, as now.

Fix:
2. **The standing half is still half black.** At this section's sizes the two blocks fill the top 46% of the half and leave about 250pt of black down to the fold (`duo-halfopen-110-upnext.png`). The column widths cap the type, so move the blocks instead: one region centred between the strip and the fold, a little above centre, as tall as a full Up Next block at the current text size so Now doesn't move when Up Next comes and goes. Mocked from the shot's own pixels in `shots/duo-tabletop/ad-mock-standing-centred.png` (as built, then centred; with an Up Next, then after Mixed In). Centred reads as a monitor that was composed; top-anchored reads as a list that ran out. At accessibility sizes the half still scrolls from the top.
3. **Now's title runs into Up Next's star.** "Paper Lanterns" ends 15pt before Up Next's star, so "Paper Lanterns • Golden Mile" reads as one line. Keep at least 32pt between the columns: Now's title shrinks to 85% before it closes that gap, then takes a second line.

Polish, in the same pass if it's cheap:
4. **Column heads don't share a line** (rule 3). The second column's label sits below the first's: Up Next 4.7pt below Now on the tabletop, In the Set 3.3pt below Now on iPhone landscape, 8pt on the iPad and 8.5pt on the Mac, measured from the ink. In every two-column layout the heads share one baseline.
5. **On the tabletop Now's title cuts at two lines with room to spare** ("(The Magician R...", `duo-tabletop-long-title.png`). The standing half has the height, so there it takes up to three lines before it cuts. Elsewhere it stays at two, as Group E's gate says.
6. **A short parenthetical breaks inside itself:** "I Follow Rivers (The / Magician Remix)" on iPhone portrait, iPhone landscape, the iPad and the Mac. When the parenthetical fits on a line, the title breaks before "(" (join its words with no-break spaces when it's three words or fewer). The tabletop already breaks there.
7. **The flat half's note row doesn't follow Dynamic Type.** Its line measures the same 13.7pt of ink at the default size and at AX3 while the row's label and title grow. It's 15pt at the default size and scales with the row.
8. **The flat half's band words run into the controls.** The list column runs to the controls' column with no gutter, so "Needs a trick" ends 16pt from Back's glyph, and "Gold on Your..." is cut to make room for its band word. Give the list column a 24pt trailing inset, and let the title win: when a title and its band word don't both fit, the band word goes under the title as the reason line does on the iPad, and the row grows.

Reshoot with the next build:
- Book posture and open flat landscape (`duo-book-halfopen-110-upnext.png`, `duo-open-flat-180-landscape-upnext.png`): both predate the 20:15 gate's 6, so their titles still cut at six letters.
- iPhone portrait after Mixed In, for Back's one-line rule (only the tabletop and the iPad have an after-Mixed-In frame).
- iPhone landscape with the long title after 1, and the tabletop with an Up Next after 2 and 3.

Passes: nothing on or across the fold (measured on every half-open frame); Mixed In the only gold control, dimmed after mixing; the note row only when there's a note; the options fading over their last 24pt above the home indicator (`duo-tabletop-long-title-after-mix-back.png`; the 20:05 swap frames predate it); the iPad's "Back to Wasted" on one line, 27pt clear of the arc, and "Back" after a long title; the swap's immediate and settled frames identical but for the clock; the closed outer screen unchanged; the Mac reading as the phone does.

### Group E's gate (2026-11-28, 20:40)

booth-fixes (429f5ec) passes: the End sheet's constellation runs full width with the count centred and Save as a Set in `goldText` (iPhone and Mac), landscape's bottom row sits above the safe area, the Mac's empty-state hint is centred, and the Mac Booth window reads as the phone does.
- **Back's label, everywhere:** "Back to <title>" only when the whole label fits on one line. Otherwise it reads "Back", with "Back to <title>" as its VoiceOver label and tooltip. Never "Back to…" with no title, which says nothing. So iPhone portrait (a 110pt column beside a centred Mixed In) and the tabletop read "Back"; iPhone landscape, iPad and the Mac keep the title where it fits.
- **`booth.close`** ("Close") is approved, and it's the only new string.
- **The Mac's Your Night and Request sheets pass** (`shots/booth-fixes-check/`): short lists start at the top, and Close is a plain word.
- **Now's title still cuts in the two-column layouts** (`shots/booth-long/`, "I Follow Rivers (The Magician Remix)"): iPhone landscape and the Mac show "I Follow Rivers (The Magi..." on one line, with room to spare below it. Now and Up Next titles shrink to 85% first, then take a second line, and cut only after two lines, in every layout (the option rows already wrap). iPad portrait fits it on one line. Option reason lines may still cut in iPhone landscape, where height is short.

### The tabletop's gate (2026-11-28, 20:15)

Shots in `shots/duo-tabletop/` (branch `duo-tabletop-on`). It passes the template test and the gate's core: nothing on or across the fold, no box or rail, the swap keeps Now and Up Next in place, book posture splits at the fold, and the open flat and closed layouts are unchanged. It goes on once 1, 3 and 4 land and 5 is measured; 2 and 6 can go in the same pass (all in Booth's files, the booth-fixes agent).

1. **The standing half is half empty because its type shrinks too far.** Now renders near 27pt and Up Next near 22pt, against this section's 44 and 32. Set it at this section's sizes (Now 44 bold, artist 20, Up Next 32 bold, cues 28 mono, Now's column 52%), shrinking no further than 85%, then two lines. That fills the half and is what makes it readable from a step back. At AX3 it's already right.
2. **The flat half's first row** stays, as built, but reads as the note's row: under "Golden Mile", the note's start on one line, 15 `boothInk2`, ending in an ellipsis; a tap opens the whole note, as now. With no note there's no row (it does nothing then).
3. **The options list ends under the home indicator, cutting a row.** Fade it to `boothBlack` over its last 24pt and give it a bottom inset, so the last row scrolls clear of the edge.
4. **"Back to Paper Lant..." on two lines, 5pt from Request.** On the tabletop it reads "Back" alone, one line, with the song in its VoiceOver label and tooltip, and at least 16pt to Request.
5. **The hop's target:** read the Mixed In element's frame from the accessibility tree on `starhop-duo`. It must be at least the column's width less 24 by 96pt, and the largest target on the flat half. Under that, it's a fix.
6. **Titles cut at six letters** ("Night Fe...", "Lemona...") in book posture and open flat landscape, where key, BPM and flames hold fixed columns. A title wraps to two lines before it's cut. This also goes for iPhone and iPad landscape.

## What the gate checks

0. **The template test first** (art-bar.md rule 16), on every frame: no card, border, rail, tinted chip, capsule, divider or filled pill anywhere. Gold only on Mixed In, the flames and a nearing cue. Then cover the name and ask whether it could be anyone's AI-built app.
1. iPhone portrait, from a set: Now, Up Next with cues and a note, In the Set, Proven, and Could Work all on screen at the default text size; every title on the gutter's line.
2. iPhone landscape: Up Next whole, with Mixed In under it and never over it. When height runs out, Up Next drops whole lines from the bottom (the note, then technique and flames), never part of one.
3. iPhone after Mixed In twice: the strip has three stars, Back reads "Back to …" for 5 seconds, and a recording shows the arc drawing and Up Next moving into Now.
4. Request with a path: the path line (no box) and the path mark on Up Next.
5. iPad landscape, two columns; the Mac window.
6. iPhone at AX3: nothing truncates in Now or Up Next, and the option facts move under the titles.
7. No Up Next: "Pick what's next", the disabled hop.
8. The empty state and the end sheet, held to the same rule (no cards round Recent Nights: each night is its date line over its count, grouped by space, with its two actions as words).

## Strings (new, DRAFT)

| Key use | Text |
|---|---|
| Entry button, menu item, quick action | Booth |
| Context and More menu | Start Booth Here |
| Section labels | Now · Up Next · In the Set · Proven · Could Work |
| Primary button | Mixed In |
| Up Next empty | Pick what's next |
| Bottom bar | Back · Request |
| Back, for 5 seconds after Mixed In | Back to %@ |
| Path line | Path to %@ · %d hops · %d untried (now `booth.route*`, "Path to" since the copy pass) |
| Position (VoiceOver) | About %@ of %@ |
| Top leading | End |
| End sheet title | Your Night (was Tonight, which Recent Nights now uses for a night that started today) |
| End sheet count | %d songs, %@ |
| End sheet buttons | Save as a Set · Save New Transitions · End Night · Keep Going |
| Default set name | %@ night (the short date) |
| Empty state | Pick what's playing (existing draft) |

## Not now

- Reading what's playing from djay or rekordbox (there's no API on iOS). Advanced by hand is the spec, and an honest one.
- A dim or red-light mode. The system brightness does it, and black plus white is already easy on dark eyes.
- Requests from the crowd. That's another product.

## The redesign's gate (2026-11-28 evening)

Main 644445f, shots in shots/booth-redesign. The template test passes on every frame: type on black, stars in the gutter, codes bare, the hop as the one gold control, no box, rail, chip or pill. Rulings on where the build differs from this doc:

- **Up Next's note at 20pt on iPhone:** kept (the table says so now).
- **The disabled hop dims its arc** as well as its words: kept.
- **Up Next into Now** as a move and fade, not a shared-element transition: kept.
- **The Mac at the table's sizes,** not the mock's: kept.
- **"Mixed In" shrinking to 60% at AX5:** kept; it stays on one line.
- **`booth.route` with a comma:** kept.
- **The replace-night question** stays the system alert.
- **The audit test's contrast exception** on the untried Up Next band and the path line: kept, scoped to those elements by identifier, never the whole screen.
- **iPhone landscape's bottom row in the home indicator area:** not kept. Back, Mixed In and Request sit above the bottom safe area, so Mixed In's 44pt target never meets the home gesture.

Still to do (the audit's group E, 04:00): "Back to Wasted" stays on one line, truncating the title, as "Back and End" says (portrait wraps it to two); the End sheet's constellation runs the sheet's width with the count centred under it, and "Save as a Set" is `goldText`, the sheet's primary; the landscape bottom row above. Recent Nights passes as built.
