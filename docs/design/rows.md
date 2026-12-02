# Keys and rows without boxes

Written 2026-11-28 evening, after Booth's redesign ([booth.md](booth.md)) and the template audit ([desk/2026-11-28-template-audit.md](desk/2026-11-28-template-audit.md), items 1, 2, 6 and 10). Nick on Booth: "All of the buttons, all of the boxes, and especially the colored rail on the side." The same furniture is on the set page, the Song page, the Library and the map's nameplate; this takes it out, in Booth's language. Art bar rule 16 governs. Mocks: [rows-redesign/](rows-redesign/) (`mocks.swift` draws them).

![The set page, before and after](rows-redesign/before-after-set-page.png)

## 1. KeyBadge becomes the key's code (every screen)

`App/Components/KeyBadge.swift`, one change that reaches the Library, the set page, the Song page, the inspector, the map's cards and nameplate, Jot, Go to Song, the route sheet and Booth.

- **The code alone, in its key colour,** SF Pro semibold with monospaced digits (`.monospacedDigit()`, not SF Mono: its slashed zero and seriffed 1 read as another face on 10, 11 and 12; group B's gate, 2026-11-29). No fill, no stroke, no corner. `KeyPalette.color(key, scheme:)` as now.
- **Sizes go up a step,** since nothing frames it any more: small 12pt, regular 15pt, large 20pt (the Song page's stat uses 26pt, below). Keep the fixed minimum widths (30, 38, 52 scaled), now trailing-aligned, so a column of codes still lines up on its right edge.
- **No key:** the column stays its width and shows nothing. While the key is being found, the small `ink3` spinner sits where the code would be. Never "?" (N36). Spoken "Key unknown", as now.
- **On a selected accent row** (the Mac's table): the code goes white, as now. **Increase Contrast:** the code as is (each key colour is above 4.5:1 on the night); no outline comes back.
- `keyBadgeOnSelection` and the fill and stroke opacities in `KeyPalette` go unused; remove them.
- The name stays `KeyBadge` so call sites don't move.

## 2. The set page

`SetPage.swift`, `SetSongRow.swift`, `SetTransitionRow.swift`, `SetSupport.swift`, `SetFlowChart.swift`.

- **No rail.** The 3pt key-colour rail down the rows and the gradient between them are removed (`SetLayout.railWidth`, `railGap`, `SetKeyColor.rail`). The position number takes the rail's place at the leading margin. This undoes "the set page's signature" in SetTransitionRow's comment; the signature was the template.
- **A song line** (60pt, 44 on the Mac): position ("01", 13pt monospaced digits, `ink2`, a 20pt column), art 44pt, title 17 semibold `ink1` over artists 14 `ink2`, then the key code and BPM in fixed trailing columns. No background, no divider.
- **The line between two songs** (26pt) starts under the title column, so it reads as belonging to the pair, not as a row of its own: a small `arrow.down` (11pt semibold, `ink2`), then words.
  - **Saved:** the relation in words, then the flames, then the technique and the note's first words, one line, ending in an ellipsis: "Key +1, +0.9%  🔥🔥🔥🔥  Blend, warm-up into the first peak". 13pt `ink2`, flames gold. A star, when starred, sits before the flames in gold. No chips.
  - **Unsaved:** two lines (the gate's fix 1). The band word semibold in its band colour, with "Save Transition" trailing in `goldText` semibold, a word and not a button shape (the 44pt target stays); under it the reason in `ink2`, up to two lines, then cut at a word.
  - At accessibility sizes the line takes two lines: the relation and flames, then the rest.
- **The flow chart** sits on the night, with no card, no border and no padding box: its legend as two words with their line samples (Energy solid `ink1`, BPM dashed `ink3`), the lines, and under them one star per song in its key colour, in set order. The chart keeps its height and its locked state for the free plan (plans-screen.md), at 20% under the line and See Plans.
- **The title field** in Edit (`SetPage.swift` 515 to 535) can keep the system field; drop the custom `surface2` fill and hairline on iOS for the plain field style.

## 3. The relation, as words (everywhere it's chips)

`RelationChips` (and the band capsule in `MixCheckViews.swift`, line 180 on) become text: the facts joined by ", " in `ink2`, "Same key, +5.2%", "Key +1, +0.9%", "Relative, 0.0%"; the band word, where shown, in its band colour and semibold, then ": ". No capsule, no tint, at any size. This reaches the set page, the Song page's rows, Jot and the transition editor.

## 4. The Song page (and the iPad and Mac inspector)

`SongDetail.swift`, `SongHeader.swift`, `StatStrip.swift`, `TransitionRow.swift`.

![The Song page, before and after](rows-redesign/before-after-song-page.png)

- **The actions** under the title (Preview, Show in Star Map, Apple Music) are glyph-over-word buttons on the night: the glyph 20pt (gold for Preview and Show in Star Map, `ink1` for Apple Music), the word 13pt medium `ink1`, sharing the row in equal columns, each at least 56pt tall. No tiles, no glass, no `surface2`, no gold fill. Disabled Preview (no preview) is the same at 40%.
- **The stat strip** is four columns on the night, no tile and no dividers: the value at 26pt (the key as its code at 26pt in its colour; BPM, the energy number and length semibold monospaced digits in `ink1`, the energy bars beside the number), the label under it in 13pt `ink2` ("E minor", "BPM", "Energy", "Length"), and the source, where there is one, in 11pt `ink2` (art bar rule 15). The columns keep their tap targets (the key, BPM and energy menus).
- **"All estimates from the preview"** stays as the quiet line under the strip.
- **Mixes Into and Comes From rows:** art 44, title 17 semibold over artists 14 `ink2`, then the relation in words (13pt `ink2`); trailing, the key code and BPM on one line and the flames under them. No card, no border, no divider; 9pt above and below each row. An idea, a mashup and a heard-out pair keep their glyph before the relation words.
- **Notes** (the `groupBackground` in SongDetail) is the text on the night under its header, no box.
- **Try Next** rows are the same row with the band line in place of the flames.

## 5. Not in this change

One Song's node cards (audit item 3: drop the key-colour bar along each card's bottom edge) and the nameplate (item 10) get the new KeyBadge for free; their bottom bar goes in the next change, with Jot (item 4). The Library (item 6) needs nothing beyond KeyBadge.

## 6. The change after (audit items 3, 4, 5, 7, 8 and 9)

Ready for whichever agent takes it once sections 1 to 4 land. Same rule, same language.

- **One Song and the map's node cards** (`SongCard.swift`, the `rail` inset and its `edge`, around lines 74 to 91 and 273): remove the key-colour bar along the edge that faces the focus. The card stays a card (it's an object you tap and move), the line into it already arrives in the key's colour, and its key is now the code. Keep the card's 16pt continuous corners and hairline; give back the rail's inset to the content.
- **The nameplate** gets the code from section 1 and nothing else.
- **Jot** (`JotSheet.swift`): From and Into lose their bordered boxes. Each is one song line, as a Booth option is: the song's star in its key colour in a 26pt gutter (a hollow ring while the field is empty), the field's text or the picked song's title and artists, the key code and BPM trailing. Between them, where the vertical key-colour connector and its chip were, the relation in words under From's title column ("Relative, +0.8%", as section 3). The played key and Mashup controls become words with their glyphs (`⑂ 12B`, `Mashup`), `ink1` when on and `ink2` when off, no pills. The flames row, the note field (the system's field style) and Listen stay. The fields keep their 56pt minimum, so nothing moves (rule 4).
- **Onboarding page 4** (`docs/design/onboarding.md`, "Bring your songs"): the five rows lose their `surface1` cards. Each row is its gold glyph, the title 17 semibold `ink1` and the line under it 14 `ink2`, 64pt tall, grouped by space, a `chevron.right` in `ink3` trailing. Not Now as before.
- **The plans screen** (`plans-screen.md`): the five rows' glyphs go to `ink2`; only Try It Free is gold (with StoreKit's own selected ring on the picker, which is the system's). The plan cards' gold titles are StoreKit's styling of the product name; set the picker's tint so the names are `ink1`.
- **The store frames' Pro tag** (docs/marketing/store/visual-system.md, "Pro tag"): the capsule goes. "Pro" is set in the caption's own New York Bold at 60% of the caption size in `ink2` (the hop line stays the frame's one gold), on its own line centred under the caption, 12px below it on the 1320 canvas, with no shape around it. The screen keeps its place (the caption block is the same height with or without it, so frames don't jump in the listing).
- **The site** (`site/styles.css`): `.keys li` loses its border, fill and radius and becomes the code in its key colour with 16px between; `.pro-tag` becomes `goldText` with no border or fill; `.table-wrap` loses its fill, border and radius, and the table keeps hairline rules between rows only.

The template test, then each device, then AX5.

## The gate

The template test first (art-bar.md rule 16): on the set page and the Song page, on iPhone, iPad (portrait and landscape) and the Mac, no box, rail, chip, capsule or filled tile; the key everywhere as its code. Then: a set page with an unsaved pair and a starred one; the free plan's locked chart; a song with no key (blank column, spinner while it's found); AX5 on both pages; Increase Contrast; the Mac's selected row (white code).

### The rows gate (2026-11-28, 22:40)

**Send back one fix, then it passes.** The template test passes on iPhone and on iPad in both orientations: no rail, no chip, no tile, no box on the set page or the Song page, the key everywhere as its code, the chart on the night, the actions glyph over word, the stat strip four columns with nothing around them. The rows read as Starhop's own, not a list template. Shot by the art director from main's rows code (starhop-phone and starhop-ipad, seed library, dark), in the ad-m3 worktree's `shots/rows-gate/` (not committed: the seed is Nick's library).

**Fix 1, the unsaved pair's reason is cut mid-number.** On the phone, "Save Transition" shares the line and leaves the reason about 130pt: "Should work: 112 to 1…", "Needs a trick: ride th…". The iPad cuts it too ("10B t…"). Section 2 asked for one line, and that was wrong. The unsaved line becomes two lines, always:

- Line 1: the arrow, the band word (semibold, its band colour, no colon), and "Save Transition" trailing in `goldText` semibold on the same baseline, its 44pt target as now.
- Line 2: the reason in 13pt `ink2`, from the band word's leading edge to the trailing margin, up to two lines, then cut at a word, the same rule as Try Next's reasons. On the phone that holds the whole reason.
- Every unsaved pair is two lines, so they read as one kind. When the pair is saved its line becomes the saved line (one line) and the rows under it move up; that's the save, and it's fine.
- At accessibility sizes the reason may take three lines.

**Polish 2, the stat strip with no key.** A song with no key (Neon Weather, keyless) shows the labels Key, BPM and Length over nothing, which reads as broken. Each unknown value shows an en dash ("–") at the value's 26pt in `ink3` (large text, so 3:1 is enough), keeping its label and its tap target, and VoiceOver says the existing words ("Key unknown", `key.unknown`; `bpm.unknown`; `stat.length.unknown`). Energy keeps its empty bars, which already read as none. No new strings.

**Passes.**

- The free plan's locked chart: with two sets, the first made (Longest chain) shows its chart and Mix check shows the sentence and See Plans over the lines at 20%. See Plans is the system's glass button, like Booth and Edit in the same toolbar, so it isn't the capsule the test means.
- A starred and saved pair, the relation in words, the flames in gold.
- A song with no key: the Library's key column blank, the spinner while it's found.
- AX5 on both pages; Increase Contrast (the codes hold as they are).
- One Song's node cards on iPhone and iPad: the key-colour bar is gone, the key is its code, the line arrives in the key's colour, and the cards keep their corners and hairline (section 6).
- Jot as two song lines, the relation in words between them.
- iPad: the set page beside the sidebar; the Library table with the inspector, whose Mixes Into, Comes From and Try Next rows follow section 4. The Library table's hairlines between rows are the table's own rule, not a row divider.

**The five departures, all accepted.**

1. The position number and the arrows in `ink2`, not `ink3`. `ink3` measured 4.3:1, short of 4.5 for 13pt; next to a 17pt semibold `ink1` title the number still sits back. Section 2 now says so.
2. The key code keeps the old badge's size as an invisible hit area. A target, not a shape: nothing is drawn.
3. An unknown key shows no text in the rows. The gate asked for a blank column. The stat strip is the one place that needs a mark (polish 2).
4. Try Next titles take two lines: wrap before cut, as Booth.
5. Jot keeps its From and Into labels. Jot is a form, and the words say which end is which; they're words, not furniture.

Left alone, as the implementer said, outside this change: the map's hover capsule on a link, the transition editor's form and stat tile (group G), the Sets list's key strip, the route sheet's boxes (group B).

**Not shot.** The Mac: its screen was locked, and this desk never wakes it. The Mac's selected row (white code) and the 44pt song line are still owed, at the next shots run with the Mac awake. Light mode doesn't apply (the app is dark-only).

**For the shots kit.** `-StarhopOrientation` doesn't turn the iPad simulator: the iPad keeps whatever way it was last turned. Here the first run's portrait-flagged shots came out landscape, and the next run's landscape-flagged shot came out portrait. Probably the iPad refuses the window's request because the app isn't full screen there. Until that's fixed, a shot that needs an orientation should check the PNG's width before it counts.

**Reshoot after fix 1:** the phone's Mix check set page at the default size and at AX5, the iPad set page, and the keyless Song page for polish 2.

### The rows send-back's reshoot (2026-11-29, 00:10)

Shots in `shots/booth-rows-2/rows/`, from main at 8869bea (9a1f461). **Passes.** Fix 1 landed: the band word and Save Transition share the first line and the reason has its own, two lines at most at the default size, on the phone and the iPad. Polish 2 landed: the keyless Song page's strip shows the en dash in `ink3` for Key, BPM and Length.

The departures:
1. **At AX5 the unsaved reason runs to three lines:** accepted. At accessibility sizes the reason takes the lines it needs (cutting it at two would cut the meaning), and the row grows; the phone shot ends above it only because the row is tall.
2. **The iPad wouldn't turn:** accepted; owed with the next iPad run.
3. **No Mac reshoot:** still owed, with the gate's Mac half (the selected row's white code, the 44pt song line).
4. **A row with four flames sits its key and BPM about 13pt left of the others:** left for now, since it predates this change. On the polish list: the key and BPM keep one column edge down a list, so a row's flames take their room from the title, which truncates first.

