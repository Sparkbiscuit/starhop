# Starhop M1: the Network view

The spec for the Network view (docs/milestones.md, M1 step 3), pulled forward into tonight's build at Nick's word: "if we're ahead of schedule and if usage permits, feel free to include the Network view in our goal for the 11am testflight build." It builds on [m0-screens.md](m0-screens.md) and [m1-screens.md](m1-screens.md) (the map at four steps, the edge fade), and starts after packet B merges. The bar is [art-bar.md](art-bar.md).

**Tonight** is what the 11:00 build needs, sized for one Opus engineer in about three hours. **Follow** can land after it. If time runs short, cut from the bottom of "Build order", not across it.

The reference is the web's `web/src/views/NetworkView.tsx`, which Nick liked (shots/web/d-network.png, m-network.png). We port its layout and its parameters, and draw it the Starhop way.

## Calls

Art director's calls; Nick may overrule. The lead logs them in docs/decisions.md.

1. **Songs are drawn as stars, not album covers.** Each one is a key-coloured star with a soft halo, sized by its links; the web drew covers in key-coloured rings. A whole library reads as a sky, which is the brand's own picture. Covers still show in a star's long-press preview and in the tree, where they play: legal.md wants play one tap from any artwork, and a sky of covers that don't play would break that. It's also much lighter for a big library.
2. **Stars get a halo.** M0's "no glows" was a rule for the tree's cards. A star without a halo is a dot, so the Network allows one static halo per star, never animated, and drops it under Increase Contrast.
3. **A tap on a star goes straight to it in the tree, on iPhone and iPad** (the milestone's words). **On the Mac a click selects and a double click goes to the tree,** the way Mac apps work. Long press or right click gives Play Preview, Show Song and Show in Tree.
4. **The switch.** On iPhone it's one toolbar button beside More, showing the view you'd switch to, as Maps' 2D and 3D button does. On iPad and Mac it's a Tree and Network segmented control in the middle of the toolbar. In Network, the Show picker's place holds Linked Songs and All Songs, so nothing else in the toolbar moves.
5. **Network opens on the whole sky** (Fit), with the song you were on ringed, rather than zoomed in on it.
6. **Stars don't move.** The layout is computed once, deterministically, and stays put: no live simulation and no dragging stars, unlike the web. A chart you can learn by its shape.

## Scope

| Area | Tonight | Follow |
|---|---|---|
| Switch | iPhone toolbar button; iPad and Mac segmented control; View menu ⌥⌘1 and ⌥⌘2; remembered per window | |
| Layout | `NetworkLayout` in StarhopCore (the web's forces, deterministic), with tests; turned to fit a tall iPhone screen | Stars glide to new places when the library changes |
| Drawing | Stars, halos, lines, the sky; labels placed by room (moved in from Follow at the gate) | Canvas drawing and culling for libraries over 300 songs; a label moving above its star when its own line leaves downward |
| Show | Linked Songs (default) and All Songs | |
| Moving around | Pinch, pan, ⌘+ and ⌘−, Fit (⌘0, double tap on the sky) | |
| Picking | Tap to the tree (touch); click, double click and Return (Mac); hover; the context menu with a preview; Go to Song in Network | Lines as targets for their transitions |
| Motion | Crossfades between the views; a tap goes to the tree by the far jump | The tapped star grows into the focus card, and back |
| Access | VoiceOver order and labels, Reduce Motion, Increase Contrast, arrow keys on the Mac | A Groups rotor |

## Where the switch lives

**iPhone.** The map's trailing toolbar becomes one glass group of two buttons: the switch, then More.
- In Tree the switch shows `sparkles`, labelled "Show Network"; in Network it shows `point.3.connected.trianglepath.dotted`, labelled "Show Tree". It changes with `.contentTransition(.symbolEffect(.replace))`.
  - Not `network`: it draws a globe, which reads as the internet (gate, 2026-11-17).
  - `sparkles` is three stars, like the Starhop mark.
- The principal capsule (the focus song's art and title, which opens Go to Song) stays in both views, **centred**, as M0 passed it. In Network it names the ringed star. Its widest is the most it can be while staying centred clear of the trailing group, measured from that group's frame rather than a fixed number. A longer title ends in an ellipsis, as a navigation title does.
- The leading back button hides in Network. The capsule stays centred, so nothing shifts.
- More, in Network: Show (Linked Songs, All Songs) and Fit Map.
- The tab bar keeps its tabs. Network is a view of the Map tab, not a tab.

**iPad and Mac.** A segmented `Picker` with Tree and Network, as **the first of the trailing items**, in both views. It's never at `.principal`: on iPad, a principal item dropped out of the Tree toolbar in portrait and squeezed the Network subtitle under itself as "23 songs, 1…" (gate, 2026-11-17).
- The segments show symbols: `point.3.connected.trianglepath.dotted` and `sparkles`. VoiceOver and the tooltips say Tree and Network.
- **Open Backup… leaves the map toolbar** on iPad and Mac, to make room. The Import row, File > Open Backup… (⌘O), the Library toolbar and the empty state all still have it.
- **The Show slot** keeps its place and style. In Tree it's Before and After, Before, After; in Network it's Linked Songs or All Songs. When the detail column is narrower than 600pt, it shows `line.3.horizontal.decrease` alone.
- **Back and Forward** stay, disabled in Network.
- **Fit Map, Go to Song and the inspector toggle** work in both views.
- **The title and subtitle:** in Network, "Network" and "23 songs, 14 transitions", at the leading side where the system has room. When it hasn't, show nothing rather than a cut subtitle. The words swap in sequence.
- **Order:** [Back Forward] [title] … [Tree | Network] [Show] [Fit Map, Go to Song, Inspector].

**Both.** The view is remembered per window (`@SceneStorage`), and a new window opens in Tree. With an empty library the switch is hidden and the Map's empty state shows, as now. While the Map shows, the window is night in both views.

## The star chart

### Layout

**Tonight.** `NetworkLayout.compute(songs:transitions:) -> [SongID: CGPoint]`, pure, in StarhopCore beside `MapLayout`, with tests. It ports the web's d3-force set-up exactly:
- link distance 110, strength 0.7;
- many-body charge −420, all pairs (no Barnes-Hut needed under 1,000 songs);
- collide at the layout radius + 18;
- forceX(0) at 0.04 and forceY(0) at 0.06;
- alpha from 1, alphaDecay 0.03, down to 0.001;
- velocityDecay 0.4.

**Layout radius** (spacing, not drawing) is the web's: 16 + min(14, 3 × links), and 12 for a song with no links.

**Start positions** are d3's phyllotaxis (radius 10√(0.5 + i), angle i·π(3 − √5)), with songs in ID order. So the same library gives the same sky every time; no randomness.

**Running it.** Run it to the end off the main actor, then cache it by the song and transition IDs and the Show choice. Nick's 32 songs take a few milliseconds; 500 should stay under 150ms in Release. Until the layout's ready the sky shows alone, then the stars fade in (0.25s).

**Orientation.** The forces make a sky wider than it is tall. When the canvas is taller than wide (iPhone portrait), swap x and y.

**Tests:**
- The same input gives the same positions.
- No two stars are closer than the sum of their layout radii plus 8.
- Linked pairs sit closer on average than unlinked pairs.
- 500 songs finish under 150ms in Release.

### Stars

Drawn at their layout positions × zoom. A star's size scales with zoom between 0.85 and 1.3 and holds outside that, so stars never balloon or vanish. The floor was 0.6, which left a one-link star about 8pt at the iPhone's Fit of 0.49 (gate, 2026-11-17).

| Links | Core diameter at zoom 1 |
|---|---|
| 0 (All Songs only) | 6pt |
| 1 | 13pt |
| 2 | 17pt |
| 3 | 20pt |
| 4 or more | 24pt |

- **Core:** a radial gradient from white at 85% in the middle, through the key's dark-scheme colour (`KeyPalette.color(key, scheme: .dark)`) at 60% of the radius, to `KeyPalette.base(key)` at the rim. The map is always night, so stars always take the dark values.
- **Halo:** a disc 2.2 times the core's diameter, `KeyPalette.base(key)` at 16% fading to clear at its edge. It's static.
- **No key:** an `ink2` core and a white halo at 8%.
- **Unlinked songs** (All Songs): the core alone at 60%, with no halo.
- **The ringed star** is the tree's focus song: a 1.5pt white ring at 85%, 4pt outside the core, and its label always on.
- **Playing:** the ring is `starGold` and a 14pt `waveform` badge (`goldInk` on `starGold`) sits at its top trailing, as on a tree card. Gold wins over white.
- **Hover** (Mac, iPad with a pointer): a white ring at 45%, the label on and the star's lines brightened.

### Labels

- The DisplayTitle title (no "feat.") in `.caption2.weight(.medium)`, a fixed 11pt on screen whatever the zoom, growing with Dynamic Type to at most 15pt.
- Colour: `ink2`, or `.primary` for the ringed and hovered star.
- Centred 5pt under the core, at most 120pt wide, one line, ending in an ellipsis.
- A 2pt `nightNavy` shadow, drawn twice, keeps a label clean over lines.
- **When labels show:** name what fits, as a star chart or Maps does. This replaced a zoom-and-links rule that, on Nick's sparse library, named only the ringed star at Fit (gate, 2026-11-17).
  - Every star gets a label if there's room. Place them in priority order: the ringed star, the playing one, the hovered one, then more links first, then by title.
  - Each label goes 5pt under its core. If that rect (padded 4pt) overlaps a label already placed or another star's core, try 5pt above. If that fails too, the label is skipped.
  - The ringed, playing and hovered stars are placed first, so they always show.
  - Run the pass in screen space whenever the zoom is committed (after a pinch, a key zoom or Fit), not during a pinch. Changed labels fade with `Motion.standard`.
  - Unlinked stars (All Songs) take labels only at zoom 1 and up.

### Lines

The tree's line language, so the two views read as one map:
- A quadratic curve from rim to rim, 3pt off each core, bending 12% of its length to its right. A pair saved both ways bows apart by itself.
- A gradient from the from-song's key colour to the to-song's.
- Base opacity 45%; lines touching the ringed or hovered star go to 90% (`Motion.standard`).
- Width in screen points, not scaled by zoom: 1 + 0.4 × rating.
- Idea or heard: dashed [5, 5]. Mashup: dotted ([0.01, 5], round caps) with no end dot. Tested or played: solid.
- A 2.5pt dot in the arriving song's key colour ends each line, as in the tree.
- Lines sit under the stars. No arrowheads.
- Drawn in one `Canvas`, which handles hundreds of curves.

### The sky

- **Background:** `nightNavy` and the tree's `StarField` (the same seed), drawn at 50% opacity so the songs own the sky, panning with the chart.
- **The artwork wash** fades out in Network (`Motion.wash`) and back in Tree. Network has no focus card for it to belong to.
- **The edge fade** from m1-screens.md applies here too: stars and lines dissolve at the sides and bottom, never sliced.

### Show

"Linked Songs" (the default) shows every song with at least one transition. "All Songs" adds the rest as faint 6pt stars, pushed by the same forces into a loose ring around the groups. Switching re-runs the layout (cached), crossfades the old sky out and the new one in (0.25s), then fits. The choice is remembered per window.

## Moving around

The same canvas machinery as the tree, so trackpads, wheels, keyboard zoom and the scroll-position lessons (docs/lessons.md, the freeze and the off-screen backstop) carry over:
- a `ScrollView` on both axes, with content of the layout bounds × zoom plus half a viewport of padding all round;
- a simultaneous `MagnifyGesture` anchored at the fingers, shown with `.scaleEffect` during the pinch and committed into the layout's scale at the end;
- the `MapScrollRequests` ledger for every camera move.

**Zoom** runs from 0.3 to 2.5. ⌘+ and ⌘− step by 1.25.

**Fit** (⌘0, Fit Map, a double tap on the sky, and on opening) shows the whole sky with a 40pt margin (24 on iPhone), capped at 1.5. Its bounds include each placed label's rect, not just the stars, so no label sits in the edge fade at Fit. Unlike the tree it may go down to 0.3, because the sky is the point. Fit moves with `Motion.refocus`.

**When the visible area changes** (the inspector opens or closes, the sidebar shows or hides, the device turns), the sky stays framed in it. Use the same visible rect as the tree's camera and edge fade.
- If the camera hasn't been moved since the last Fit, fit again.
- Otherwise, pan just enough to bring the ringed star inside the visible rect, 48pt clear of its edges.
- The fade sits at the sidebar's and inspector's edges, not under them.

## Picking a star

**Touch (iPhone, iPad).** A tap on a star:
- makes it the focus and switches to Tree with the far jump: the sky fades out, the tree fades in around the song, its lines draw on, the wash comes back. It's the same path as Go to Song's far jump.
- The star takes a `Motion.press` first so the tap shows, with the refocus haptic.
- A star's hit area is at least 44pt.

**Mac.**
- **A click** makes the star the focus without leaving Network: the ring moves, its lines brighten, and the inspector, if open, shows the song.
- **A double click or Return** shows it in the tree, as above.
- **Space** plays the ringed star's preview.

**Context menu** (long press, or right click): Play Preview, Show in Tree, Show Song, Add Next…, Add to Set, Open in Apple Music. Its preview is a small card:
- art 64, as `PreviewButton(.artwork)`;
- the title in `.headline`;
- the artists in `.subheadline` `ink2`;
- KeyBadge(.regular) and BPM.

**Go to Song** (⌘K, the iPhone capsule) in Network makes the picked song the focus and centres the camera on its star (`Motion.refocus`), staying in Network. Fit isn't touched.

**Follow:** a line becomes a target for its transition, as in the tree.

## Motion

| Moment | Tonight | Follow |
|---|---|---|
| Tree to Network | The tree fades out (0.15s) as the sky fades in (0.25s, from 0.1s); the wash fades out (`Motion.wash`); Fit | The focus card shrinks into its star |
| Network to Tree (switch) | The reverse; the tree comes back as it was | |
| Tap a star | `Motion.press`, then the far jump to it in the tree, lines drawing on | The star grows into the focus card (`matchedGeometryEffect` on "art-" plus the ID) |
| Show changed | The old sky out and the new in (0.25s), then Fit | Stars glide to their new places |
| Ring moves (Mac click, Go to Song) | The ring fades from the old star to the new (`Motion.standard`); the camera with `Motion.refocus` | |

Nothing moves when nothing happens: no twinkle, no drift, no pulsing halo.

**Reduce Motion:** every change is the 0.2s crossfade; the camera jumps; no press scale.

## Empty and small

- **No library:** the switch is hidden and the Map's empty state shows, as now.
- **Songs but no transitions:** under the sky, "No links yet. Jot a transition and its two stars join." (15pt `ink2`), in Links, and in either view under Linked Songs, where the sky is bare; under Linked Songs "Show All Songs" follows as a `goldText` word that switches Show (the app audit, 2026-11-28, finding 15, which replaced the `ContentUnavailableView` and its bordered button).
- **One star, or one pair:** Fit's 1.5 cap keeps them modest in the middle of the sky, labels on.

## Keyboard and menus (Mac, and iPad with a keyboard)

| Menu | Adds |
|---|---|
| View | Tree ⌥⌘1 and Network ⌥⌘2 (a checked pair, under Map and Library's ⌘1 and ⌘2); All Songs (a checked item, enabled in Network) |
| Song | Show in Tree (Return, in Network) |

- In Network: Zoom In, Zoom Out and Fit Map work as in the tree; Go to Song moves the ring; Space plays the ringed star.
- **Arrow keys** move the ring to the nearest star in that direction, within 45° of it, and the camera follows if it leaves the screen.
- **Return** shows the ringed star in the tree.
- Plain keys are disabled while a text field has focus, as everywhere.

## Accessibility

- **The chart** is `.accessibilityElement(children: .contain)`, labelled "Network, 23 songs, 14 transitions".
- **The stars** are its elements, in an order that reads like a list:
  - groups biggest first (`TransitionGraph.components()`, already ported);
  - within a group, breadth first from its most-linked song, so chains are heard in order;
  - unlinked songs last, by title.
- **Each star** says "Wasted, Tiësto, Matthew Koma. 10B, D major. 112 BPM. 2 transitions." Its default action is Show in Tree; its named actions are Play Preview and Show Song. Lines, halos and the sky are hidden.
- No separate list view: the ordered stars are the list, and the Library sorted by Links is the table.
- **Increase Contrast:**
  - halos off, a 1pt key-colour rim on each core;
  - lines opaque at 1.5pt or more;
  - labels in `.primary`.
- **Dynamic Type:** labels grow to 15pt; at accessibility sizes Network opens at Fit × 1.25 (capped at 1.5).
- **Targets:** 44pt on touch, whatever the star's drawn size.

## HIG pitfalls

1. A Network tab on iPhone (the tab bar stays as it is).
2. Album covers as stars that don't play.
3. Anything idle that moves: twinkle, drift, a breathing halo, a live force simulation.
4. Stars or lines sliced at the edge instead of fading.
5. Labels that grow with zoom, or two labels drawn on top of each other at the default zoom on Nick's library.
6. A toolbar that shifts when the view changes: the Show slot keeps its place, Back and Forward stay.

## Build order

1. `NetworkLayout` in StarhopCore with its tests.
2. The switch on all three, with `@SceneStorage`, and the crossfade between views. The wash out, the `StarField` at 50%.
3. Stars, halos, lines and labels in a static canvas at Fit.
4. Pinch, pan, zoom keys, Fit and double tap, on the tree's canvas machinery.
5. Tap to the tree (touch), click, double click and Return (Mac), the ring, hover.
6. Show: Linked Songs and All Songs, and the empty state.
7. The context menu with its preview, Go to Song in Network, the playing ring.
8. VoiceOver order and labels, Increase Contrast, the View menu items.
9. Arrow keys on the Mac, and the iPhone portrait axis swap.
10. Strings into `Localizable.xcstrings` as DRAFT.

If time runs short, 9 then 7 move to Follow first.

## What the gate checks

Nick's library, dark (the map is night in light mode too: check one light shot per device).

- **iPhone:**
  - Network at Fit, Linked Songs, portrait (the swapped axis);
  - All Songs;
  - pinched to 1.2 with every label on;
  - a long press's menu and preview;
  - the toolbar in both views (the switch beside More, the capsule centred).
- **iPad:**
  - Network at Fit beside the sidebar;
  - the same with the inspector open (the switch's symbols, the title still shown);
  - Increase Contrast.
- **Mac, in a real window:**
  - Network at Fit;
  - a star clicked, with the inspector;
  - a preview playing (the gold ring);
  - the View menu open;
  - light mode.
- **Recordings:**
  - iPad: Tree to Network and back;
  - iPhone: a tap on Ritual's star landing in the tree with its lines drawing on;
  - Mac: Linked Songs to All Songs.
- **Empty:** a library with songs and no transitions (`-StarhopNetworkNoLinks YES`, with `-StarhopNetworkShow linked` for the bare sky): "No links yet" and Show All Songs.
- **Everywhere:**
  - no star or line sliced at an edge;
  - no two labels overlapping at Fit on Nick's library;
  - nothing moving at rest (two frames a second apart are identical);
  - no system blue on iOS.

## Proposed strings

New strings go into `Localizable.xcstrings` as DRAFT until Nick approves them. The numbers carry on from m1-screens.md.

| # | Key | Where | Proposed |
|---|---|---|---|
| 82 | `network.view.tree` | iPad and Mac segmented control, View menu (⌥⌘1) | Tree |
| 83 | `network.view.network` | iPad and Mac segmented control, View menu (⌥⌘2), Network title | Network |
| 84 | `network.view.showTree` | iPhone switch's VoiceOver label and tooltip, in Network | Show Tree |
| 85 | `network.view.showNetwork` | iPhone switch's VoiceOver label and tooltip, in Tree | Show Network |
| 86 | `network.show.linked` | Show picker in Network | Linked Songs |
| 87 | `network.show.all` | Show picker in Network, View menu item | All Songs |
| 88 | `network.count.transitions` | Network subtitle, a star's VoiceOver | one: %lld transition / other: %lld transitions |
| 89 | `network.subtitle` | Network subtitle ("23 songs, 14 transitions") | %1$@, %2$@ |
| 90 | `network.spoken` | VoiceOver for the chart ("Network, 23 songs, 14 transitions") | Network, %@ |
| 91 | `network.empty.line` | Network, songs but no transitions | No links yet. Jot a transition and its two stars join. |
| 92 | `network.empty.showAll` | Button under it | Show All Songs |
| 93 | `command.showInTree` | Star context menu, VoiceOver default action, Song menu (Return) | Show in Tree |

Reused and approved: "Fit Map", "Show", "Play Preview", "Show Song", "Open in Apple Music", "Go to Song…", "Rated %lld of 5", the key and tempo words, and `library.count` ("%lld songs") inside row 89. Reused from m1-screens.md (still DRAFT): "Add Next…", "Add to Set".
