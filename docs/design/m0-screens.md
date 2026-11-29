# Starhop M0 screens

The one spec the M0 screens are built from. Notes marked M1 say where later work slots in.

Quiet system chrome around one owned thing, the map. Liquid Glass on controls only. Colour comes only from artwork, key colours and gold.

## Calls for Nick

1. **iPhone has two tabs in M0: Map and Library.** Sets and Booth arrive with M1.
2. **The map is always night,** in light mode too. Library and Song follow the system. While the Map shows, the whole window is night, sidebar and inspector included (decided 2026-11-16).
3. **On iPhone the map runs top to bottom:** before above, focus in the middle, after below. Wider screens run left to right.
4. **No "Nothing playing" bar.** The player shows only while a preview is loaded.
5. **Import is an action in M0** (toolbar, ⌘O, drop, Open In), not a sidebar row.
6. **The Mac's accent is `macAccent`, gold in shadow** (2026-11-29; was "Gold isn't the Mac's accent colour"). `starGold` would draw selected rows white on gold at 1.8:1. Leaving the Mac without an accent didn't keep the user's colour, though: on macOS's default Multicolor setting it drew the system's blue. That was the one blue in a navy-and-gold app, which is what Nick's N9 rules out. `macAccent` is #A36701 (oklch 56% .12 70), and white text on it is 4.7:1. With Increase Contrast it's #865400 (6.4:1). A user who has picked an accent of their own still gets theirs, as macOS intends. The mock is [desk/2026-11-29-mac-accent.png](desk/2026-11-29-mac-accent.png), set against the system blue, a deeper gold (it went mustard) and an amber (it drifts toward Needs a Trick's orange).

## Tokens

Asset-catalog colour sets (Any, Dark, High Contrast), sRGB, converted from design.md's oklch.

| Token | Dark | Light | Use |
|---|---|---|---|
| `nightNavy` | #060911, oklch(14% .02 265) | #F5F7FB | window, lists, map (dark value always) |
| `surface1` | #0E1420 | #FFFFFF | node cards, stat strip, grouped rows |
| `surface2` | #171E2C | #E9EDF4 | focus card, chips |
| `surface3` | #232B3C | #DCE1EA | hover, selected row |
| `hairline` | white 10% (HC 30%) | black 10% (HC 30%) | 1pt strokes |
| `ink2` | #A5ABB8 | #515866 | secondary text |
| `ink3` | #6F7581 | #808693 | placeholder glyphs, disabled; never the only carrier of a fact |
| `starGold` | #F7B83D, oklch(82% .15 80) | #F7B83D | fills, playing ring, progress, flames |
| `goldText` | #F7B83D | #8D5E04 | gold text and glyphs |
| `goldInk` | #261704 | #261704 | labels on gold |
| `macAccent` | #A36701 (HC #865400) | #A36701 (HC #865400) | the Mac's global accent only (call 6); never on iOS, never drawn by us |
| `bandGood` | #61DA92 | #03703F | Should work |
| `bandTrick` | #FF9044 | #A44C04 | Needs a trick (hue 52, clear of gold's 80) |
| `bandHard` | #D68D98 | #9B4153 | Hard |

Primary text is `.primary`. Secondary text is `ink2`, because the system's light secondary is 3.4:1 on white.

**Contrast, measured** (worst case across the surfaces each colour sits on):

| Pair | Ratio |
|---|---|
| starGold on nightNavy / surface1 / surface2 / surface3 | 11.3 / 10.4 / 9.4 / 8.0 |
| goldInk on starGold | 9.8 (white on gold is 1.8, never use it) |
| goldText light on white / #F5F7FB / #E9EDF4 | 5.6 / 5.2 / 4.8 |
| ink2, dark / light | 6.2 / 6.1 |
| bands, dark / light | 6.5 / 5.0 |
| key text on its own badge fill, dark / light | 5.1 / 5.1 |

**Key colours.** `KeyPalette.color(_ key:, scheme:)`, hue from the web's `camelotHue`. Dark is the web's `keyColor`: A oklch(74% .15 h), B oklch(85% .115 h). Light text: A oklch(46% .14 h), B oklch(50% .12 h). Badge fill is the dark colour at 16% (14% in light), stroke at 35% (70% in High Contrast).

