# Home Screen widgets

**Ruling: build them, two sizes, quick actions only, for the 1pm build. One swap: the medium's third action is the Star Map, not Add Songs.** Add Songs is something you do once, when you set up. A Home Screen slot is for what you do every week: capture a transition, play a night, look at the map. With no App Group there's no library data in the extension, so nothing here pretends to know your songs. Each widget is a set of doors, and it never changes, so its timeline is one entry, kept, as with Jot's Lock Screen widget.

Sources: docs/design/navigation.md (Capture outside the app), docs/design/booth.md (Entry points), docs/design/art-bar.md, `Widgets/JotLockScreenWidget.swift`.

## Small: Jot a Transition

```
┌────────────────────┐  nightNavy
│ ( ✎ )              │  44pt gold circle, goldInk glyph
│                    │
│                    │
│ Jot a              │  17pt semibold, white
│ Transition         │
└────────────────────┘
```
- **Background:** `nightNavy` #060911 as the `containerBackground`. Flat: no stars or nebula, since nothing moves at rest and a field behind text costs legibility.
- **Top left:** a 44pt `starGold` circle with `square.and.pencil` at 20pt semibold in `goldInk`. It's the widget's one gold fill, as in the app, because Jot is the primary action (art-bar rule 5). Never white on gold.
- **Bottom left:** "Jot a Transition", 17pt semibold white, up to two lines, leading-aligned, with 16pt insets.
- **Tap:** `starhop://jot`, which opens Jot with From focused, as the Lock Screen widget does.

## Medium: Jot, Booth, Star Map

```
┌──────────────────────────────────────────┐
│ ( ✎ )               ┌──────────────────┐ │
│                     │ 🎧  Booth         │ │  surface1, 14pt corners
│                     └──────────────────┘ │
│ Jot a               ┌──────────────────┐ │
│ Transition          │ ⟡  Star Map       │ │
│                     └──────────────────┘ │
└──────────────────────────────────────────┘
```
- **Left half:** the small widget's Jot, the same glyph, circle, words and link, so the two sizes read as one thing.
- **Right half:** two rows of equal height, 8pt apart, each a `Link`.
  - **Booth:** `headphones` at 17pt in `ink`, then "Booth" at 15pt semibold white. Opens `starhop://booth`, which resumes the night if one is open and otherwise shows Booth's empty state, as the quick action does.
  - **Star Map:** the hop symbol (`Image.hopSymbolName`, the app's own) at 17pt in `ink`, then "Star Map". Opens `starhop://map`, the Star Map as you left it.
  - **Rows:** `surface1` fill, 14pt continuous corners, 1pt `hairline` border, 12pt inner padding.
- **No gold on the right.** One gold fill per widget, and it's Jot's.
- **Glyphs** are white (`ink`), not gold: in the app, gold glyphs mark the current place, and nothing here is current.

## Plumbing the design needs

- **Two new links** in `StarhopLink`: `starhop://booth` and `starhop://map`. They're answered where `jot` is (`RootView`): Booth through `BoothRequests.shared.request()`, the map by setting the section.
- **The hop symbol** is a custom symbol in the app's asset catalog. Give the extension an asset catalog with it, and move `jotGold` there as `starGold` while you're at it. If it can't make 11:15, use `sparkles` and say so in What to Test. Don't ship a different glyph silently.
- **Colours** the extension needs: `nightNavy`, `surface1`, `hairline`, `starGold`, `goldInk`, `ink`. Take them from the app's palette and don't retype them.

## Rendering modes

- **Full colour:** as drawn above.
- **Tinted and clear (iOS 26):**
  - the gold circle is `widgetAccentable()`, so it takes the person's tint;
  - its glyph stays knocked out;
  - the rows' fills drop to the system's material;
  - every glyph and word is primary.

  Nothing may rely on gold alone, and nothing does, since every door has its word.
- **StandBy:** the small Jot. Its black ground and large glyph already suit a night stand.

## Where they appear

- **iPhone and iPad Home Screens and Today View:** small and medium.
- **The Mac desktop and Notification Center:** the same two, at no extra cost, since the extension builds for the Mac. Links open the app's window.
- **Not large or extra large:** with no data there's nothing to fill them with.

## Accessibility

- **Each door is one element:** "Jot a Transition", "Booth", "Star Map", each a link.
- **The small widget** is one element with Jot's label.
- **Text at large sizes:** the system scales widget text within limits. "Jot a Transition" may take its two lines. Row titles stay one line and are short enough.

## Strings (new, DRAFT)

- **Gallery names and descriptions:**
  - Small: "Jot a Transition", "Jot a transition the moment you hear it."
  - Medium: "Starhop", "Jot a transition, open Booth or go to the Star Map."
- **Reused:** "Jot a Transition" (`jot.title`), "Booth" (`booth.title`) and "Star Map" (`section.map`).

## If there's time: a Booth control

Nick asked for more Control Center. A second control beside Jot's: **Booth**, `headphones`, white (not gold, since Jot's control is the gold one), opening `starhop://booth` through an `OpenIntent`. It goes in Control Center, on the Lock Screen's corners and on the Action button: the walk to the booth, phone in hand, one press. It's the same plumbing as `JotControl`. Build it only after both widgets are done.