## Strings

None new.

## The saved line at large sizes (2026-12-02, evening, from the Nick pass)

At xxxLarge on the iPhone, a set's saved line read "Same key, ≈−11% ★ I": its last part, "In G♭", was cut to one letter with no ellipsis. The parts of the saved line give way whole from the end, as Try Next's reasons do (ReasonClauseSelection):
- the relation and the rating star never go;
- a fact (the technique) shows whole or not at all;
- the person's own note may end in "…" at a word, but only if at least one whole word fits before it; otherwise it's left out.

**Gate:** the set page at xxxLarge and AX1 on the iPhone 17 Pro, with a technique and a note on the same pair.

**The gate (2026-12-02, at main after nickfix-c): passes, with two small changes.** At xxxLarge, Nick's own line reads "⑂ 2B Same key, ≈−11% ★", with "In G♭" left out whole. The technique goes whole, and at AX1 the note wraps to its own lines and ends "…" after a whole word.
- **A shortened note keeps at least two words** before "…". Otherwise it's left out whole: "In…" (Low Tide's "In G♭" at xxxLarge) reads as noise.
- **The rating star stays with the relation's last clause**, as Booth's does with its last word. At AX1 it sat alone at the end of the first line ("↓ ⑂ 2B ★", then "Clash, ≈+1.6%" under it).