| n | Dark A | Dark B | Light A | Light B |
|---|---|---|---|---|
| 1 | #0BC7A6 | #71E6C9 | #026755 | #007460 |
| 2 | #68C36D | #9DE29F | #0A6B1D | #2F7434 |
| 3 | #A8B532 | #CBD77D | #575E02 | #626A01 |
| 4 | #D6A20A | #F0C871 | #705302 | #7E5E01 |
| 5 | #F28E42 | #FEBE92 | #874300 | #964D09 |
| 6 | #FB817A | #FFBAB3 | #972E2D | #9C433F |
| 7 | #F37FB0 | #FFB5D1 | #902E5C | #964267 |
| 8 | #DA87DE | #F4B4F7 | #7D3682 | #854888 |
| 9 | #B296FF | #D1C4FE | #5F439C | #6953A0 |
| 10 | #81A8FF | #B6CEFF | #3152A5 | #4160A7 |
| 11 | #22B8FB | #95D7FF | #015F86 | #006C97 |
| 12 | #0DC1D0 | #61E3F1 | #02646D | #01717A |

The 48 go in `KeyPalette.swift` as a literal table, with a test that each is 4.5:1 or better on its fill.

**Type.** System text styles everywhere except map cards, which use fixed sizes and scale with zoom. Numbers use `.monospacedDigit()`; key codes use `.monospaced()` semibold.

**Shape.** 4pt grid. Margins 16 on iPhone, 20 on iPad and Mac. Continuous corners: badge 6, node card 16, focus card 24, artwork concentric with its card (`ConcentricRectangle`), or 18% of its size in rows.

**Motion.** One `Motion` enum:
- `refocus`: `.spring(duration: 0.5, bounce: 0.12)`
- `drawOn`: `.easeOut(duration: 0.35)`, 50ms later per step
- `wash`: `.easeInOut(duration: 0.6)`
- `press`: `.snappy(duration: 0.2)`, scale 0.97
- `standard`: `.smooth(duration: 0.25)`

With Reduce Motion, every one is a 0.2s fade.

**Symbols.**

| Use | Symbol |
|---|---|
| Map / Library | `point.3.connected.trianglepath.dotted` / `music.note.list` |
| Open Backup… | `square.and.arrow.down` |
| Go to Song / Sort / Inspector | `magnifyingglass` / `arrow.up.arrow.down` / `sidebar.trailing` |
| Fit Map | `scope` |
| More | `ellipsis` |
| Preview | `play.fill` / `pause.fill`, `.contentTransition(.symbolEffect(.replace))` |
| Apple Music | `arrow.up.forward.app` |
| Playing | `waveform`, `.symbolEffect(.variableColor.iterative)`, the app's only loop |
| Rating / idea / heard / mashup | `flame.fill` / `lightbulb` / `ear` / `arrow.triangle.merge` |

## Shell

`RootView` picks `CompactRoot` or `RegularRoot` by `horizontalSizeClass`. One `@Observable @MainActor AppModel` holds section, focus, focus history, selection and sort, so resizing loses nothing. `AppSection` (`.map`, `.library`) drives the tabs and the sidebar; M1 adds `.sets`, `.booth`, `.ideas`, `.importSources`.

| | iPhone | iPad | Mac |
|---|---|---|---|
| Root | `TabView` of `Tab`s, each a `NavigationStack`; `.tabBarMinimizeBehavior(.onScrollDown)` | `NavigationSplitView` (sidebar, detail), `.balanced` | same; window 1280×800, min 900×600; `.windowToolbarStyle(.unified)` |
| Sidebar | none | `List(selection:)`: Map, Library (`.badge(count)`) | same, 200 to 240 wide |
| Song | pushed, `navigationDestination(for: SongID.self)` | `.inspector`, width 320 / 360 / 440; never open at launch | same |
| Player | `.tabViewBottomAccessory(isEnabled:)` | glass capsule in the detail's bottom `safeAreaInset`, max 480, centred | same |

Tint: `.tint(.starGold)` at the root on iOS and iPadOS. On the Mac the global accent is `macAccent` (call 6). In `project.yml`, `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME[sdk=macosx*]` changes from "" to `MacAccent`, and the comment says why. macOS draws it wherever the system uses the accent: sidebar and list selection, toggles, checkboxes, focus rings, menu highlights, the system's default buttons and the text selection tint. Gold goes only on our own controls, which keep `starGold` and `goldText`; StoreKit's subscribe button keeps its `.tint(.starGold)`. `Table` selection uses `surface3`.

