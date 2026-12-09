# Booth's door, Later, and Booth explained by its screens (1.2: A1, A4, A6)

**For 1.2.** Written 2026-12-09 by the art director, from docs/plans/1.2.md (A1, A4, A6) and docs/design/1.2-art-director.md. Art director's calls; Nick may overrule. Nothing is built until Nick has seen the plan. Sources:
- booth.md (the night, Up Next, End, Recent Nights, the empty state);
- `App/Components/NowPlayingBar.swift` and `App/Shell/CompactRoot.swift` (the tab bar's bottom accessory, which today shows only while a preview is loaded);
- the first-run walk (build/research/first-run-1.2/, frames named below).

## A1. What's playing: one slot above the iPhone tab bar

**The rule:** the tab bar's bottom accessory is always on, and it shows what's playing. That's a night, a preview, or neither. It's one slot in three states, never two bars.

| State | When | What it shows | A tap |
|---|---|---|---|
| **The night** | A Booth night is running (from its first Now until End) | Leading: Now's star (8pt, its key colour), then Now's title in `ink1` semibold, one line, and its key in key colour. Trailing: "then" in `ink2`, Up Next's title in `ink2`, and its key. If a preview is playing too, play/pause sits at the far trailing edge | Opens Booth where the night is (resume) |
| **A preview** | A song is loaded in the player, and no night is running | NowPlayingBar as it is today (art, title and artists, play/pause, the Apple Music link, the gold progress line), plus a Booth button: the `headphones` glyph in `starGold`, 44pt target, before the Apple Music link | The row opens the song, as today. Booth starts Booth from that song (Start Booth Here) |
| **At rest** | Nothing loaded, no night | The `headphones` glyph in `starGold`, "Booth" in `ink1` semibold, and under it "Start from any song" in `ink2` footnote | Opens Booth's start (below) |

- **Minimized** (the tab bar's inline placement, on scroll, outside the Star Map, as today):
  - the night shows Now's star and title;
  - a preview shows art and play/pause, as today;
  - at rest it shows the glyph and "Booth".
- **The glass** is the accessory's own, tinted night at 0.9 as NowPlayingBar's is now. The gold is the glyph alone, and Booth's words are never gold. On the Star Map, Jot's pencil stays the screen's one gold fill. The glyph is a stroke, so it doesn't compete.
- **The Star Map's foot** (walk 10, t4-batch-06: five layers over the labels). The accessory is now always there, so two things change with it:
  - The map's Fit counts the accessory's height in its bottom inset, so no label sits under it.
  - "Reading BPM and key, 2 of 5" leaves the stack. It becomes the Star Map title's second line ("Star Map" over "Reading BPM and key, 2 of 5"), as the Sets title carries "4 sets".

  That leaves the foot with the nameplate card, the view control and the accessory, over the tab bar.
- **iOS before 26.1** keeps CompactRoot's capsule fallback, with the same three states inside the capsule.
- **Accessibility:**
  - The night reads "Booth. Now: Losing It, 4B. Then: Body, 4B." with the hint "Opens Booth."
  - At rest it reads "Booth. Start from any song."
  - The preview's Booth button reads "Start Booth from Losing It".
  - Every target is at least 44pt, and the slot grows with Dynamic Type to its two lines. At AX sizes the night shows Now's title only, and "then" and Up Next move to the accessibility label.

**Booth's start** (the at-rest tap, the iPad sidebar row, a deep link) is booth.md's empty state, with your sets added. From the top:
1. "Pick what's playing" and its search field, as now.
2. The quiet line, as now.
3. **"Or start a set"** (new, a section header in `ink2`), then your sets as rows: name, songs and length. A tap starts Booth at that set's first song.
4. Recent Nights, as now.

That's how Booth says a set isn't needed: it offers both, in that order. With no sets, the section isn't there.

**iPad and the Mac:** a sidebar row **Booth** (the `headphones` glyph, the word), after Add Songs, before the Sets section.
- During a night, the row's second line reads Now's title, then "then", then Up Next's title, in `ink2`.
- A tap opens Booth (resume or start).
- The places stay one tap away (N26, N27).
- The Mac keeps its menu items.

**The one-time "New:" line (Nick said yes, 2026-12-09, decision 3).** After the update, the at-rest subtitle reads "New: start from any song" until Booth is first opened from the slot. From then on it reads "Start from any song". A fresh install never sees "New:".

**Second doors stay:** the set page's Booth button (which never folds, since 1.1.1), Start Booth Here in menus, the quick action, the widget and the Live Activity.

## A4. Later, in Booth's search

Request's search results (Apple Music and the library) get a second, visible action: **Later**, a trailing text button in `boothInk2`, 17pt, with a 44pt target, after the key and BPM.
- **A tap on the row** stays Request's play-to: it routes to the song.
- **Later** adds the song to the library (an Apple Music song is added and read like any new one) and touches nothing in the night: not Now, Up Next or the route.
  - The search closes.
  - Booth's Request line reads "Saved for later: Lantern Road" for 3 s, then swaps back to "Request" (rule 8, the same in-place swap as Back's "Back to…"). The title is cut with "…" if it's long. There's no toast.
- **A song already in the library** shows Later too: it marks the song for this night and adds nothing.
- **A line the catalog can't find** offers "Keep as an Idea" in the same place, saved in its own words (Ideas holds words that aren't songs yet).
- **Where they wait:**
  - The End sheet gets "Saved for later" under the night's count, listing the songs (title and artist, one line each). Its rows don't open anything, since the sheet's choices are about the night.
  - Recent Nights keeps them with their night ("3 saved for later" on the night's row). The night's detail lists them, and a tap opens the song's page once Booth is closed.
  - They're in the Star Map at once (N13), under "No key yet" until read, and at the top of the Library's Recently Added.
- **No automatic "Later" set.** Free holds one set.

## A6. Booth, explained by its screens

Doors and states come first, and tips only where they can't reach. That's N28 as Nick amended it on 2026-12-09: "We can do tips and we can do a walkthrough if we need to. As long as we actually need to." Each of these is a word on a control, a motion, or a state that says what happened, so none needs a tip. If the re-walk on the candidate still finds Mixed In unclear, the fallback is a one-line tip under the crossfader on the first night ("Slide when the mix is done"), shown once.

1. **Mixed In shows itself by moving** (t6-booth-07). In a person's first night, once Up Next is first set:
   - The crossfader's thumb slides a third of the way toward Up Next's key and back, once, over 1.2 s (`Motion.standard`, off under Reduce Motion).
   - The first Mixed In then plays at half speed: Up Next rises into Now, and a star joins the constellation.
   - It happens once ever. There's no words and no tip.
2. **Up Next has a way back** (t6b-save-01, t6b-save-04).
   - A visible ✕ (17pt, `boothInk2`, 44pt target, labelled "Clear Up Next") trails Up Next's line. It hands Up Next back to Booth's top suggestion, or to "Pick what's next" with none.
   - **A tap** on an option or a result is the one way to queue. **A long-press** opens the song's menu: Play Next, Later and Song Page. It never queues (N23).
3. **A reason wraps, never cuts** (t7-next-02, "cut rather than bl…"). An Up Next reason or tip takes up to three lines. N8's one line is for names, and these are sentences.
4. **A path names its songs** (t8-path-02, "4 hops, 4 untried"). The path line reads "Path to Baianá: Body, Lose Control, Piece Of Your Heart". The hops are in order, in `boothInk`, and wrap to two lines. The untried count follows in `boothInk2` ("2 untried"), and ✕ stays.
5. **Search says what it's doing** (t6b-save-02).
   - While a search runs, a row reads "Searching…" with the system spinner.
   - With nothing found, it reads "No match for "Titanum"", then Keep as an Idea.
   - A blank list never means two things.
6. **A request that adds a song says so** (t6b-save-05). When play-to adds an Apple Music song to the library, the Request line reads "Added to your library: Strobe" for 3 s, as Later's line does.

## Strings (new; the art director approves copy)

"Start from any song" · "New: start from any song" (after the update, until first used) · "then" · "Or start a set" · "Later" · "Saved for later" · "Saved for later: %@" · "%lld saved for later" · "Keep as an Idea" · "Clear Up Next" · "Play Next" · "Song Page" · "Searching…" · "No match for “%@”" · "Added to your library: %@" · "Path to %@: %@" · "%lld untried" · "Start Booth from %@" · "Booth. Now: %1$@, %2$@. Then: %3$@, %4$@." (VoiceOver) · "Opens Booth." (hint)

## Shots that prove it (phone at Large and AX3; iPad landscape)

- The slot at rest, with a preview, during a night, and minimized. Each on the Star Map and the Library, with the map's labels clear of the slot.
- The Star Map's title with "Reading BPM and key, 2 of 5" under it, and the foot with three layers.
- Booth's start with "Or start a set" and Recent Nights.
- iPad: the sidebar's Booth row at rest and during a night.
- Later: the results row with Later, the "Saved for later" line, the End sheet's list, and Recent Nights' count.
- Up Next's ✕, and a long-press menu.
- Mixed In's first-night motion (a recording, three stills).
- A three-line reason, the path line with its songs, Searching…, No match, and "Added to your library".

## Tests

- The accessory is present in all three states, and each tap lands where the table says.
- At rest it opens Booth's start, and a set row starts that set.
- Later adds the song without changing Now or Up Next, and the End sheet lists it.
- ✕ clears Up Next. A long-press never queues.
- The first-night motion runs once and never under Reduce Motion.
- Every new control has a label, and a 44pt target at AX5.
