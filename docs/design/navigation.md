# Navigation

How you move around Starhop on iPhone, iPad and Mac, from Nick's notes of 2026-11-17 (points 4, 5 and 7): the iPhone's star switch is the kind of touch he loves and the iPad and Mac's text segmented control is generic; the sidebar is bare and the toolbar is full of toggles that needn't be toggles; "Map" means the network to him; light and dark clash. It builds on the lead's decisions that night (docs/plans/sprint-2026-11-17.md): the app is dark, Network is Star Map, Import is an action, capture comes first. The Star Map itself is [star-map.md](star-map.md). The bar is [art-bar.md](art-bar.md).

## The model

Three places and two actions.

- **Places:** Star Map, Library (with Ideas), Sets.
- **Actions:** Add (jot a transition first, then the other ways in) and Search (Go to Song). They're in the same spot in every place.

**The Star Map is one place with two depths.**
- **The sky** is the whole library, in one of two arrangements: Constellations or Wheel (star-map.md).
- **The close-up** is one song's tree: before and after, four steps.
- You fly into a star (select it, then tap its nameplate, double tap it, or press Return) and fly back out with the star button. The tree stops being a separate view you toggle to; it's what a star looks like up close. So "Map" now means what Nick expects, and the tree keeps its place as the detail.

**Flying in and out** (tonight, without matched geometry):
- In: the sky scales up 1.0 to 1.4 around the chosen star while it fades out (0.35s, `easeIn`), and the tree fades in from scale 0.94 (0.35s from 0.15s, `Motion.refocus`'s spring), its lines drawing on.
- Out: the reverse. The tree scales down to 0.94 and fades (0.25s); the sky fades in from 1.4 to 1.0 around the star you were on, which is selected, with its nameplate.
- Reduce Motion: the 0.2s crossfade.
- Follow: the focus card shrinks into its star, and a pinch out past the tree's smallest zoom flies out.

## The star button

The iPhone's switch, on every device. One glass button, the same glyphs as today:
- In the close-up it shows `sparkles` ("Show Star Map") and flies out.
- In the sky it shows `point.3.connected.trianglepath.dotted` ("Show Tree") and flies into the selected star, or the last song you were on if none is selected. Disabled with an empty library.
- The glyph changes with `.contentTransition(.symbolEffect(.replace))`, and does one `.bounce` when a fly lands.
- Gold glyph on iPhone and iPad (the toolbar tint), monochrome on the Mac (the kept toolbar rule).

The iPad and Mac's Tree | Network segmented control goes. It's the generic touch Nick named.

## Which toggles become what

The iPad and Mac Map toolbar today: Back, Forward, the title, Tree | Network, the Show picker (Before and After, or Linked Songs), Fit Map, Go to Song, the inspector.

| Today | Becomes | Why |
|---|---|---|
| Tree \| Network segmented control | The star button | One unique control instead of a generic one; the tree is the close-up |
| Show: Before and After, Before, After | The title menu (close-up), View menu | Set once, rarely changed; it isn't worth a permanent toolbar slot |
| Show: Linked Songs, All Songs | "Show Unlinked Songs", a checked item in the title menu (sky) and the View menu | Same |
| Constellations or Wheel (new) | A floating glass control on the sky (below) | It's how the content is drawn, like Maps' map style, so it sits on the content |
| Fit Map | Double tap the sky, ⌘0, the title menu | Already has three ways; a toolbar slot for it is clutter |
| Back, Forward | Stay, in the close-up only (song history) | Real navigation |
| Go to Song | Stays (Search) | An action, in the same slot everywhere |
| Inspector | Stays, trailing-most | System pattern |
| Open Backup… | Gone (the lead's call) | |
| (new) Add | Jot a Transition on a tap, the other ways in its menu | Capture comes first |

The title menu is `.toolbarTitleMenu`: the place's title becomes a menu of view options for what's on screen. It's where iPadOS and macOS put "how is this shown", so the toolbar keeps only actions.

## iPad and Mac

### The toolbar

One order in every place, so nothing jumps when you change places:

```
[sidebar] [‹ ›]  Title ⌄             [place button] [Add] [Search] [Inspector]
                 subtitle
```

- **[‹ ›]** only where there's history (the close-up). Elsewhere the title starts right after the sidebar toggle.
- **Title ⌄** with the place's subtitle under it, as today. The chevron is the system's title menu.
- **[place button]**: Star Map, the star button; Sets, New Set (`plus`); Library, its sort and filter controls (unchanged); Ideas, nothing.
- **[Add]**, **[Search]** and **[Inspector]** are the same glass group in every place. Inspector hides where there's nothing to inspect (Ideas).

| Place | Title | Subtitle | Title menu |
|---|---|---|---|
| Star Map, sky | Star Map | 23 songs, 14 transitions | Constellations, Wheel (checked pair); Show Unlinked Songs; Fit Map; Tidy Up (Constellations) |
| Star Map, close-up | Wasted | Tiësto, Matthew Koma | Before and After, Before, After (checked); Fit Map; Show Song; Play Preview |
| Library | Library | 32 songs | unchanged |
| A set | Friday Late | 12 songs | Rename (exists), Duplicate, Delete |

**Count:** four trailing controls at most, against six today.

### Add

- **Glyph `square.and.pencil`**, where Notes keeps its compose button: the habit Starhop replaces. Label "Add", tooltip "Jot a Transition (⌘N)".
- **A tap jots.** It's a `Menu(primaryAction:)`: a tap opens Jot a Transition straight away; a long press on iPad, or the Mac's menu arrow, opens the rest: Jot a Transition, Add from Apple Music, Paste Notes, From djay or a File.
- **What a jot opens with:** the song you're on as the first song, if you're in the close-up or one is selected; otherwise empty with its field focused. That's the lead's screen; the toolbar just gets you there in one tap.

### The arrangement control (the sky)

A floating glass capsule over the sky, bottom centre, 20pt above the window's bottom edge (and clear of the inspector and the sidebar):
- Two icon segments, 52 × 36pt each, in one `GlassEffectContainer`: Constellations (`sparkles`) and Wheel (a custom `camelot.wheel` symbol: two concentric rings with twelve ticks; tonight `circle.circle`).
- The selected segment is a lifted glass pill with a gold glyph; the other is `ink2`. VoiceOver and tooltips say "Constellations" and "Wheel".
- It hides in the close-up (fades with the fly).
- ⌥⌘1 and ⌥⌘2 in the View menu.

### The sidebar

Music's shape: places, then your sets listed by name.

```
  ✦  Star Map
  ♫  Library             32
  💡 Ideas                7

  Sets                    +
  ▤  All Sets
  ≡  Friday Late         12
  ⛓  Warm-up Chain        6
  ≡  Birthday             9
```

- **Places:** Star Map (`sparkles`), Library (its glyph today), Ideas (`lightbulb`). Counts as today: `ink2` text on iPad, the system badge on the Mac; none at 0, none on Star Map.
- **Sets** is a collapsible section header with a `plus` button (New Set; its menu has New Set and New Chain). First row All Sets (`square.grid.2x2`), which opens today's Sets list. Then each set and chain by name (`list.number` for a set, `link` for a chain), most recently edited first, with its song count. Selecting one opens its set page. Rename by double click (Mac) or the context menu; the context menu also has Duplicate and Delete. Drop songs from the Library onto a set's row to add them.
- **Import** leaves the sidebar (the lead's call).
- **The night runs under it:** the sidebar is glass over the night (`.backgroundExtensionEffect()` on the content's background), or `nightNavy` if the glass reads grey. Closes art gap 2.
- **Selection:** iPad keeps `sidebarGold`; the Mac uses the user's accent (the kept rule).

### Menus (Mac, and iPad with a keyboard)

| Menu | Items |
|---|---|
| File | Jot a Transition ⌘N; New Set ⇧⌘N; New Chain; Add from Apple Music…; Paste Notes… ⇧⌘V; Import from djay or a File… ⌘O; New Window ⌥⌘N |
| View | Star Map ⌘1, Library ⌘2, Ideas ⌘3, All Sets ⌘4; Constellations ⌥⌘1, Wheel ⌥⌘2; Show Unlinked Songs; Before and After, Before, After; Fit Map ⌘0, Zoom In ⌘+, Zoom Out ⌘−; Show or Hide Inspector |
| Go | Back ⌘[, Forward ⌘]; Show Tree ⌘↓ (fly in), Show Star Map ⌘↑ (fly out), as Finder's Open and Enclosing Folder; Go to Song… ⌘K |

Return still flies into the selected star; Esc clears the selection.

## iPhone

### Tabs

**Star Map, Library, Sets,** as now, with the first renamed and given `sparkles`. Ideas stays a row at the top of the Library.

Follow, once Apple Music search lands: a Search tab (`Tab(role: .search)`, the system's separate circle at the tab bar's trailing end) that searches the library and then Apple Music, replacing the capsule's Go to Song sheet. It's how Music does it on iOS 26.

### The Star Map toolbar

Symmetric, so the song capsule stays centred with room on both sides:

```
[‹  ✎]        ( ◉ Wasted ⌄ )        [✦  ⋯]
```

- **Leading group:** Back (close-up with history only), then Add (`square.and.pencil`, the same `Menu(primaryAction:)`). With no Back it's Add alone.
- **Principal:** the song capsule (Go to Song), centred, as M0 passed it. In the sky it names the selected star or the last song.
- **Trailing group:** the star button, then More.
- **More:** in the close-up, Before and After, Before, After, and Fit Map; in the sky, Show Unlinked Songs, Fit Map and Tidy Up.
- The arrangement control floats over the sky, bottom centre, 12pt above the tab bar.

### Add, everywhere

The same Add button is the top leading item in every tab (Star Map, Library, Sets), so the thumb learns one place. Sets keeps New Set (`plus`) at the trailing side.

### Capture outside the app

The frictionless jot is "hear Ritual, think Saving Up, done". Two cheap things get there faster than any toolbar:
- **Tonight:** a Home Screen quick action, "Jot a Transition", as a static `UIApplicationShortcutItem`. Long press the icon, tap, type.
- **Follow:** an App Intent "Jot a Transition", which gives the Action button, Control Center, Siri and Shortcuts for free; and filling the first song from what Apple Music is playing.
- **Jot from anywhere (2026-11-17, item D):** the widget extension (`Widgets/`) adds a Jot a Transition control for Control Center, the Lock Screen's corners and the Action button (and the Mac's Control Center and menu bar), which runs the intent; and a Lock Screen widget (circle, rectangle, inline) that opens `starhop://jot`. Songs and transitions are in Spotlight (`SpotlightIndexer`); a result opens the song's page or the transition. All of them land in the same place: Jot opens empty, or the page opens as a tap in the app would open it.

## Dark

- The whole app is dark, always: `.preferredColorScheme(.dark)` on every scene's root, and the Mac's windows `.darkAqua`.
- Every place sits on `nightNavy`, not the system's black or grey, so moving between places never flashes another dark. Lists and forms hide their background over it, as the Library's does now.
- The rule that only the Map turns the window night goes, and so do the light-mode gaps (art-gaps 13) and the light rows in the gate.
- Increase Contrast still applies.

## Empty and first launch

- **No library:** the Star Map shows the sky and the Wheel's dial, with no stars, and one centred panel: the mark, "Add your first songs", and Add's choices as buttons (Add from Apple Music, Paste Notes, From djay or a File).
- **Songs, no transitions:** the Wheel shows every song (Show Unlinked Songs turns on by itself, faint as unlinked stars are) and the hub says "Jot your first transition" as a button. Your library by key is a good first picture.

## What the gate checks

- The toolbar in every place on iPad landscape and the Mac, side by side: the same trailing order, nothing jumping between places.
- The sidebar with Nick's sets listed.
- iPhone: the Star Map toolbar in the close-up with history, and in the sky (capsule centred both times); Library and Sets with Add top leading.
- A recording of flying in and out, iPhone and iPad.
- No light anywhere: Settings-style sheets, alerts, the Mac's menus are system dark.

## Strings

New (no approval needed; list them in the status note):

| Key | Text |
|---|---|
| `nav.add` | Add |
| `nav.sets.all` | All Sets |
| `nav.starmap.showUnlinked` | Show Unlinked Songs |
| `nav.go.showStarMap` | Show Star Map |
| `nav.empty.addFirst` | Add your first songs |
| `nav.empty.jotFirst` | Jot your first transition |
| `nav.quickAction.jot` | Jot a Transition (the lead's string, if it exists) |

Renamed, so they go to Nick in the rename table: Map to Star Map (tab, sidebar, View menu), Show Network to Show Star Map, Network to Star Map in every title and VoiceOver label.