**The Mac pass checks** with the accent set to Multicolor, on the sidebar's selected row, Settings' toggles, the Plans sheet (Try It Free stays `starGold` with `goldInk` words), a menu's highlighted item, Booth's window and the search field's focus ring. Then it checks again with Increase Contrast. If a selected row anywhere draws `ink1` instead of white on `macAccent`, or a control we tint ourselves turns amber, that's a bug, not the accent.

Each Mac window keeps its own focus.

## Components

```swift
KeyBadge(_ key: MusicalKey?, size: .small | .regular | .large)
BPMText(_ bpm: Double?, style: .compact | .prominent)
EnergyMeter(_ value: Int?)              // 10 rising bars
ArtworkView(template: String?, size: CGFloat, key: MusicalKey?)
PreviewButton(song: Song, style: .artwork | .overlay | .prominent)
SongRow(song: Song)
TransitionRow(transition: Transition, other: Song, direction: .into | .from)
RelationChips(from: Song, to: Song, proven: Bool)
Flames(_ rating: Int)
SongCard(song: Song, role: .focus(layout: .hero | .compact) | .node(step: Int, side: Side))
MapEdge: Shape
StarField(seed: UInt64, size: CGSize)
MapLayout.compute(tree:axis:metrics:) -> (cards, edges, bounds)  // pure, tested
MapCanvas(focusID: SongID)
NowPlayingBar(style: .accessory | .capsule)
ImportSheet(state: ImportState), DropOverlay(), StatStrip(song: Song), StarhopMark(animated: Bool)
DisplayTitle.split(_ song: Song) -> (title: String, artists: String)
@Observable @MainActor final class PreviewPlayer
```

- **KeyBadge.** Heights 18 / 22 / 30, min widths 30 / 38 / 52 (`@ScaledMetric`), so columns line up. Key colour text on its fill. No key: "?" in `ink2`, no fill, spoken "Key unknown".
- **ArtworkView.** Fills the `{w}x{h}` template at size × display scale, rounded up to the next 100px, through a `URLCache`-backed loader, not bare `AsyncImage`. Placeholder: a key-colour gradient with `music.note`, then a 0.2s fade.
- **PreviewButton.** legal.md wants play one tap from any artwork, so the art is the button:
  - `.artwork`: the art in rows and node cards, with a 20pt scrim circle and a 10pt glyph at bottom trailing. Always shown on touch; on hover or while playing with a pointer. 44pt hit area.
  - `.overlay`: a 44pt `.glass` circle on the focus art.
  - `.prominent`: `.glassProminent`, tint `starGold`, label `goldInk`, "Preview" or "Pause".
  - Spinner after 150ms of loading. No preview URL: disabled. Playing: gold fill, `goldInk` glyph.
- **DisplayTitle.** Cards and rows move "(feat. X)" and "(with X)" to the artist line: "Wasted" by "Tiësto, Matthew Koma". Display only, tested. The Song page header keeps the stored title.
- **RelationChips.** The Camelot port's label ("Same key", "+1", "Relative", "Clash") and tempo ("+2.7%", "×2") in `.caption2.monospaced()` capsules, with U+2212 for minus. A key or tempo score of 0.85 and up is `bandGood`, 0.55 and up `bandTrick`, lower `bandHard`. A proven pair (rated, tested or played) goes neutral: `ink2` on `surface2`.
- **TransitionRow.** Art 44 (previews), title and artist, the other song's KeyBadge(.small) and BPM, RelationChips, then Flames at the trailing edge. An idea shows `lightbulb` and "Idea", heard shows `ear`, a mashup `arrow.triangle.merge`.

## Map

`MapLayout` ports `layoutSide` with an axis: it computes step and breadth, then maps them to x and y. The axis is vertical when the canvas is under 600pt wide; otherwise horizontal. The tree comes from the ported `buildTree`: two steps in M0, a parameter M1 raises to four.

| | Axis | Focus card | Node card | Step gap | Sibling gap | Limits at step 1, 2 |
|---|---|---|---|---|---|---|
| iPhone portrait | vertical | compact, 338×148 | 176×72, art 56 | 40 | 12 | 3, 2 |
| iPhone landscape | horizontal | compact, 338×148 | 208×56, art 40 | 56 | 10 | 3, 2 |
| iPad | horizontal | hero, 256 wide, art 240 | 240×64, art 48 | 64 | 12 | 6, 3 |
| Mac | horizontal | hero, 240 wide, art 224 | 224×56, art 40 | 72 | 10 | 6, 3 |

