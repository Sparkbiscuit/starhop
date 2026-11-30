# Starhop M1 step 1 screens

The spec tonight's build is made from: add and edit transitions, Sets and chains, the iPhone Sets tab, Sets, Ideas and Import in the iPad and Mac sidebar, and the map at four steps (docs/milestones.md, M1 step 1). It builds on [m0-screens.md](m0-screens.md): its tokens, components, motion, copy rules and pitfalls hold unless this page says otherwise. The bar is [art-bar.md](art-bar.md).

**Tonight** marks what the ~10:00 internal build must have. **Follow** marks what can land after it; build none of it before every Tonight item works on all three devices.

No new colour tokens. Everything is drawn from the asset catalog the app already has (`nightNavy`, `surface1` to `surface3`, `hairline`, `ink2`, `ink3`, `starGold`, `goldText`, `goldInk`, `bandGood`, `bandTrick`, `bandHard`, `sidebarGold`) and `KeyPalette`.

## Calls

Art director's calls; Nick may overrule. The lead logs them in docs/decisions.md.

1. **A transition on a Song page opens the transition,** to rate and edit it. In M0 it opened the other song; that's now the row's art (preview stays one tap), the transition's header, and the row's context menu (Show Song).
2. **The map always shows four steps, with no Steps control.** Steps 3 and 4 show each card's single best next card, with the rest behind "N more", so far steps read as trails rather than a wall. Cards fade with distance, and the map's edges fade into the night, so a long tree trails off instead of being cut.
3. **iPhone has three tabs: Map, Library, Sets.** Ideas is a row at the top of the Library, the way Music puts Playlists at the top of its Library. Import stays a toolbar button and the empty state's button. Booth arrives with its own step.
4. **On iPad and Mac, Sets is one sidebar row** whose list opens in the main column, as on iPhone. Listing each set in the sidebar, like Music's playlists, is Follow.
5. **Edits save as you go.** No Save button anywhere; the transition sheet has Done. Undo is the system's (⌘Z, Edit menu, shake on iPhone). Deleting a set or a transition with a button asks once; the keyboard's ⌘⌫ on a transition doesn't.
6. **Rating an idea makes it Tested.** Flames mean you tried it. Status never moves back by itself.
7. **The flow chart is a shape, not a spreadsheet.** Energy as a gold area, BPM as a dashed grey line on its own scale, keys as badges along the bottom, no axis numbers or gridlines.
8. **The focus card's new buttons aren't gold.** On the map, gold means proven, playing and the path. "Add Next…" and "Add to Set" are `surface3` capsules with gold glyphs.

## Scope

| Area | Tonight | Follow |
|---|---|---|
| Shell | Sets tab; Sets, Ideas, Import rows; ⌘1 to ⌘5; the inspector shows a song or a transition | Each set listed in the sidebar |
| Map | Four steps, step limits and fades, the edge fade, lines you can tap, the focus card's action row, empty-side slots, new context menu items | Starred lines marked on the map; a Steps control only if the walk shows walls |
| Adding | Song Picker for Add Next and Add Before; Add Songs to a set; the Add to Set menu everywhere | Mashup switch in the picker; Apple Music results (M1 step 2) |
| Transition | Header with star, facts, flames, status, technique, cue points, notes, delete | Bars, Reverse, Make Mashup, "Saved Nov 15" footer |
| Sets | List with mosaics and key strips; New Set and New Chain; rename, duplicate, delete | Date, venue and notes; drag songs from the Library onto a set |
| Set page | Numbered rows with key rails, the rows between songs, Save Transition, reorder, remove, Add Songs…, After the last song, the flow chart, empty state | Chart scrubbing linked to the rows; the chart's audio graph description |
| Ideas | List, Go to Song from an idea, delete, New Idea; the iPhone Library row | Turning an idea into a song or transition |
| Import | iPad and Mac screen: a drop zone and Open Backup… | Each new source as it lands (Apple Music, djay, rekordbox, CSV, notes, files) |

## Shell

- **Sections.** `AppSection` gains `.sets`, `.ideas` and `.importSources`, in this order in the sidebar: Map, Library, Sets, Ideas, Import. iPhone tabs: Map, Library, Sets.
- **Symbols.** Sets `list.number`, Ideas `lightbulb`, Import `square.and.arrow.down`. A chain's row uses `link`.
- **Sidebar counts,** as the Library's now (`ink2` text on iPad, the system badge on the Mac): Library (songs), Sets (sets and chains together), Ideas. No count on Map or Import, and none at 0.
- **Night.** Only the Map turns the window night. Sets, Ideas and Import follow the system, like Library.
- **The inspector** (iPad, Mac) shows one thing: a song (`SongDetail(.inspector)`) or a transition (`TransitionDetail(.inspector)`), held as one `InspectorItem` in `AppModel`. It still never opens at launch.
- **iPhone stacks.** The Sets tab gets its own `NavigationStack` path (Sets, then a set, then a song). A transition is a sheet from wherever it's opened, since editing is a modal task.

## Map: four steps

**Tonight.** `MapLayout` already takes `steps`; raise it to 4 everywhere.

| | Limits at steps 1, 2, 3, 4 | Opacity at steps 1, 2, 3, 4 |
|---|---|---|
| iPhone | 3, 2, 1, 1 | 100, 85, 70, 55% |
| iPad, Mac | 6, 3, 1, 1 | 100, 85, 70, 55% |

