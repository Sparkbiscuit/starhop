# Navigation

How you move around Starhop on iPhone, iPad and Mac. It started from Nick's notes of 2026-11-17 (points 4, 5 and 7) and the lead's decisions that night (docs/plans/sprint-2026-11-17.md): the app is dark, Network is Star Map, capture comes first. Usability pass 1 ([usability-1.md](usability-1.md), 2026-11-18) rewrote it after Nick's TestFlight notes: "3 different permutations of the map… controlled by two toggle buttons in one screen", and on iPhone "I have no clue when clicking something leads me to one place versus another". The Star Map itself is [star-map.md](star-map.md). The bar is [art-bar.md](art-bar.md).

## The rules

Every screen follows these. A new screen that can't is a design question, not an exception.

**What a tap does:**
- **A song in a list pushes its Song page.** Always: the Library, its search results, Sets and a set's page. (On iPad and the Mac the Song page is the inspector, and a list row selects and shows it there.)
- **A song on the map moves the map.** A tap on a star selects it; a tap on a card in One Song centres it (it becomes the focus). The selected star's nameplate, and the focus card, carry a **›** that opens the Song page. The **›** means "open this page" everywhere.
- **A transition opens as a sheet,** because it's an editing task: a line, a transition row, Jot. A Song page's Mixes Into and Comes From rows are transitions, so they open as sheets too; their menu's Show Song pushes the other song. So do the other tasks: Find a Path, Paste Notes, Import, Add from Apple Music. On iPad and the Mac a transition opens in the inspector instead.
- **Navigation never opens a sheet,** except Go to Song, which is a search over the map you're on (a sheet on iPhone, a popover elsewhere). It lands as Show in Star Map does: in Keys or Links it selects and centres the star; in One Song it takes the focus.

**What Back does:**
- **The top-leading ‹ only ever pops the stack** (HIG). On a tab's root there is none.
- **No focus-history Back on iPhone.** In One Song the song you came from is always a neighbour card, because you got there by tapping it: one tap back, and you can see it.
- **On iPad and the Mac,** Back and Forward (⌘[ and ⌘]) walk the songs One Song has shown, as a browser's do, in One Song only. Their tooltips name the song: "Back to Wasted", "Forward to Ritual".