Siblings sort by rating, then status (played, tested, heard, idea), then title. Extra ones become a "3 more" capsule that expands in place, in its own lane under its row.

- **Focus card.** `surface2`, radius 24, padding 8, hairline, shadow black 50% radius 30 y 16.
  - Hero: art on top with PreviewButton(.overlay) at bottom trailing; title 17 semibold (two lines), artists 14 `ink2` on one line, scaled down to fit (Nick, 2026-11-16: "It's cleaner"; the iPad does this, the Mac still wraps and should follow); then KeyBadge(.large), BPMText(.prominent) and EnergyMeter in one row.
  - Compact: art 132 at the leading edge, the same text beside it.
  - Tap opens Song on iPhone and the inspector on iPad and Mac.
  - M1's action row ("Add next", "Set") goes below the stats; the card grows 40pt and nothing else moves.
- **Node card.** `surface1`, radius 16, padding 6, with a 3pt key-colour rail on the side facing the focus. Art (previews), title 15 semibold on one line, artists 12 `ink2`, KeyBadge(.small) and BPM (a third line when vertical, trailing when horizontal). Step 2 cards sit at 85% opacity. Tap refocuses. Context menu: Play Preview, Show Song, Open in Apple Music.
- **Empty side.** Plain `ink2` text in the slot, no outline. A dashed box promises a button; adding is M1.
- **Connectors.** One `MapEdge` per transition, under the cards (under 40, so Shapes, which animate trim).
  - A cubic curve between facing edge centres, control offset max(40, half the gap) along the axis.
  - `LinearGradient` stroke from the from-song's key colour to the to-song's, at 90%, round caps. No key: `ink2`.
  - Width 1.5 + 0.6 × rating.
  - Idea or heard: dash [6, 6]. Mashup: dots (dash [0.01, 6]). Tested or played: solid.
  - A 3pt dot in the arriving song's key colour ends each line.
  - Pointer hover thickens the line 1pt and shows a glass pill at its middle with Flames and RelationChips. Lines become touch targets in M1 (the Transition inspector).
- **Canvas.**
  - `ScrollView([.horizontal, .vertical])`, indicators hidden, with `ScrollPosition`. Content is the layout bounds × zoom plus half a viewport of padding all round, so the focus can always centre.
  - Zoom 0.6 to 1.6: a simultaneous `MagnifyGesture` anchored at the fingers, ⌘+ and ⌘−. A pinch uses `.scaleEffect`; when it ends, the zoom goes into the layout metrics so type stays sharp.
  - Fit (toolbar, ⌘0, double tap on the sky, launch): the whole tree if that needs zoom 0.8 or more, capped at 1.0; otherwise the focus plus step 1. Fit never goes below 0.8, so on a busy song the outer cards run off the edge. An overflowing horizontal tree puts the focus at 42% of the width, so "after" gets the room; when the focus and step 1 fit only by eating into the 20pt margins (the Mac beside the inspector), they're centred instead, so both neighbours show whole.
- **Layers,** back to front: `nightNavy`; the focus artwork (a 60px copy, blur 90, 18% on iPhone and 24% on iPad and Mac, its brightness capped so a light cover lands no lighter than `surface2`; off with Reduce Transparency); `StarField` (one star per 4,000pt², radius 0.5 to 1.2, white 10 to 35%, seeded, static, scrolling with the map); edges; cards.
- **Toolbar** (system glass, `.toolbarColorScheme(.dark)` over the canvas).
  - iPhone: principal is the focus picker, a capsule with art 22, the title and `chevron.down`, which opens Go to Song. Leading: `chevron.backward` once there's history. Trailing: an `ellipsis` Menu with a "Show" Picker (Before and After, Before, After) and Fit Map.
  - iPad and Mac: back and forward, title (song) and subtitle (artists), then Show, Fit Map, Go to Song, Open Backup… and the inspector toggle.
- **Go to Song** (⌘K): a sheet on iPhone with `.searchable` focused and a "Recent" section; a 360×440 popover elsewhere. Titles rank above artists: the exact title, then titles that start with the query, then a word start, then anywhere, then artists. The first result is highlighted in `surface3`, Up and Down move the highlight, and Return picks it.
- **First focus:** the last one used, else the start of the longest chain.

**What makes it magical,** and nothing else:

1. **The hop.** Refocus runs inside `withAnimation(Motion.refocus)`. A card's identity is its song ID where the song first appears (focus, after, before; step 1 then 2); repeats use their tree path. The tapped card and its art grow into the focus card (`matchedGeometryEffect` on "card-" and "art-" plus the ID) while the old focus shrinks into its slot one step back. Cards that stay glide, leavers fade and scale to 0.96, new ones fade in. The camera moves in the same transaction.
2. **Lines trace the hop.** Once the cards land, new lines draw on with `trim` (`Motion.drawOn`), step 1 then step 2.
3. **The sky takes the song's colour.** The artwork wash crossfades (`Motion.wash`).
4. **The playing card** gets a 2pt gold ring and a `waveform` badge.

No particles, parallax, twinkle, glows or idle motion.

## Library

- **iPhone.** `List`, `.plain`, `.scrollContentBackground(.hidden)` over `nightNavy`. Large title "Library", `.navigationSubtitle("32 songs")`. Toolbar: a sort `Menu` (Date Added, Title, Artist, BPM, Key, Links, and the order; kept in `@AppStorage`), then Open Backup… (its icon).
- **SongRow.** Art 48 (PreviewButton(.artwork)), title `.body`, artists `.subheadline` `ink2`, then KeyBadge(.regular) and BPMText in fixed columns (40 and 48 wide, right-aligned). Min height 60. Tap pushes Song. Context menu and leading swipe: Show on Map. At accessibility sizes the badges drop under the artist (`ViewThatFits`).
- **iPad and Mac.** `Table(selection:sortOrder:)`, `.alternatingRowBackgrounds(.disabled)`. Columns: Title (art 32 on iPad, 24 on Mac, with artists beneath; on iPad up to 400pt, scaled), BPM, Key, Energy (takes the rest on iPad), Links (total, `.help("2 in, 1 out")`), Added ("Nov 15"). Rows 52pt on iPad, 40 on Mac. Selection opens the inspector. `contextMenu(forSelectionType:menu:primaryAction:)`: double click or Return shows the song on the map.
- **Sorting.** Keys sort 1A, 1B, 2A, so neighbours sit together. Missing values go last.
- **Search.** `.searchable(prompt:)` with `.searchFocused` (⌘F). It matches title and artist, ignoring accents. A query that parses as a key ("8A", "Am") filters to that key; a number, to BPM within 3.

## Song

One `SongDetail(id:layout:)`: `.page` pushed on iPhone, `.inspector` on iPad and Mac. A `List`, `.insetGrouped`, background hidden.

1. **Header,** no row background. Page: art 220 centred, title `.title2.bold()`, artist `.body` `ink2`, album and year `.footnote` `ink2`. Inspector: art 96 at the leading edge, title `.title3.weight(.semibold)` beside it.
2. **Actions,** equal widths: PreviewButton(.prominent), "Show on Map" (`.glass`), "Apple Music" (`.glass`, `arrow.up.forward.app`).
3. **StatStrip.** One `surface1` tile, four columns with hairline dividers: Key (KeyBadge(.large) over "D major"), BPM, Energy (number and meter), Length (m:ss). Each value has its source beneath in `.caption2` `ink2`; Length's is "Apple Music" only when the song's `durationSource` records Apple's catalog, and "From your backup" for any other length. 2×2 at accessibility sizes.
4. **"Mixes Into"** and **"Comes From"**, each with its count, as TransitionRows, highest rated first. Tap opens that song (push on iPhone, select elsewhere).
5. **Notes,** read-only, only when there are some.

The inline title appears once the header scrolls away.

## Preview playback

`PreviewPlayer` owns one `AVPlayer`. States: idle, loading, playing, paused, failed, each with a song ID, plus progress. Starting a song stops the last one; nothing autoplays or is cached. Audio session `.playback`; pause on interruptions and route changes. On a failed load it refetches once (preview URLs rotate), then fails.

`NowPlayingBar`: art 32, title `.subheadline.weight(.semibold)`, artists `.caption`, play/pause (44pt), the Apple Music link, and a 2pt gold progress line along the bottom. The accessory's inline form (tab bar minimized) shows art and play/pause. Tapping the bar opens the song. If `tabViewBottomAccessory(isEnabled:)` can't hide it on the installed OS, iPhone uses the capsule in a `safeAreaInset` above the tab bar.

## Import