- Cards at steps 3 and 4 are the same size as step 2's. A line takes its arriving card's opacity.
- Sibling order adds the star: rating, then starred, then status (played, tested, heard, idea), then title.
- "N more" works at every step, in its own lane under its row, centred on the gap nearest the row's middle. The rule is the same in every lane, and on iPhone top to bottom.
- **Draw-on** runs steps 1 to 4, 50ms apart (`Motion.drawOn(step:)`, already a loop over `metrics.steps`).
- **The hop.** A tap on a step 1 or 2 card hops as now. A tap on a step 3 or 4 card uses the far jump's crossfade (old tree out, new in), since a morph that far crosses the whole map.
- **Fit** has two cases (map re-gates, 2026-11-17).
  - **The whole tree fits at zoom 0.8 or more.** It's centred, capped at 1.0, with the art bar's margins round it: 16pt on iPhone, 20 on iPad and Mac. Nothing crosses an edge, so there's no fade and every card is crisp. Wasted on an iPad in landscape shows all four cards this way.
  - **The tree overflows.** Fit frames the focus and step 1 with the fade plus 8 round them (32pt on iPhone, 48 on iPad and Mac), never below 0.8. If they don't fit, the focus sits 42% along the axis, so the step after it shows whole.
  - The keyboard ring's reveal keeps the same 32 and 48pt.
  - **Follow:** an add slot Fit leaves less than whole is dropped from the bounds, and Fit runs again, so what shows is framed (art-gaps 12).
- **Fit fills the window** (tree pass, 2026-11-17; Nick on build 143: "the tree view doesn't necessarily take advantage of the space"). Fit zooms in to 1.25 on iPad and the Mac (1.0 on iPhone) when the tree has room, then spreads the tree into what the zoom leaves (`MapSpread`, `MapFit`): the gaps between steps grow up to 1.8 times, and the gap between step 1's cards grows to at most a card's own height (56pt on the Mac, 64 on iPad), so a small tree on a big window fans out instead of sitting small in the middle. It's worked out at Fit, a refocus, "N more" and a change of window, and left alone by a pinch. iPhone portrait keeps the table's gaps. The tree is still framed whole with the margins in `MapDevice`, or its focus and step 1 with the overflow margin.
- **Line labels never collide** (same pass; Nick: "the labels are overlapping a bit"). A line's label (the hover pill, and the pinned one when a click selects a line) is placed by the layout (`MapLayout.lineLabels`, StarhopCore's MapLineLabels): on its line, clear of every card, "N more" slot, empty slot, other line and other label, in the largest of three styles that fits: full (status glyph, key and tempo chips, flames), compact (glyph and flames) or mark (flames and their number, or the glyph). A line with no clear spot, at any Dynamic Type size, has none. A "N more" capsule on a lane that the lines leave no clear place for moves along the lane, past its siblings' ends, rather than sitting under a line.
- **VoiceOver** reads in play order, from before step 4 to after step 4.

**The edge fade** (art gap 1). The map's visible frame fades its content to nothing over the last 24pt on iPhone and 40pt on iPad and Mac. It's on only at a leading, trailing or bottom edge that the tree runs on past (`MapTreeFade`); an edge nothing crosses stays crisp, so a whole tree at Fit has no fade. The top has the toolbar's own scroll edge effect. The navy and the wash sit behind it, so the fade lands on night. Beside the sidebar or the inspector, the fade sits at that column's edge, so a card there dissolves rather than being sliced. Same with Increase Contrast and Reduce Transparency.

### The focus card's action row

**Follow** (moved from Tonight at the 2026-11-17 gate; it wasn't built, and it touches the hop's morph). Until it lands, the focus card's context menu carries Add Next…, Add Before… and Add to Set, and on iPhone a tap on the card opens the Song page with its add rows.

Under the stats row, as m0-screens.md reserved: 8pt gap, then two equal buttons in one row, 32pt tall. The card grows 40pt; nothing else moves.

- Each button is a capsule filled `surface3`, with a 13pt semibold glyph in `goldText` and a `.subheadline.weight(.semibold)` label in `.primary`, one line. Hover lifts the fill with white at 6%; a press is `Motion.press`. On touch the hit area is 44pt.
- Left: `plus`, "Add Next…", which opens the Song Picker after this song. Right: `text.badge.plus`, "Add to Set", a `Menu` (see Add to Set).
- iPhone's compact card becomes 338×188; the row spans the card's full inner width under both the art and the text. The iPad and Mac hero cards grow by 40pt.
- **In the hop,** the row belongs to the focus card alone. It fades out (0.1s) when a hop starts and fades in (`Motion.standard`) once the new focus has landed, so it never squashes mid-morph.

### Empty side

**Tonight.** Closes art gap 4. Where a side of the focus has nothing, a slot the size of a node card sits where the first card would land: radius 16, no fill, a 1.5pt `ink3` stroke dashed [5, 4]. Inside, centred: `plus` 15pt semibold in `goldText` and "Add Before…" or "Add Next…" in `.subheadline.weight(.semibold)` `ink2`. Hover: stroke `ink2`, fill `surface1` at 50%. A tap opens the Song Picker in that direction. No line runs to it. A slot shows only when it's whole and clear of the fade. One that would be cut or faded hides, as Add Before… does on an iPad in portrait; the context menu and the Song menu still have it. It replaces "Nothing before this yet", "Nothing after this yet" and "Nothing saved yet" on the map.

### Lines you can tap

**Tonight.** Each line becomes a target for its transition (m0-screens.md promised this for M1). Cards stay on top, so a card wins any overlap.

- Hit area: a 28pt band along the curve on touch, 12pt with a pointer (`contentShape` of the stroked path).
- **iPhone:** a tap opens the transition sheet.
- **iPad and Mac:** a click selects it. The line thickens by 1.5pt, the hover pill (Flames and RelationChips) stays pinned at its middle, and the inspector shows the transition. Clicking the sky or Esc clears it. A transition opened from anywhere else that's on the map shows selected too.
- Double tap on the sky still fits; a tap on a line isn't a tap on the sky.

### Context menus

- **Node card:** Play Preview, Show Song, Edit Transition (the one joining it to its parent), Add Next…, Add to Set, Open in Apple Music.
- **Focus card:** Play Preview, Show Song, Add Next…, Add Before…, Add to Set, Open in Apple Music.
- VoiceOver gets the same as named actions; "Edit Transition" is new on every node card.

**Follow:** a starred transition's end dot becomes a 9pt four-point star in `starGold`.

## Adding a transition: the Song Picker