**One meaning per glyph:**
- The hop (the Starhop mark's glyph) means the Star Map, and nothing else: the tab, the sidebar row, the app. It never appears on a button that changes the view.
- The pencil is Jot a Transition, and only that, on every device.
- The magnifier is Go to Song on the map, and search elsewhere.

## The model

Places, and two actions that are the same in every place.

- **Places:** Star Map, Library (with Ideas), Add Songs, Sets.
- **Actions:** Jot (the pencil) and Search (Go to Song on the map, the Library's search field).

**The Star Map is one map you can look at three ways, far to near.** One segmented control, always visible, with text labels: Photos' Years, Months, Days is the precedent.

| View | What it shows |
|---|---|
| **Keys** | every song, placed by key around the wheel (the sky's Wheel) |
| **Links** | every song, placed near what it mixes with (the sky's Constellations) |
| **One Song** | the selected song with what comes before and after, four steps each way (the tree) |

- In Keys or Links, the selected star is the song One Song opens on; with nothing selected, it opens on the last focus.
- Keys the first time; then each window remembers its view (`@SceneStorage`). Until a window picks one, it opens on Links while no song has a key yet.
- From Keys or Links to One Song: the sky grows past you around the star (0.35s) as the tree settles in from 0.94, its lines drawing on. Back out: the reverse. Reduce Motion: a 0.2s crossfade. Keys to Links (and back) morphs the stars ([star-map.md](star-map.md)).
- A double tap on a star, or Return, opens One Song on it too; so does the star's menu, "Show in One Song".

## Show in Star Map

Song ▸ Show in Star Map (⌘L), the Song page's tile, a row's swipe and menu, and the import and Paste Notes sheets' gold button:
1. The Star Map comes forward (its tab, or its sidebar row).
2. It stays in Keys or Links, whichever the window was in. From One Song it goes to Links.
3. The star is selected, its nameplate up, and the camera centres on it. A star the sky hasn't placed yet is selected as soon as it's placed (`NetworkModel.showStar`).
4. If Show Unlinked Songs is off and the song is unlinked, it turns on.

From there One Song is one tap, and you can see why. There's no Show in Tree: One Song is that.

## The view control

**iPhone:** bottom centre, in glass, 12pt above the tab bar (or the player), in all three views.
**iPad and the Mac:** the toolbar's principal place, centred.

A `Picker(.segmented)` labelled "View" for VoiceOver, with the segments "Keys", "Links" and "One Song"; its identifier is `starMap.view`. Its words stop growing at xxxLarge, so the three always fit across an iPhone.

## Which control does what

| Control | Where | What |
|---|---|---|
| View control | iPhone bottom centre; iPad and Mac toolbar, centre | Keys, Links, One Song |
| More (⋯) | Trailing (iPhone, after Go to Song; iPad and Mac, the place's button) | Find a Path first, then a divider; in Keys and Links: Show Unlinked Songs, Fit Map, Tidy Up (Links, with stars placed by hand); in One Song: Before and After, Before, After, and Fit Map |
| Back, Forward | iPad and Mac, leading, One Song only | The songs One Song has shown |
| Go to Song | Magnifier, trailing | Search the map; lands as Show in Star Map does |
| Pencil | iPhone leading; iPad and Mac trailing group | Jot a Transition |
| Inspector | iPad and Mac, trailing-most | The selected song or transition |
| Nameplate | Over the selected star | › opens the Song page; Path From Here opens Find a Path from it |

Gone in usability pass 1: the star button (sky ⇄ tree), the floating two-glyph arrangement capsule, the iPad and Mac title menu ("Star Map ⌄"), the iPhone's song capsule as the title, and the Go menu's Show Tree and Show Star Map.

## iPad and Mac

### The toolbar

```
[sidebar] [‹ ›]  Title          [ Keys | Links | One Song ]          [⋯]  [✎] [⌕] [Inspector]
                 subtitle
```

- **[‹ ›]** only in One Song. Elsewhere the title starts right after the sidebar toggle.
- **Title** with a subtitle under it: in Keys and Links, "Star Map" and "23 songs, 14 transitions"; in One Song, the song's title and artists. Shown only where they fit whole (`MapToolbarRoom`).
- **The view control** in the principal place.
- **[⋯] More**, the place's own button, as Sets has New Set and the Library its sort and filter. On iPhone and iPad the Library's More holds Sort (a submenu showing the key it sorts by), then Back Up Library and Tempo Range, which have no Settings screen there. The Mac's is Sort, with Back Up Library in File and Tempo Range in Settings.
- **[✎] [⌕] [Inspector]**, the same glass group in every place.

### The sidebar

Music's shape: places, then your sets listed by name. Places: Star Map, Library, Ideas, Add Songs (`plus.circle`); their glyphs take the accent colour (gold), as the macOS HIG says. Then Sets: All Sets, then each set and chain by name, most recently edited first.

### Drag and drop

- **Files onto the window** import, with the dashed drop target over the content.
- **Songs from the Library onto a set.** A Library row picks up (on the Mac, a row in the selection carries the whole selection). Over a set in the sidebar the row lights, surface3 with a gold edge, and the songs go on the end. On a set's page they go where they're let go. One undo takes them out.
- A song travels as its own link (starhop://song?id=…), so dropped in Notes or Messages it opens the song. It's text, not a file, so it never wakes the import target.

### Menus (Mac, and iPad with a keyboard)

| Menu | Items |
|---|---|
| File | Jot a Transition ⌘N; Add from Apple Music…; Paste Notes… ⇧⌘V; Import a File… ⌘O; Import from djay… (Mac); New Window ⌥⌘N; New Set ⇧⌘N; New Chain ⌥⇧⌘N; Back Up Library |
| View | the places, ⌘1 to ⌘5; Show or Hide Inspector ⌥⌘I; Zoom In ⌘+, Zoom Out ⌘−, Fit Map ⌘0; Booth ⇧⌘B; Keys ⌥⌘1, Links ⌥⌘2, One Song ⌥⌘3 (checked); Show Unlinked Songs (checked); Tidy Up |
| Go | Back ⌘[, Forward ⌘] (One Song only); Go to Song… ⌘K |
| Song | Play Preview Space; Show in Star Map ⌘L; Find a Path… ⌥⌘P; Open in Apple Music; Add Next… N; Add Before… ⇧N; Add to Set ▸ |

- **⌘↓ and ⌘↑** stay as extra shortcuts on the view control, so the muscle memory still works: ⌘↓ is One Song on the selected star, ⌘↑ goes back to the last sky view (Keys or Links). A menu item holds one shortcut, so they're on the map itself.
- Return on a selected star opens One Song on it; Esc clears the selection.

## iPhone

### Tabs

**Star Map, Library, Sets.** Ideas and Add Songs are rows at the top of the Library.

### The Star Map toolbar

```
[✎]                 Star Map                 [⌕  ⋯]

                 ( Keys | Links | One Song )
[          Star Map        Library        Sets          ]
```

- **Leading:** the pencil, Jot only.
- **Principal:** the plain title "Star Map".
- **Trailing:** the magnifier for Go to Song, then More (Find a Path first).
- **No Back** on the map's root, in any view.
- **The view control** floats bottom centre in glass, above the tab bar.

### Jot, everywhere

The pencil is the top leading item in every tab, so the thumb learns one place. Sets keeps New Set (`plus`) trailing.

### Capture outside the app

- A Home Screen quick action, "Jot a Transition".
- An App Intent "Jot a Transition", which gives the Action button, Control Center, Siri and Shortcuts.
- The widget extension (`Widgets/`): a Jot control for Control Center, the Lock Screen and the Action button, and a Lock Screen widget that opens `starhop://jot`. Songs and transitions are in Spotlight (`SpotlightIndexer`); a result opens the song's page or the transition. All of them land where a tap in the app would.

## Dark

- The whole app is dark, always: `.preferredColorScheme(.dark)` on every scene's root, and the Mac's windows `.darkAqua`.
- Every place sits on `nightNavy`, so moving between places never flashes another dark.
- Increase Contrast still applies.

## Empty and first launch

- **No library:** the Star Map shows the empty state: the mark, "Your transitions, mapped.", Jot a Transition as the one gold fill, then the other ways in.
- **Songs, no transitions:** the sky shows every song, faint as unlinked stars are.

## What the gate checks

The usability pass's gate ([usability-1.md](usability-1.md), The gate): a person who has never seen Starhop can answer, from the screen alone, which view am I in, where will this tap take me, what does Back do, how do I add songs, and where are my new songs.