Three ways in, one `ImportModel`. Importing a file twice merges and never duplicates.
1. **Open Backup…** (toolbar, empty state, File ⌘O): `fileImporter(allowedContentTypes: [.json])`.
2. **Drop** anywhere in the window: `.dropDestination(for: URL.self)`.
3. **Open In** from Files or AirDrop: `public.json` declared in `CFBundleDocumentTypes` with rank Alternate, handled in `.onOpenURL`.

Read inside security-scoped access, check the `app` key, import off the main actor.

- **DropOverlay.** A `nightNavy` scrim at 70% in both appearances, over the bars and sidebar too, and a rounded rect (radius 24, inset 16) round the content with a 2pt dashed gold stroke [8, 6]; `square.and.arrow.down` at 40pt and "Drop to open" sit on a small panel of their own.
- **ImportSheet.** A detent fitted to its content on iPhone, a 440pt form sheet as tall as its content on iPad, 440×340 on Mac.
  - Reading: a `ProgressView` and "Opening backup…".
  - Done: the headline and file name, then three tiles with `.title.monospacedDigit()` numbers over "songs", "transitions" and "ideas". Below, `.footnote` facts (songs with BPM and key, songs already here, transitions skipped for a missing song). Buttons: "Show Map" (gold, `.defaultAction`) and "Done" (`.cancelAction`).
  - Failed: the same sheet with `exclamationmark.triangle`, the message and "Choose Another File…". No alerts.
- **"Show Map"** focuses the start of the longest chain, fits, and draws the lines on.

## States and copy

Every string goes in `Localizable.xcstrings`. Nick approved M0's 146 strings on 2026-11-16 (docs/copy/m0-copy-pass.md): they're listed in `Tools/strings/approved.txt`, state `translated`. Anything newer is a draft, comment starting `DRAFT:`, state `needs_review`, until he approves it (marked DRAFT below). Empty and error states use `ContentUnavailableView`. Loading shows a `ProgressView` only after 300ms; no skeletons.