## What the gate checks

On starhop-phone and starhop-ipad, by hand or with a gallery shot:
1. **Small and medium** on the Home Screen, dark, in full colour and tinted.
2. **Each door** opens what it says: Jot with From focused, Booth's empty state, and the Star Map.
3. **Booth with a night open** opens on that night.
4. **The Mac:** both widgets in the widget gallery.

## Not now

- **Data widgets:** ruled in below (Try Next), now that the App Group exists.
- **A ShazamKit "what's playing" widget** waits for the ShazamKit service on the App ID and a real microphone.

## Afternoon rulings, 2026-11-18 (for after the 14:30 build)

### a. The Booth control: confirmed, with Listen beside it

The design above stands: **Booth**, `headphones`, white, opening `starhop://booth`, in Control Center, on the Lock Screen's corners and on the Action button.

It's joined by a third control from docs/design/listen.md: **Listen**, `shazam.logo`, white, opening `starhop://listen` (Jot with From already listening). Jot keeps the gold. In the gallery the order is Jot, Listen, Booth, which is how often each gets reached for.

### b. One data widget earns a slot: Try Next

**Try Next** is the one this afternoon: one untried pair that should work, from your own library, a new one each morning. It's the only one of the three that brings you something you didn't already know, and it's what the app is for: the next hop. The other two lose:
- **A recent transition** shows you what you just did.
- **A set's next song** is Booth's job, and Booth's Live Activity does it on the night.

**What it picks.** The app writes the picks into the App Group, and the widget only reads. The app writes up to 7 pairs whenever the library or its transitions change:
- the Song page's own Try Next (`MixCheck.ranked`, `isFit`, untried);
- taken from the songs you've used most (most transitions), Should work first, then Needs a trick;
- no song twice in the 7.

With each pair it writes both songs' title, artist, key, whole BPM, the band, Mix check's reason line (trick first), and a 120pt thumbnail of each song's art saved into the group.

**Timeline:** one entry a day, at 6am local, stepping through the 7 pairs. Nothing moves in between, and the art never changes under you.

**Small:**
```
┌────────────────────┐  nightNavy
│ TRY NEXT           │  11pt semibold, tracking .08em, ink2
│ [A]╲               │  A's art 40pt, B's art 40pt overlapped
│     ╲[B]           │  with the hop line between, A's key colour into B's
│ Ritual             │  15pt semibold, white, one line
│ → Saving Up        │  15pt semibold, white, one line
│ Should work        │  13pt semibold, band colour
└────────────────────┘
```

**Medium:**
```
┌────────────────────────────────────────────────────┐
│ TRY NEXT                                           │
│ [A] Ritual            ┄┄┄┄┄▸  [B] Saving Up        │
│     Tiësto · [2B] 115           Dom Dolla · [2A] 130 │
│ Should work: 115 to 130 BPM (+13%), 2B to 2A, …    │  13pt: band word in colour, reason in ink2
└────────────────────────────────────────────────────┘
```
- **A on the left, B on the right:** 52pt art, title 15pt semibold, artist 13pt `ink2`, Booth's small key badge and BPM.
- **The hop line** between the two arts, 2pt, dashed (untried), from A's key colour into B's, with the arrival dot.
- **Bottom line:** the band word in its colour, a colon, then the reason in `ink2`, one line, cut at the tail.

**Colour:** `nightNavy` ground, key and band colours only, no gold. The widget suggests; it doesn't act. **Tinted and clear:** the art goes to the system's treatment, and the band word and the line take the tint. Words carry the meaning, so nothing depends on colour.

**Tap:** opens Jot with From and Into filled, exactly as tapping a Try Next row on the Song page does. Saving is still the person's choice. The new link is `starhop://jot?from=<id>&into=<id>`, which extends `StarhopLink.jot`.

**States:**
- **No library yet:** "TRY NEXT" then "Add songs, and the pairs worth trying show up here." 15pt `ink2`. A tap opens Add Songs (`starhop://import`).
- **Nothing left to try** (every fit pair is already a transition): "Every pair that fits is already a transition. Jot a new one." A tap opens Jot.
- **Still reading** (songs are in, but fewer than two have both a key and a BPM yet): "Still reading your songs. Pairs to try show up here soon." 15pt `ink2`, as the empty state. A tap opens the Star Map, where the reading shows. Added 2026-11-24 (fix-plumbing), so a library that is still being read never says "Add songs".
- **Art missing:** the key-colour tile with `music.note`, as the map draws a song with no art.
- **Placeholder** (the gallery): Ritual into Saving Up from the demo library, never the person's own songs.

**VoiceOver:** "Try next, Ritual into Saving Up, should work, 115 to 130 BPM…".