One `SongPicker(mode:)` with three modes: `.next(from:)`, `.before(to:)` and `.addToSet(setID:)`. **Tonight**, all three.

**Opened from:** the focus card's "Add Next…", an empty-side slot, the Song page's add rows, context menus, the Song menu (N and ⇧N) and a set's "Add Songs…".

**Layout, iPhone.** A sheet at the `.large` detent with a `NavigationStack`. Inline title "After Wasted", "Before Wasted" or "Add to Friday Late", with the DisplayTitle title (no "feat."), ending in an ellipsis if long. Leading: Cancel. Add mode only, trailing: Done. Search is `.searchable` in the navigation bar drawer, always shown, prompt "Title, artist, key or BPM" (the approved prompt). On iPhone it isn't focused at first, because the best matches are the point.

**Layout, iPad.** A form sheet (`.presentationSizing(.form)`) at full height, the same content. **Mac:** a 480×560 sheet, built like Go to Song's popover: the field on top and focused, the first row highlighted in `surface3`, Up and Down move the highlight, Return picks it, Esc cancels, ⌘F focuses the field.

**The list,** `.plain` over `nightNavy`, like the Library:
- With no query, a section "Best Matches", every library song but this one ordered by `TempoRelation.compatScore` from the song in question (for `.before`, scored into it; for `.addToSet`, from the set's last song), ties by title. Its header carries the reference on the trailing side: KeyBadge(.small) and the BPM, so you can see what the chips compare against.
- With a query, Go to Song's ranking (titles, then artists; a key or tempo query filters), under "Library".
- **PickerRow,** at least 60pt tall: art 44 (`PreviewButton(.artwork)`, which plays the preview); the title in `.body` and the artists in `.subheadline` `ink2`, one line each; under them, RelationChips for the pair in the picker's direction. Trailing: KeyBadge(.regular) and BPM in the Library's fixed 40 and 48pt columns.
- **A pair already saved:** its chips go neutral (proven), followed by `link` 11pt and "Saved" in `.caption` `ink2`. Picking it opens that transition instead of making another.
- **Add mode:** a song already in the set shows `checkmark.circle.fill` in `goldText` beside its BPM, and tapping it does nothing.

**Picking,** a tap on the row outside its art:
- `.next` and `.before` save a transition (status Idea, rating 0, source manual) with a light impact haptic.
  - On iPhone the sheet pushes the transition editor in place, with the back button hidden and Done to close.
  - On iPad and Mac the sheet closes, the new line draws on with `Motion.drawOn` and the new card fades in, and the inspector opens on the transition.
- `.addToSet` appends the song with a light impact, and its checkmark appears with `.contentTransition(.symbolEffect(.replace))`. The sheet stays open until Done.

**Empty:** no other songs, `ContentUnavailableView` "No other songs yet"; no results, `ContentUnavailableView.search(text:)`.

## Transition

`TransitionDetail(id:layout:)`. `.sheet` on iPhone (the `.large` detent, inline title "Transition", or "Mashup" for one, Done trailing) and `.inspector` on iPad and Mac. One `Form` with `.formStyle(.grouped)`, background hidden over `nightNavy`, the same surfaces as SongDetail. Every control writes through at once.

```
 [ art A ] ──────• [ art B ]        art 88 (sheet) / 64 (inspector)
  Wasted      ☆     Ritual          the star sits on the hop line's middle, under it
  Tiësto…          Tiësto, Jonas…
  10B 112          2B 115
 ┌──────────┬──────────┬──────────┐
 │  Clash   │  +2.7%   │   +2     │  facts tile, surface1
 │   Key    │  Tempo   │  Energy  │
 │ 10B → 2B │112 → 115 │  6 → 8   │
 └──────────┴──────────┴──────────┘
 HOW IT WENT
   🔥 🔥 🔥 ○ ○
   [ Idea | Heard | Tested | Played ]
   Technique                Blend ⌄
 CUE POINTS
   Out of Wasted              1:52
   Into Ritual                0:16
 NOTES
   Loop the intro…
   Delete Transition
```

**Tonight:**
1. **Header,** no row background. Two equal columns, A and B, each with art (concentric corners) over the DisplayTitle title in `.subheadline.weight(.semibold)`, the artists in `.caption` `ink2` (one line each, centred), then KeyBadge(.small) and BPM in `.caption.monospacedDigit()`.
   - Between the arts, at their middle height, the hop: a 3pt line in a gradient from A's key colour to B's, round caps, ending in a 6pt dot in B's colour. A mashup shows `arrow.triangle.merge` 17pt `ink2` instead.
   - Under the line, between the titles: the star, a 22pt `star` in `ink2` or `star.fill` in `starGold`, with a 44pt hit area.
   - A or B's art plays its preview (`PreviewButton(.artwork)`, legal.md's one tap). The words under it open the song: on iPhone the sheet closes and the song is pushed; on iPad and Mac the inspector shows it. (Packet D's call, kept at the gate.)
2. **Facts tile,** built like StatStrip: `surface1`, radius 16, three columns with hairline dividers.
   - Each column: the value in `.title3.weight(.semibold).monospacedDigit()`, its name in `.caption` `ink2` (Key, Tempo, Energy), then the from and to values in `.caption2.monospacedDigit()` `ink2`.
   - Key's value is the relation label ("Clash", "+1", "Relative") and Tempo's the change ("+2.7%", "×2"), in their band colour by RelationChips' thresholds, or `.primary` once the pair is proven. Energy's value is the change ("+2", "−1" with U+2212, "0") in `.primary`.
   - No value: "?" in `ink2`.
3. **How It Went.**
   - Flames: five 26pt flames 10pt apart, leading-aligned; set ones are `flame.fill` `starGold`, the rest `flame` `ink3`. A tap on flame n sets n; tapping the current rating clears it to 0. Each change gives a `.selection` tick and bounces the tapped flame (`.symbolEffect(.bounce)`). VoiceOver sees one adjustable element, "Rating", valued "Rated 3 of 5" or "Not rated".
   - Status: a segmented `Picker`, Idea, Heard, Tested, Played, full width. Setting flames above 0 while it's Idea moves it to Tested (call 6).
   - Technique: a `.menu` Picker row: None, Blend, Cut, Echo Out, Filter, Loop, Drop Swap, Acapella, Spinback.
4. **Cue Points.** Two rows: "Out of Wasted" and "Into Ritual" (DisplayTitle titles, the label ending in an ellipsis if long). Trailing a 72pt `TextField`, right-aligned, `.monospacedDigit()`, placeholder "0:00", the `.numbersAndPunctuation` keyboard. It takes "1:52" or "112" and shows "1:52"; anything else goes back to what it was.
5. **Notes.** `TextField(axis: .vertical)`, 3 to 10 lines, placeholder "Add a note".
6. **Delete Transition,** a destructive button row. It asks with a `confirmationDialog` (one destructive "Delete Transition", plus Cancel), then closes the sheet or empties the inspector. On the map, the line and card fade out.

**On iPad and Mac** the inspector version is the same, with 64pt art and no title bar. On the Mac the Form's grouped rows are the system's, like System Settings.

**Follow:** a Bars menu row (None, 2, 4, 8, 16, 32) under Technique; Reverse and Make Mashup in the Transition menu and a trailing ellipsis menu; "Saved Nov 15" as the footer.

## Sets

### The list

**Tonight.** `SetsScreen`, the iPhone tab and the iPad and Mac main column for the Sets row.

- **iPhone.** Large title "Sets", subtitle "2 sets, 1 chain". A `List`, `.plain`, over `nightNavy` (dark) or the system background (light). Trailing toolbar: a `plus` `Menu` labelled "New" with New Set and New Chain.
- **iPad.** The same list in the main column, with the title and subtitle in the toolbar.
- **Mac.** The same as an `.inset` list, alternating rows off.
- **Sections** "Sets" and "Chains" appear only when both kinds exist; otherwise there are no headers. Each sorts newest change first.
- **SetRow,** at least 72pt tall (64 on Mac):
  - **Mosaic** 56pt (60 on iPad, 40 on Mac): the first four songs' art in a 2×2 grid, no gaps, clipped to a continuous radius of 18% of its size. With fewer than four songs, the empty quarters take the key-colour placeholder; with one song, its art fills the square; with none, `surface2` and `list.number` (or `link`) in `ink3`.
  - **Name** in `.body.weight(.semibold)`, one line. Under it, "12 songs, 48 min" in `.subheadline` `ink2` (the length from `durationMs`, formatted by the system's abbreviated units; left out when unknown).
  - **Key strip** under that: the set's keys in order as 4pt-tall segments, 2pt corners, 1.5pt gaps, each in `KeyPalette.base` at 90% (no key: `ink3` at 30%), at most 120pt wide (each segment min(12, the room per song)). It's decorative; VoiceOver skips it.
  - A tap opens the set (pushed).
- **Actions.** Trailing swipe: Delete (asks first). Context menu: Rename, Duplicate, Delete Set. On the Mac, Return opens and ⌘⌫ deletes (asks first).
- **New Set** makes "Untitled Set" (a chain, "Untitled Chain") and opens it with its title ready to rename.
- **Duplicate** makes "Friday Late Copy" just below it.
- **Empty:** `ContentUnavailableView`, the `list.number` symbol, "No sets yet", and a gold prominent "New Set" button.

### The set page

**Tonight.** `SetDetail(id:)`, pushed from the list on all three.

**Title.** `.navigationTitle($set.name)` with `RenameButton` in `.toolbarTitleMenu`, which also holds Duplicate and Delete Set. On iPhone the title is inline (it's a menu there). The subtitle is "12 songs, 48 min".

**Toolbar.**
- iPhone: trailing `plus` (Add Songs…), then Edit.
- Edit is a text button that reads Done while editing, in the same plain glass as the transition sheet's Done. Don't use the system `EditButton`: in iOS 26 its done state is a gold-filled checkmark with a white glyph (gate, 2026-11-17).
- iPad: trailing `plus`, Edit, then the inspector toggle.
- Mac: `plus` and the inspector toggle. Rows drag to reorder without an edit mode.

```
 ┌──────── flow chart, surface1 ────────┐
 │ Energy ━  BPM ┄                      │
 │   ╱‾‾‾‾╲___╱‾‾‾                      │
 │ [2B]  [10B]  [2B]  [2A]  [1A]        │
 └──────────────────────────────────────┘
 ▌01 [art] brand new chanel$       2B 126
 ▌         Clash  −11%  🔥🔥🔥  Blend  Loop the intro…
 ▌02 [art] Wasted                 10B 112
 ▌         Clash  +2.7%  💡 Idea
 ▌03 [art] Ritual                  2B 115
 ...
 ▌05 [art] Cops & Robbers          1A 136
   + Add Songs…
 AFTER COPS & ROBBERS
   [art] Batman Theme   chips   ⊕
```

1. **Flow chart,** when the set has two or more songs (below).
2. **The rows.** One list row per set item: the song line, then (except for the last song) the line between it and the next. Keeping them in one row means `.onMove` moves a song and its rows recompute after the drop.
   - **Song line,** 60pt tall (44 on Mac):
     - A 3pt rail at the leading edge in the song's key colour (`KeyPalette.base`), full height.
     - The position, "01", in `.subheadline.monospacedDigit()` `ink2`, 24pt wide.
     - Art 44 (32 on Mac) as `PreviewButton(.artwork)`.
     - The title in `.body` and the artists in `.subheadline` `ink2`, one line each.
     - Trailing, KeyBadge(.small) and BPM in fixed 36 and 40pt columns.
     - A tap opens the song: pushed on iPhone, the inspector on iPad and Mac. Context menu: Play Preview, Show Song, Show on Map, Move Up, Move Down, Remove from Set.
   - **Between line,** 32pt tall (26 on Mac):
     - The rail carries on as a 3pt vertical gradient from this song's key colour to the next's, so the set's rails make one unbroken line that changes colour down the page. It's the set page's signature; don't drop it.
     - The content starts at the title column. A saved pair shows RelationChips (neutral once proven), then `star.fill` 10pt `starGold` if starred, then Flames, or the status glyph and word when unrated ("Idea"), then the technique in `.caption` `ink2`, then the note's first line in `.caption` `ink2`, ending in an ellipsis. One line, always.
     - An unsaved pair shows RelationChips in their band colours and, trailing, `plus` and "Save Transition" in `.caption.weight(.semibold)` `goldText`.
     - A tap opens the saved transition (the sheet on iPhone, the inspector elsewhere, selected in `surface3` there). On an unsaved pair it saves it (Idea) with a light impact, then opens it.
   - **Edit mode** (iPhone, iPad): the between lines collapse (`Motion.standard`) so the reorder handles line up. Delete there removes the song from the set without asking (it's undoable).
3. **Add Songs…,** a row after the last song: `plus` and "Add Songs…" in `goldText`. It opens the Song Picker in add mode.
4. **After Cops & Robbers,** a section headed with the last song's title. Up to six rows, best first: songs it has saved transitions into that aren't in the set (by rating), then songs that fit (`compatScore` 0.7 and up). Each row: art 40, the title and artists, RelationChips from the last song, Flames if saved; trailing a 44pt `plus.circle` in `goldText`, which appends it. If the evening runs short, the fit rows go first and the saved ones stay.

**Empty set:** `ContentUnavailableView` "This set's empty" (a chain: "This chain's empty") and a gold prominent "Add Songs…". No chart and no between lines with one song.

**Follow:** Set details (date, venue and notes) as a section at the end; drag songs from the Library table onto the page on iPad and Mac.

### The flow chart

**Tonight.** `FlowChart(songs:)` in Swift Charts, inside a `surface1` card with radius 16, a hairline, 12pt padding and the page's margins. Height: 148pt on iPhone, 180 on iPad, 168 on Mac.

- **x:** the song's position, evenly spaced, with half a slot of room at each end.
- **Energy (1 to 10):** an `AreaMark` from `starGold` at 30% down to clear, a `LineMark` in `starGold` 2pt and `PointMark`s 5pt, all `.interpolationMethod(.monotone)`. A song without energy leaves a gap.
- **BPM:** a `LineMark` in `ink2`, 1.5pt, dashed [4, 3], with 3pt points, on its own scale: the set's lowest BPM minus 4 to its highest plus 4, mapped onto the plot's height.
- **Keys** along the bottom, under each point: KeyBadge(.small) when the set has at most 8 songs on iPhone or 16 on iPad and Mac; past that, an 8pt dot in the key's colour.
- **Legend,** top leading: a 10pt gold line and "Energy", a 10pt dashed `ink2` line and "BPM", in `.caption2` `ink2`.
- No y-axis labels, no gridlines, no x-axis numbers.
- When the set changes, the marks move with `Motion.standard` (none with Reduce Motion).
- VoiceOver: one element, "Set flow". Each song's energy, BPM and key are already on its row.

**Follow:** `chartXSelection` scrubbing with a 1pt `ink2` rule, highlighting the matching row; an `AXChartDescriptor`.

### Add to Set

**Tonight.** One `Menu` labelled "Add to Set", everywhere a song is: the focus card, node card and Library row context menus, the iPhone Song page toolbar (`text.badge.plus`, trailing), a set row's context menu and the Song menu. Inside: New Set, a divider, then every set and chain, newest change first, each with its `list.number` or `link` glyph.

- Picking a set appends the song with a light impact haptic and nothing else; you stay where you are.
- New Set makes "Untitled Set" holding the song.

**Follow:** New Set asks for a name in an alert with a text field.

## Ideas

**Tonight.** `IdeasScreen`: the sidebar's Ideas row on iPad and Mac, and pushed from the iPhone Library.

- **Title** "Ideas", subtitle "7 ideas". Trailing toolbar: `plus`, "New Idea".
- **List:** `.plain` on iPhone, `.insetGrouped` on iPad, `.inset` on Mac; newest first.
- **IdeaRow,** at least 52pt tall: a 17pt glyph in `ink2` by kind (artist `person`, note `text.quote`, unresolved `questionmark.circle`), then the text in `.body`, semibold for an artist, up to three lines (it's the user's own words, so it may wrap).
- **A tap** opens Go to Song with the idea's text as the query, with →, × and ? taken out (the web's rule).
- **Actions.** Trailing swipe: Delete, without asking (undoable). Context menu: Go to Song…, Delete. On the Mac, ⌫ deletes the selected idea.
- **New Idea** puts a row at the top with a focused text field. Return keeps it, and an empty one goes away.
- **Empty:** `ContentUnavailableView`, `lightbulb`, "No ideas yet".
- **The iPhone Library row:** while the library has songs, its first section is one row: `lightbulb` in `goldText`, "Ideas", and trailing its count in `ink2` and the disclosure chevron. It pushes IdeasScreen. It isn't a search result, so it hides while a search is on.

## Import (iPad and Mac)

**Tonight.** `ImportScreen` for the sidebar's Import row. It follows the system appearance, titled "Import".

- One centred column, at most 520pt wide, sitting a third of the way down.
- **The drop zone,** a button: radius 24, 220pt tall, full column width, a 1.5pt `ink3` stroke dashed [8, 6], no fill. Hover: stroke `ink2`, fill `surface1` at 50%. A click runs Open Backup….
- **Inside the zone,** centred: `square.and.arrow.down` 40pt `ink2`; "Drop a backup here" in `.title3.weight(.semibold)`; "Starhop opens .starhop.json and .segue.json files." in `.subheadline` `ink2` (the approved string).
- **Under the zone,** 16pt below: the gold prominent "Open Backup…" (`OpenBackupProminentButton`).
- While a file is dragged over the window, the existing drop overlay takes over as now.
- No other sources show until they work (art-bar rule 11).

**Follow:** a "From" list under the zone as each source lands.

## Song page and Library

**Tonight.**
- **Mixes Into and Comes From:** a row's art still previews; the rest of the row opens the transition (call 1). Context menu: Edit Transition, Show Song, Show on Map, Play Preview. VoiceOver's default action is Edit Transition.
- Each section ends with an add row: `plus` and "Add Next…" (Mixes Into) or "Add Before…" (Comes From), in `goldText` `.body`. An empty section shows only its add row. Its "Nothing after this yet" line retires.
- **Starred transitions** show `star.fill` 10pt `starGold` before their flames on TransitionRow.
- **iPhone Song page toolbar:** trailing "Add to Set" (`text.badge.plus`). The three action tiles stay as they are; the Apple Music link stays beside Preview.
- **Library rows and table:** the context menu adds Add Next… and Add to Set. The iPhone leading swipe stays Show on Map.

## Undo and deleting

**Tonight.**
- **One UndoManager per window,** the web's rule: each step puts back only what its action removed or changed, so later work survives.
- **What's undoable:** add, edit or delete a transition; new, rename, duplicate, delete, reorder or edit a set; add to or remove from a set; new or delete an idea; delete a song, which brings back its transitions and set slots too.
- **Action names** show as "Undo Delete Transition" in the Edit menu and the iPad's ⌘ overlay. A field edit is one step when it's committed (a flame tap, a picker choice, leaving a text field).
- **iPhone** uses the system's shake and three-finger gestures. No toasts.
- **Asking first:** deleting a set always asks, with a `confirmationDialog` holding one destructive button ("Delete Set") and Cancel. Deleting a transition with its button asks; ⌘⌫ doesn't. Deleting a song from the Library always asks (a trailing swipe with no full swipe, the context menu's last item, ⌫ on the iPad and Mac table): the song's title, "You'll lose this song and its 3 transitions." (just "You'll lose this song." with none), one destructive "Delete Song" and Cancel. Removing a song from a set and deleting an idea never ask.

## Motion and haptics

| Moment | Motion | Haptic |
|---|---|---|
| A transition saved from the picker | The new line draws on (`Motion.drawOn`), the new card fades in (`Motion.standard`) | light impact |
| Flames changed | The tapped flame bounces (`.symbolEffect(.bounce)`) | selection |
| Star | `star` to `star.fill`, `.contentTransition(.symbolEffect(.replace))` and a bounce | selection |
| Status, technique | the system's | none |
| A song added to a set | The row inserts (List's own), the chart's marks move (`Motion.standard`) | light impact |
| Reorder, remove | List's own; the between lines' chips swap in sequence (old out, then new in) | none |
| The focus card's action row | Out in 0.1s when a hop starts, in with `Motion.standard` once the new focus lands | none |
| A line selected (iPad, Mac) | Width and pill with `Motion.standard` | none |

With Reduce Motion each is the 0.2s crossfade; the bounce and draw-on are off.

## Keyboard and menus (Mac, and iPad with a keyboard)

| Menu | Commands |
|---|---|
| File | New Set ⇧⌘N, New Chain ⌥⇧⌘N, Open Backup… ⌘O |
| Edit | Undo and Redo (with action names), Delete ⌫ (removes the selected song from a set, deletes the selected idea, or asks to delete the Library's selected song), Find… ⌘F |
| View | Map ⌘1, Library ⌘2, Sets ⌘3, Ideas ⌘4, Import ⌘5, then M0's zoom, Fit Map and inspector items |
| Go | Back ⌘[, Forward ⌘], Go to Song… ⌘K |
| Song | Play/Pause Preview (Space), Show on Map ⌘L, Open in Apple Music, Add Next… (N), Add Before… (⇧N), Add to Set ▸ |
| Transition | Rating ▸ No Rating (0), 1 to 5 Flames (1 to 5); Status ▸ Idea, Heard, Tested, Played; Technique ▸; Star or Unstar; Delete Transition ⌘⌫ |
| Set | Add Songs…, Move Up ⌥⌘↑, Move Down ⌥⌘↓, Remove from Set, Rename, Duplicate, Delete Set |

- **Transition** commands are enabled while a transition is current: the inspector shows one, or a line or between line is selected.
- **Set** commands are enabled on a set page; Move and Remove need a selected song.
- **Song** commands act on the focus on the map, or on the selected row elsewhere.
- **Plain keys** (Space, N, ⇧N, 0 to 5, ⌫) are menu shortcuts, as Space is now, disabled while a text field has focus. No global key monitor.
- **On iPad** the same commands appear in the menu bar and the ⌘ overlay. ⇧⌘N and ⌫ may meet UIKit's own menus; watch MenuBuilder in the simulator log for conflicts, as M0's ⌘O and ⌘F did (docs/lessons.md).
- **After any change to focus** on the Mac, press every plain-key shortcut in the real app (docs/lessons.md).

## Accessibility

**Tonight.**
- **Labels.**
  - The flames control is adjustable ("Rating", "Rated 3 of 5").
  - The star is a toggle labelled "Star" with the selected trait.
  - A between line reads "Wasted to Ritual. Clash, up 2.7 percent. Rated 3 of 5. Blend." with the action Edit Transition, or "… Not saved." with the action Save Transition.
  - A set song row reads "1. Wasted, Tiësto, Matthew Koma. 10B, D major. 112 BPM." Rails, gradients and the key strip are hidden.
  - An empty-side slot is a button, "Add Next…".
- **Dynamic Type** to AX5 everywhere new.
  - At accessibility sizes a between line's chips, flames and technique stack in two lines (`ViewThatFits`), and the note drops. When the two chips don't fit side by side, they stack too (`RelationChips(wraps:)`), so a row is never wider than the screen (gate, 2026-11-17: at AX5, −11% ran off the edge and the rail touched the left edge).
  - The chart keeps its height and shows dots instead of badges.
  - Set rows and picker rows grow with their text; the badges drop under the artists, as SongRow does.
- **Increase Contrast:** dashed strokes go `ink2`, rails and the between gradient go opaque, hairlines 30%.
- **Targets** are 44pt on touch, including each flame, the star, the After section's add buttons and the focus card's action row.

## HIG pitfalls, new for M1

1. A Save button on the transition, or a toast for undo.
2. Gold fills on the map card's buttons (gold on the map means proven or playing).
3. Dashed outlines on anything that isn't an add slot or a drop zone.
4. Greyed-out import sources, a Booth tab or rows for anything not built tonight.
5. Between lines as their own List rows: they break reordering.
6. A between line or picker row that wraps to a second line at the default text size.
7. The flow chart with axes, gridlines and numbers; it's a shape.
8. The picker focusing its search field on iPhone, which hides the best matches behind the keyboard.

## Build order, tonight

1. Shell: the three new sections, the iPhone Sets tab, the sidebar rows and counts, ⌘3 to ⌘5, `InspectorItem`, empty screens.
2. `TransitionDetail` in both layouts, with undo.
3. `SongPicker` and every way in: the focus card's row, empty-side slots, the Song page's add rows, context menus, N and ⇧N.
4. Map: four steps with limits, fades and the step 3 and 4 crossfade, the edge fade, lines as targets and selection.
5. Sets list, set page (rows, between lines, reorder, remove, Add Songs…, After), Add to Set everywhere.
6. Flow chart.
7. Ideas, the iPhone Library row, Import.
8. The Transition and Set menus, plain keys, VoiceOver labels, AX5.
9. Every new string in `Localizable.xcstrings` as DRAFT (below).

## What the gate checks

Nick's library plus a debug flag that makes a set "Friday Late" (brand new chanel$, Wasted, Ritual, Saving Up, Cops & Robbers, so the last pair is unsaved) and a chain "Into Ritual" (brand new chanel$, Wasted, Ritual). Dark unless noted. Each line on iPhone, iPad and Mac unless it says otherwise.

- **Map.**
  - Wasted at rest with the action row.
  - Spring with its made-up links at four steps: the edge fade at both sides, no card sliced, fainter steps 3 and 4.
  - Saving Up with its "Add Next…" slot; I Follow Rivers with both slots.
  - iPad and Mac: Wasted with the Wasted to Ritual line selected and the transition in the inspector.
  - A recording on iPad: the line drawing on after a pick.
  - A recording on iPhone: a hop to a step 3 card (a crossfade, nothing flies).
- **Picker.** After Wasted with no query (best matches, Ritual marked Saved); with "spring"; Add to Friday Late with its songs checked.
- **Transition.**
  - Wasted to Ritual rated 3, Blend, both cues, a two-line note, starred.
  - The same unrated and Idea.
  - Light mode on iPhone. AX5 on iPhone.
- **Sets.** The list with both, in light and dark; the empty list.
- **Set page.**
  - Friday Late with its chart and one Save Transition.
  - iPhone in edit mode.
  - A selected between line with the inspector (iPad, Mac).
  - An empty set; light mode; AX5 on iPhone.
- **Ideas and Import.** Ideas (Nick's seven); the iPhone Library with its Ideas row; the Import screen on iPad and Mac.
- **Sidebar and menus.** Five rows with counts, light and dark; the Mac's Transition and Set menus open.
- **Everywhere:** no system blue on iOS, no white on gold, nothing wraps that should be one line, nothing sliced at a map edge, every new control seen before and after it's used.

## Proposed strings

Every string below goes into `Localizable.xcstrings` as DRAFT (its comment starting `DRAFT:`, state `needs_review`) until Nick approves it. Nick's style: no em or en dashes, short, contractions, point first, plain names and facts. Strings marked "approved" already exist and are reused as they are.

### New

| # | Key | Where | Proposed |
|---|---|---|---|
| 1 | `section.sets` | iPhone tab, sidebar row, View menu (⌘3), Sets title, a section heading in the list | Sets |
| 2 | `section.ideas` | Sidebar row, View menu (⌘4), Ideas title, iPhone Library row | Ideas |
| 3 | `section.import` | Sidebar row, View menu (⌘5), Import title | Import |
| 4 | `sets.count.sets` | Sets subtitle | one: %lld set / other: %lld sets |
| 5 | `sets.count.chains` | Sets subtitle | one: %lld chain / other: %lld chains |
| 6 | `sets.count.both` | Sets subtitle, when both exist ("2 sets, 1 chain") | %1$@, %2$@ |
| 7 | `sets.section.chains` | Sets list section heading | Chains |
| 8 | `sets.new` | Toolbar menu label and VoiceOver | New |
| 9 | `command.newSet` | File menu (⇧⌘N), New menu, Add to Set menu, empty state button | New Set |
| 10 | `command.newChain` | File menu (⌥⇧⌘N), New menu | New Chain |
| 11 | `sets.empty.title` | Sets, nothing yet | No sets yet |
| 12 | `set.defaultName` | A new set's name | Untitled Set |
| 13 | `chain.defaultName` | A new chain's name | Untitled Chain |
| 14 | `set.summary.songs` | Set row and set page subtitle | one: %lld song / other: %lld songs |
| 15 | `set.summary.withLength` | The same with the length ("12 songs, 48 min") | %1$@, %2$@ |
| 16 | `set.duplicate` | Title menu, context menu, Set menu | Duplicate |
| 17 | `set.copyName` | A duplicate's name ("Friday Late Copy") | %@ Copy |
| 18 | `set.delete` | Title menu, context menu, Set menu, the dialog's button | Delete Set |
| 19 | `chain.delete` | The same for a chain | Delete Chain |
| 20 | `set.empty.title` | Set page, no songs | This set's empty |
| 21 | `chain.empty.title` | Chain page, no songs | This chain's empty |
| 22 | `set.addSongs` | Set toolbar, the row after the songs, the empty state, Set menu | Add Songs… |
| 23 | `set.remove` | Set song context menu, Set menu | Remove from Set |
| 24 | `chain.remove` | The same in a chain | Remove from Chain |
| 25 | `set.moveUp` | Set song context menu, Set menu | Move Up |
| 26 | `set.moveDown` | Set song context menu, Set menu | Move Down |
| 27 | `set.between.save` | Between line, unsaved pair | Save Transition |
| 28 | `set.between.notSaved` | VoiceOver, unsaved pair | Not saved. |
| 29 | `set.between.spoken` | VoiceOver, a between line ("Wasted to Ritual") | %1$@ to %2$@ |
| 30 | `set.after.title` | Set page section heading ("After Cops & Robbers") | After %@ |
| 31 | `set.flow.spoken` | VoiceOver, the flow chart | Set flow |
| 32 | `menu.set` | Menu bar menu | Set |
| 33 | `menu.transition` | Menu bar menu | Transition |
| 34 | `command.addNext` | Focus card button, empty-side slot, Song page add row, context menus, Song menu (N) | Add Next… |
| 35 | `command.addBefore` | Empty-side slot, Song page add row, focus card context menu, Song menu (⇧N) | Add Before… |
| 36 | `command.addToSet` | Focus card button, context menus, iPhone Song toolbar, Song menu (a submenu) | Add to Set |
| 37 | `command.editTransition` | Context menus, VoiceOver action, undo name | Edit Transition |
| 38 | `picker.title.after` | Song Picker title ("After Wasted") | After %@ |
| 39 | `picker.title.before` | Song Picker title | Before %@ |
| 40 | `picker.title.addTo` | Song Picker title in add mode ("Add to Friday Late") | Add to %@ |
| 41 | `picker.section.best` | Song Picker section heading | Best Matches |
| 42 | `picker.saved` | Song Picker row, a pair already saved | Saved |
| 43 | `picker.inSet` | VoiceOver, a song already in the set | In this set |
| 44 | `picker.empty.title` | Song Picker, the library has no other songs | No other songs yet |
| 45 | `action.cancel` | Song Picker, dialogs | Cancel |
| 46 | `transition.title` | iPhone transition sheet title | Transition |
| 47 | `transition.section.howItWent` | Transition section heading | How It Went |
| 48 | `transition.section.cues` | Transition section heading | Cue Points |
| 49 | `transition.cue.out` | Cue row ("Out of Wasted") | Out of %@ |
| 50 | `transition.cue.in` | Cue row ("Into Ritual") | Into %@ |
| 51 | `transition.cue.placeholder` | Cue field, empty | 0:00 |
| 52 | `transition.notes.placeholder` | Notes field, empty | Add a note |
| 53 | `transition.fact.tempo` | Facts tile caption | Tempo |
| 54 | `transition.fact.change` | Facts tile, from and to ("6 → 8") | %1$@ → %2$@ |
| 55 | `transition.technique` | Technique row, Transition menu submenu | Technique |
| 56 | `technique.none` | Technique choice | None |
| 57 | `technique.blend` | Technique choice | Blend |
| 58 | `technique.cut` | Technique choice | Cut |
| 59 | `technique.echo` | Technique choice | Echo Out |
| 60 | `technique.filter` | Technique choice | Filter |
| 61 | `technique.loop` | Technique choice | Loop |
| 62 | `technique.drop` | Technique choice | Drop Swap |
| 63 | `technique.acapella` | Technique choice | Acapella |
| 64 | `technique.spinback` | Technique choice | Spinback |
| 65 | `transition.status` | Transition menu submenu | Status |
| 66 | `transition.rating` | Flames control's VoiceOver label, Transition menu submenu | Rating |
| 67 | `rating.none` | Transition menu item (0) | No Rating |
| 68 | `rating.flames` | Transition menu items (1 to 5) | one: %lld Flame / other: %lld Flames |
| 69 | `rating.spoken.none` | VoiceOver, an unrated transition | Not rated |
| 70 | `transition.star` | Star button's VoiceOver label, Transition menu | Star |
| 71 | `transition.unstar` | Transition menu, when starred | Unstar |
| 72 | `transition.delete` | Delete row, the dialog's button, Transition menu (⌘⌫) | Delete Transition |
| 73 | `ideas.count` | Ideas subtitle | one: %lld idea / other: %lld ideas |
| 74 | `ideas.new` | Ideas toolbar button | New Idea |
| 75 | `ideas.empty.title` | Ideas, nothing yet | No ideas yet |
| 76 | `action.delete` | Idea swipe and context menu | Delete |
| 77 | `import.dropZone.title` | Import screen, inside the drop zone | Drop a backup here |
| 78 | `undo.addTransition` | Undo name | Add Transition |
| 79 | `undo.renameSet` | Undo name | Rename Set |
| 80 | `undo.moveSong` | Undo name | Move Song |
| 81 | `undo.deleteIdea` | Undo name | Delete Idea |

Other undo names reuse rows 9, 10, 16, 18, 23, 36, 37, 72 and 74 (New Set, New Chain, Duplicate, Delete Set, Remove from Set, Add to Set, Edit Transition, Delete Transition, New Idea).

### Reused, already approved

"Done" (`action.done`), "Title, artist, key or BPM" (`map.goTo.prompt`), "Library", "Show Song", "Show on Map", "Play Preview", "Open in Apple Music", "Go to Song…", "Open Backup…", "Starhop opens .starhop.json and .segue.json files.", "Key", "Energy", "BPM", "Notes", "Idea", "Heard", "Tested", "Played", "Mashup", "Rated %lld of 5", the relation and tempo chip words.

### Retired

`map.side.nothingBefore`, `map.side.nothingAfter` and `map.side.nothingSaved` leave the map (the add slots replace them). `song.section.emptyBefore` and `song.section.emptyAfter` leave the Song page (the add rows replace them). Remove them from the catalog once nothing uses them.

### Worth Nick's eye

- Row 54 uses an arrow ("6 → 8"). "6 to 8" is the plain alternative.
- Rows 34 and 35 put an ellipsis on buttons that open a picker, as the approved "Open Backup…" does. That includes the focus card's button, where "Add Next" without it would also read fine.
- Rows 49 and 50, "Out of Wasted" and "Into Ritual", carry the song's title so the two cues can't be mixed up.