| Where | Copy |
|---|---|
| Map, no library | `StarhopMark` (the hop line draws on once). "Your transitions, mapped." / "Open a Starhop or Segue backup to start." / "Open Backup…" |
| Library, no library | "No songs yet" / "Open a Starhop or Segue backup to bring yours in." / "Open Backup…" |
| iPad and Mac, under the ways in | Add Songs' drop line, the tray glyph and "Or drop a file anywhere in this window." (`importHome.dropAnywhere`; "Or drop the file here." retired at the group C gate, 2026-11-29) |
| Library won't open | "Your library didn't open" / "Try Again" |
| Search, no results | `ContentUnavailableView.search(text:)` |
| Map, library but no transitions | The focus card alone. Both sides: "Nothing saved yet" |
| Map side or Song section, empty | "Nothing before this yet" / "Nothing after this yet" |
| Stat sources | "Estimate" / "From your backup" / "Apple Music" (under Length, only when its source is recorded as Apple's) |
| Stat strip, no length (VoiceOver) | "Length unknown" (DRAFT) |
| No preview | "No Preview" (button disabled) |
| Preview failed | "Preview didn't load." / "Try Again" |
| Offline | "You're offline." |
| Import, reading | "Opening backup…" |
| Import, done | "Backup opened" / "32 songs" / "14 transitions" / "7 ideas" (catalog plurals) / "32 songs with BPM and key." / "4 songs already in your library." / "Show Map" / "Done" |
| Import, nothing new | "Already in your library" / "Nothing new in this backup." |
| Import, partial | "1 transition skipped for a missing song." / "2 transitions skipped for missing songs." |
| Not a backup | "That's not a Starhop backup" / "Starhop opens .starhop.json and .segue.json files." |
| Newer version | "This backup's from a newer Starhop" / "Update Starhop, then try again." |
| Unreadable | "Couldn't open that file" / "Choose Another File…" |
| Prompts | "Title, artist, key or BPM" (the Library's search and Go to Song's) |

## Keyboard and menus (Mac, and iPad with a keyboard)

| Menu | Commands |
|---|---|
| File | Open Backup… ⌘O |
| Edit | Find… ⌘F |
| View | Map ⌘1, Library ⌘2, Zoom In ⌘+, Zoom Out ⌘−, Fit Map ⌘0, Show Inspector ⌥⌘I |
| Go | Back ⌘[, Forward ⌘], Go to Song… ⌘K |
| Song | Play/Pause Preview (Space), Show on Map ⌘L, Open in Apple Music |

- ⌘F focuses the Library search; on the Map it opens Go to Song.
- Space is the Song menu's shortcut, disabled while a text field has focus, so search still takes spaces. No global key monitor.
- On the map, arrow keys move a 2pt gold ring between cards by position, Return makes the ringed card the focus, and Space previews it.

## Haptics and accessibility

- **Haptics.** `.sensoryFeedback(.selection, trigger: focusID)` on refocus; `.success` or `.error` when an import ends. Nothing on play.
- **VoiceOver.** "10B, D major" with sharps and flats as words, "112 BPM", "Energy 6 of 10", "Rated 3 of 5", "Key unknown".
- **Map.** The canvas is `.accessibilityElement(children: .contain)`, labelled "Map around Wasted", read in play order from before step 2 to after step 2. Edges are hidden and their facts join the card: "Ritual, Tiësto. 2B, F sharp major. 115 BPM. After Wasted. Idea. Clash, up 2.7 percent." The default action refocuses; named actions are Play Preview and Show Song.
- **Dynamic Type** to AX5 everywhere but map cards; at accessibility sizes the map opens at zoom 1.25.
- **Colour** never works alone: every cue has text or a shape.
- **Increase Contrast:** hairlines 30%, badge strokes 70%, edges 2pt and opaque.
- **Reduce Motion:** refocus is the same crossfade as a far jump (the old tree out, the new one in, overlapping by 60ms, without the jump's first dim), no trace, the camera jumps, `waveform` holds still.
- **Targets** are 44pt on touch.

## HIG pitfalls
1. Glass on cards, rows or the stat strip. Glass is for controls over content; neighbours share a `GlassEffectContainer`; never glass on glass.
2. White on gold. Every gold fill carries `goldInk`.
3. Placeholder tabs, or dashed outlines on things that aren't buttons.
4. Custom bars, search fields or modals, or paint behind system bars.
5. `.inspector` on iPhone, large titles on Mac, `LazyVStack` for the Library.
6. The map's pan eating the edge swipe back.
7. A preview with no Apple Music link beside it, or any cached audio (legal.md).

## Build order
1. Tokens (colour sets, `KeyPalette` and its contrast test, `Motion`) and the small components, each previewed in both appearances.
2. `AppModel`, both roots, the empty states.
3. Import, all three ways in. From here Nick's file is the test data.
4. Library, then `PreviewPlayer` and NowPlayingBar, then Song.
5. Map, static: `MapLayout` with tests, cards, edges, canvas, fit and zoom.
6. Map, moving: the hop, the trace, the wash, the playing ring, then Reduce Motion.
7. Menus, keyboard, VoiceOver, AX5, Increase Contrast.

## What the gate checks
One screenshot per screen per device, dark unless noted, with Nick's library loaded.

- **Everywhere.** No system blue, white on gold or glass on content. Badges and BPM line up in columns. Nothing clipped or cut mid-word; artwork sharp. In light mode Library and Song are light, and the map is still night.
- **First launch.** The mark, three strings, one gold button. Two tabs or two sidebar rows. No player.
- **Map.**
  - "Wasted" in focus, "brand new chanel$" before, Ritual then "Saving Up" after; "(feat. Matthew Koma)" on the artist line.
  - iPhone: top to bottom, the whole tree on screen at zoom 1. iPad and Mac: left to right, the focus card clearly the largest thing.
  - Lines run key colour to key colour and end on a dot; the idea line is dashed; rated lines are heavier; step 2 is fainter.
  - A recording of one refocus on iPhone: the art grows out of the tapped card, no snap, no hitch.
- **Library.** 32 songs with art, key and BPM. Shots sorted by key (1A first), searched ("tiesto") and with no results.
- **Song.** Header, three actions, the strip with sources, both sections with chips and flames; in the inspector on iPad and Mac.
- **Playing.** The bar with pause, the Apple Music link and a part-filled gold line; a gold ring on the playing card. A second preview stops the first.
- **Import.** The done sheet reading 32, 14 and 7; the same file again; a wrong file; the drop overlay on iPad and Mac.
- **Keyboard (Mac).** A space typed into search stays a space; Space on a selected row plays; ⌘O, ⌘F, ⌘K, ⌘0 and the arrow keys work.
- **Accessibility.** Library and Song at AX5; the map with Increase Contrast; a VoiceOver pass across the map in play order.