**Strings (new, DRAFT):**
- `widget.tryNext.title`: "Try Next" (the gallery name), with the description "A pair from your library that should mix, a new one each morning."
- `widget.tryNext.label`: "TRY NEXT" (drawn in capitals by the style; the string is "Try Next").
- `widget.tryNext.empty`: "Add songs, and the pairs worth trying show up here."
- `widget.tryNext.allTried`: "Every pair that fits is already a transition. Jot a new one."
- `widget.tryNext.reading`: "Still reading your songs. Pairs to try show up here soon."
- `widget.tryNext.spoken`: "Try next, %1$@ into %2$@, %3$@"

**The gate:** small and medium, full colour and tinted, for four states: a pair, no library, still reading, all tried. Plus one tap that opens Jot filled.

## The gate, 2026-11-18 13:00

**Pass.** Branch `worktree-agent-ac11e3a078240acda` at e5f0228. Shots are in that worktree's `build/widget-shots/`.

**What passed:**
- **Small and medium, as drawn.**
  - The night navy ground holds on dark and light Home Screens.
  - The gold circle has the `goldInk` glyph.
  - "Jot a Transition" sits bottom left.
  - Booth and Star Map are white glyphs in `surface1` rows.
- **Tinted:** the circle takes the tint with its glyph knocked out, the rows go to the material, and every door keeps its word.
- **Gallery:** the names and descriptions are as written.
- **Taps:**
  - Jot opens with From focused.
  - Booth opens its empty state, "Pick what's playing".
  - Star Map opens the map as it was left.
  - The Mac's Booth link opens the Booth window.

**Two departures, accepted:**
- **The system's content margins** in place of a fixed 16pt. The system's are right per device and per size.
- **Fixed point sizes on the Mac,** since Mac widgets don't scale with text size.

**Not shot, to look at before the 5pm build:** the iPad Home Screen, StandBy, clear mode, and a large text size (does "Jot a Transition" keep its two lines?).

**Seen in passing, for Booth rather than the widgets** (`mac-link-booth-window.png`):
1. **The position estimate runs past the song.** It reads "≈ 1:15:32 / 3:10" on a night resumed an hour later. An estimate past the length means nothing.
   - **In Booth:** it stops at Now's length, and 30 seconds past the length it's left out until the next Mixed In.
   - **In the Live Activity:** the timer's interval ends at the length (`Text(timerInterval: start...start + length)`), so it stops at "3:10" by itself.
2. **The reason line's BPMs aren't whole.** Dummo Loop's row says 99, and its reason says "112 to 98.7 BPM". The reason line takes `BPMText.whole` like every row, and the percentage keeps its one decimal: "112 to 99 BPM (−11.9%)".

## The gate, Try Next and the controls, 2026-11-18 15:50

**Try Next: pass, with one wording fix before the cut.** Branch `worktree-agent-ac11e3a078240acda` at 2d057d3. Shots are in that worktree's `build/widget-shots/trynext-*`.

**What passed:**
- **Small, as drawn:**
  - the two arts overlapped, with the dashed hop line from A's key colour into B's;
  - "3am", then "→ Pretty Fly (Fo…";
  - the band word in its colour;
  - no gold.
- **Medium, as drawn:** A and B, each with art, title, artist, key badge and whole BPM, and the dashed line between them.
- **Empty states:** both sentences are as written, in `ink2`, in small and medium.
- **Taps:**
  - a pair opens Jot with both songs filled;
  - all tried opens Jot empty;
  - no library opens Add Songs.
- **The gallery:** name and description as written.
  - The placeholder shows Ritual and Saving Up on key-colour tiles with `music.note`, not their album art. That's right: the extension mustn't bundle real album art.

**Two changes, accepted:**
1. **The small widget shows the band word alone** ("Needs a trick"). The trick and the reason are on the medium widget, and in Jot after a tap.
2. **In tinted mode the art is desaturated and takes the tint,** rather than going flat white. The words still carry the pair.

**Fix before the cut: the medium widget's bottom line has two colons in a row.** It reads "Needs a trick: key shift: Works if you pitch…".
- **What to show:** the band, with its trick when there is one, in the band colour, as Jot's band badge writes it. Then " · ", then the reason in `ink2`, cut at the tail.
  - "Needs a trick: key shift · Works if you pitch Pretty Fly…"
  - "Should work · 115 to 130 BPM (+13%), 2B to 2A"
- **The same separator** as the Lock Screen's how line.
- **VoiceOver** reads it with a comma in place of the dot.

**After the merge, check:** the reason's BPMs are whole ("116 to 123 BPM"), from the lead's a972813.

**The Listen and Booth controls: accepted unseen.** The simulator draws their glyphs blank and doesn't answer taps. They use Jot's control plumbing with the glyphs and links ruled above. On the first TestFlight build, on a real iPhone, check:
1. Control Center's gallery lists Jot, Listen, Booth, in that order.
2. Listen shows `shazam.logo` and Booth shows `headphones`, both white; only Jot is gold.
3. Each opens what it says: Listen opens Jot already listening, and Booth opens Booth, or the night that's open.
4. One on the Action button.

**Re-check, 16:05: the fix passes** at ac11810.
- The bottom line reads "Needs a trick: key shift · Works if you pitch Prett…" and "Should work · 115 to 130 BPM (+13%), 2B to 2A".
- The band and trick are in the band colour, the reason in `ink2`.
