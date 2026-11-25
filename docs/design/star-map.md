# The Star Map

The visual and interaction direction for the Star Map, which replaces the Network view (m1-network.md). Written 2026-11-17 evening from Nick's notes that day. The bar is [art-bar.md](art-bar.md). Where this page and m1-network.md disagree, this page wins; anything it doesn't mention (Show, Go to Song, VoiceOver order, the edge fade, menus) carries over from m1-network.md.

## The idea

An observatory, not a club. The Star Map should feel like a crafted instrument: a celestial atlas and an astrolabe, hairline-precise, with the songs as the only bright things in it. DJing as a performing art means the craft shows in the drawing (fine rules, exact type, real light), never in decoration. No vinyl, no neon, no equaliser bars, no turntable.

Two arrangements of one sky:
- **Wheel:** every song sits in its key's place on the Camelot wheel, drawn as an astrolabe dial. Transitions are chords across its face: harmonic moves are short arcs near the rim, clashes cut across the middle. You read your whole library's harmony at a glance.
- **Constellations:** the free constellation layout (today's Network), now with stars you can drag.

They morph into each other: the same stars fly between places. The control that switches them, and where the Star Map sits in the app, are in [navigation.md](navigation.md). "Sky" on this page means the whole map's ground, in both arrangements.

## Calls

Art director's calls; Nick may overrule. These replace m1-network.md's calls 1, 3, 5 and 6.

1. **The Wheel is the default arrangement** the first time; after that the choice is remembered per window. It reads well on a sparse library (Nick's 23 linked songs make nine tiny islands in Constellations, but a full figure on the Wheel), and it's the design language Nick asked for.
2. **A tap selects; it doesn't leave.** A tap rings the star, lights its harmonic neighbours and shows its nameplate. The nameplate's chevron, a double tap, or Return goes to the tree. Exploring a sky needs a look before a jump, as a pin in Maps does.
3. **Stars can be dragged.** In Constellations a dropped star stays put (pinned) and only its near neighbours follow. In the Wheel a dragged star springs back to its key: a pluck. Nothing moves at rest, still.
4. **Brightness is magnitude.** A star's size and light come from its links, in five magnitude classes, like an atlas. The most linked stars get four diffraction spikes, the same four-point sparkle as the mark.
5. **Gold stays rare.** Key colours own the map. Gold is only the playing ring and the path (when Path to… lands). Lines never turn gold.

## Stars

All sizes are screen points at zoom 1. A star scales with zoom between 0.85 and 1.3 and holds outside that (as now).

| Magnitude | Links | Core diameter | Bloom diameter | Bloom peak | Spikes |
|---|---|---|---|---|---|
| 1 | 4 or more | 15 | 68 | 26% | yes |
| 2 | 3 | 12 | 52 | 22% | no |
| 3 | 2 | 10 | 42 | 19% | no |
| 4 | 1 | 8 | 34 | 16% | no |
| 5 | 0 (All Songs) | 4 | none | | no |

- **Core:** a radial gradient. White at 95% from 0 to 30% of the radius, `KeyPalette.color(key, .dark)` at 70%, `KeyPalette.base(key)` at 100%. Smaller and hotter than now: today's 13 to 24pt flat discs read as dots.
- **Bloom:** a soft disc in `KeyPalette.base(key)`, not a flat halo. Stops: peak at 0, 40% of peak at 0.25, 12% at 0.5, 0 at 1.0 (roughly Gaussian). Static.
- **Spikes** (magnitude 1, the selected star, the dragged star): four hairlines at 0°, 90°, 180°, 270°, each 2.2 × the core diameter long from the centre, 1.2pt wide at the core tapering to 0, white at 70% fading through the key colour to clear.
- **No key:** an `ink2` core and a white bloom at 8% peak.
- **Unlinked** (All Songs): the core alone at 55%.
- **Selected:** spikes, a 1pt white ring at 70% at the core's radius + 6pt, label in `.primary`.
- **Playing:** the ring is `starGold` at 1.5pt, with the 14pt `waveform` badge at its top trailing (as now). Gold wins over white.
- **Hover** (pointer): the bloom brightens by 1.4×, a white ring at 40%, the label on.
- **Pressed** (touch down): scale 0.92 for `Motion.press`.

### Labels

- Keep today's type and placement (m1-network.md, Labels): DisplayTitle in `.caption2.weight(.medium)`, a fixed 11pt growing with Dynamic Type to 15, `ink2`, one line, 120pt at most, the 2pt `nightNavy` shadow drawn twice, placed by room in priority order.
- **In the Wheel** a label goes outward along its star's radius, 6pt past the core: leading-aligned on the right half of the dial, trailing on the left, centred within 20° of the top and bottom. Text stays upright, never rotated. Width 96pt at most.
  - Within 60° of 12 and 6 o'clock, where a name runs along the ring of codes, it stays 4pt inside the rim: under or over its star if outward won't fit, else unnamed. A selected, playing or hovered star may still cross. Stars in the "No key yet" cluster are named as before (first-use walk, 2026-11-24).
- **The fix for iPhone at Fit** (art-gaps 10): Fit's bounds include placed labels.

### The nameplate (selection)

A small card for the selected star, anchored 10pt above it (below if there's no room, then the side with most room).
- `surface2` at 94%, a `hairline` stroke, radius 14, padding 10, the focus card's shadow. Not glass: it's content.
- Art 36 (`PreviewButton(.artwork)`, plays); the title in `.subheadline.weight(.semibold)` and the artists in `.caption` `ink2`, one line each; `KeyBadge(.small)` and BPM on a third row; a trailing `chevron.right` button (44pt target) labelled "Show in Tree".
- Width fits content, 200 to 280pt.
- Appears with opacity and scale from 0.96 (`Motion.standard`); hides during a drag and while zooming; a tap on the sky or Esc clears the selection.
- iPhone: the nameplate is the same card; it never covers the toolbar or the tab bar (flip side if it would).

### Selecting lights the way

When a star is selected (both arrangements):
- Its own lines go to 90%; every other line drops to 20%.
- Linked stars stay at 100%, labels on.
- **Harmonic neighbours** (same key, ±1, relative, the same tests as `compatibleKeys`) that aren't linked stay at 80%, labels on. These are the "could work" songs.
- Everything else dims to 40%.
- All of it in 0.25s (`Motion.standard`). Clearing the selection reverses it.

## Lines

The constellation lines keep the tree's language, with direction and rating made legible.

- **Shape (Constellations):** today's quadratic, rim to rim, 3pt off each core, bending 12% of its length to its right.
- **Shape (Wheel):** a chord. The control point is the midpoint pulled toward the dial's centre by k = 0.2 + 0.5 × (angular distance ÷ 180°). Same cell: bulge outward by 15% of the length. Relative keys (same number, A to B): straight.
- **Direction: a taper.** The stroke grows from 0.5 × its width at the from-star to the full width at the to-star, drawn as a filled outline (16 samples along the curve, offset by half the width along the normal). Plus today's 2.5pt arrival dot in the to-star's key colour. No arrowheads.
- **Colour:** a gradient from the from-star's key colour to the to-star's (as now).
- **Rating:**

  | Rating | Full width | Opacity |
  |---|---|---|
  | 0 | 0.8 | 30% |
  | 1 | 1.2 | 38% |
  | 2 | 1.6 | 46% |
  | 3 | 2.0 | 54% |
  | 4 | 2.4 | 62% |
  | 5 | 2.8 | 70% |

  Width is in screen points, not scaled by zoom.
- **Status:** idea and heard dashed [4, 4]; mashup dotted ([0.01, 4.5], round caps, no arrival dot); tested and played solid.
- **Played:** a bloom under the line, 4 × its width, in the same gradient at 8%. The one quiet mark of "proven".
- **Lit** (selected or hovered end): 90%, as above.
- Lines sit under the stars.

## The sky

- **Ground:** `nightNavy`.
- **Field:** the tree's `StarField`, same seed, at 50%, panning with the chart (as now).
- **Nebulae** (Constellations only): behind each constellation of three or more stars, one soft radial wash in the average of its stars' `KeyPalette.base` colours, at 5% peak, radius = the group's bounding radius + 60pt, fading to clear. Static. It's what turns nine scattered pairs into a sky with regions. Off under Increase Contrast and Reduce Transparency.
- **Vignette:** a radial darkening from clear at 55% of the half-diagonal to `nightNavy` at 35% in the corners. Static, under the chart, over the field.
- **The edge fade** stays (24pt iPhone, 40pt iPad and Mac).

## The Wheel

```
                    12B
            11B  .--------.  1B           outer ring: B (major), 0.74R to 1.00R
               /   11A 12A  1A \           inner ring: A (minor), 0.44R to 0.70R
         10B  |  10A  .----.  2A |  2B     hub: empty, chords cross it
              |      /      \    |
          9B  | 9A  |   10B  |  3A|  3B     hub label when selected:
              |      \  D maj/   |          "10B" mono 28pt, "D major", "112 BPM"
          8B  |  8A   '----'  4A |  4B
               \  7A  6A  5A    /
            7B   '----------'   5B          ticks every 3°, a long tick at each key
                     6B                     key codes outside the rim and inside the inner ring
```

**Geometry.** R = half the smaller side of the visible rect minus 44pt (28 on iPhone), so the codes fit. Key n sits at angle (n mod 12) × 30°, clockwise from 12 o'clock, as on the web.

**Superseded 2026-11-17 night (Nick): the dial's cells become nebulae.** The cells, separators and minor ticks below are replaced by key-coloured clouds; the rim, codes and hub change as [desk/2026-11-17-nebula.md](desk/2026-11-17-nebula.md) says, and Constellations' nebulae use the same renderer. The rest of this section (geometry, where songs sit, Fit) stands.

**The dial (before nebulae)**, drawn under everything else on the chart:
- **Cells:** 24 annular sectors (12 per ring), each inset 1pt on every side so a 2pt gap separates them. Fill `KeyPalette.base(key)` at 6% (A) and 8% (B).
- **Lit cells:** when a star is selected, its own cell goes to 24% and its harmonic neighbours' cells to 16% (0.25s).
- **Rim:** a circle at 1.04R, 0.75pt, white at 16%.
- **Ticks:** 120 of them outside the rim (every 3°), 2pt long, white at 10%; at each key's centre a 6pt tick, white at 28%.
- **Codes:** "12B" outside the rim at 1.04R + 14pt, SF Mono 11pt semibold, the key's dark colour at 85%. "12A" inside the inner ring at 0.44R − 10pt, SF Mono 10pt semibold at 70%. Upright.
- **Hub:** empty at rest. With a star selected: its key code in SF Mono 28pt semibold in its key colour at 90%, the long key name in `.footnote` `ink2` under it, and BPM in `.footnote` monospaced digits under that. Under the lines, fading in with the selection.

**Where songs sit**, deterministic, computed in StarhopCore beside `NetworkLayout` (`WheelLayout.compute(songs:) -> [SongID: CGPoint]` in unit space, R = 1):
- **Ring** by mode (A or B), **cell** by Camelot number.
- **Radius within the band** by BPM: the library's 5th to 95th percentile BPM maps from the band's inner edge + 8% to its outer edge − 8%. No BPM: the band's middle. So within a key, tempo rises outward.
- **Angle within the cell:** spread over the cell's middle 22° by the golden-ratio sequence in ID order (offset = frac(i × 0.618) × 22° − 11°).
- **Collisions:** 8 passes pushing any pair closer than the sum of their core radii + 6pt apart, angle first, then radius, clamped to the cell.
- **No key:** not on the dial. A plain button under the wheel says "3 without a key" (`.footnote`, `ink2`) and opens the Library filtered to them.
- **Too many for a cell:** past 9 songs in one cell, scale that ring's band outward (both rings share one band width) until they fit; the dial's R shrinks to keep it on screen.

**Fit** in the Wheel frames the dial and its codes in the visible rect with the usual margins (16 iPhone, 20 iPad and Mac). Zoom range is 0.8 to 3.0, centred on the fingers.

## Motion

Nothing moves at rest. Everything below starts with a touch or a key.

### Constellations to Wheel and back

- Each star travels from its Constellations place to its Wheel place on a smooth spring (0.8s, bounce 0). Stars start in clockwise order of their wheel angle, 0 to 140ms staggered, so the wheel sweeps into place from 12 o'clock.
- Lines follow their ends every frame; their bend interpolates from the Constellations curve to the chord.
- The dial draws on: the rim trims from 12 o'clock clockwise (0.6s, `easeInOut`), the cells and codes fade in from 0.25s (0.35s), the ticks with the rim.
- Nebulae fade out (0.2s) going to the Wheel, and in from 0.5s coming back. The dial fades out (0.2s) going to Constellations.
- The camera fits to the new arrangement on the same spring.
- Selection survives the morph; the nameplate hides during it and returns at the end.
- **Reduce Motion:** the old arrangement crossfades to the new (0.2s).

### Dragging

- **Pick up:** the star scales to 1.25 (`spring(0.3, bounce 0.3)`), gains spikes, its bloom brightens 1.5×, its label and lines light up. Soft impact haptic.
- **Move:** the star follows the finger or pointer 1:1. Its lines stretch with it.
- **Constellations:** stars within two links of it are free; every other star stays fixed. The free stars run the constellation forces live (m1-network.md's numbers, with alphaTarget 0.3), so its constellation follows like a mobile.
- **Drop (Constellations):** the star stays where it's dropped and is pinned. The forces cool from 0.3 to 0.001 with alphaDecay 0.06 (about one second) and stop. Light impact haptic. The new position is kept: per device, keyed by song ID, saved with the Constellations layout. "Tidy Up" (More menu, View menu) clears every pin and re-runs the layout with the morph's spring.
- **Drop (Wheel):** the star springs home (`spring(0.45, bounce 0.35)`): the pluck. Light impact haptic.
- **A drop on another star does nothing tonight.** Follow: dropping a star on another makes a transition between them (opens the transition sheet). This is the most direct jot there could be; worth building once drag is solid.
- Reduce Motion: the star still follows the finger (that's direct manipulation), but the neighbours don't follow live: they move once on drop with a 0.2s crossfade, and the pluck snaps back in a 0.2s fade.

### The rest

- **Tree to Star Map and back:** as now (m1-network.md, Motion). Follow: the focus card shrinks into its star.
- **Selection:** 0.25s, as above.
- **Show changed:** the stars glide (0.5s smooth spring) to the new layout rather than crossfading, new stars fading in, removed ones fading out.

## Tap, long press, keys

| Gesture | Touch (iPhone, iPad) | Mac |
|---|---|---|
| Tap or click a star | Select (nameplate, lit neighbours). Refocus haptic. | Select; the inspector shows it if open |
| Tap the nameplate's chevron, double tap a star, Return | Show in Tree (the far jump, as now) | Same; double click too |
| Tap or click the sky | Clear the selection | Same |
| Double tap the sky | Fit | Same (double click) |
| Long press, right click | Context menu with preview (m1-network.md): Play Preview, Show in Tree, Show Song, Add Next…, Add to Set, Open in Apple Music | Same |
| Drag a star | Constellations: move and pin. Wheel: pluck | Same, with the pointer |
| Drag the sky, pinch | Pan, zoom | Scroll, pinch, ⌘+ ⌘− |
| Space | | Play the selected star's preview |
| Arrows | | Move the selection to the nearest star that way (as m1-network.md) |

**Drag versus pan on touch.** A drag that starts within a star's core radius + 10pt (at least 16pt) moves the star; anywhere else pans. A tap still hits within 44pt. Try `DragGesture(minimumDistance: 6)` as a `.highPriorityGesture` on each star's drag circle, beside its `.contextMenu`. If the scroll view steals it or the context menu stops opening on a device, fall back to: long press (0.3s) lifts the star and then it drags, and the context menu's actions move to the nameplate's `ellipsis` button. Check on Nick's phone, not only the simulator.

## Drawing it at 60fps

Target: 300 stars and 400 lines at 120Hz on an iPhone 17 Pro, and never under 60 on an 11-inch iPad, while dragging or morphing. Budget 8ms a frame.

1. **One `Canvas` for the chart**, `.drawingGroup()` so it renders through Metal: the dial, nebulae, lines, blooms, cores, spikes and labels, in that order. The `StarField` stays its own canvas behind it. No `ForEach` of star views for drawing.
2. **Labels and dial codes as Canvas symbols:** `Canvas(symbols:)` with one `Text` per placed label, tagged by song ID, plus the 24 codes. Resolved once, drawn per frame with `context.resolveSymbol(id:)`.
3. **Blooms as template sprites:** five white bloom images (one per magnitude, made once with `ImageRenderer` at the screen's scale), resolved in the canvas with `.renderingMode(.template)` and tinted per star through `ResolvedImage.shading`. No per-star radial gradient for the bloom. Cores stay real gradients (they're small).
4. **Batch strokes:** group lines by status and rating bucket, and draw each line's tapered outline as one filled path. Dashed and dotted lines stay stroked.
5. **Cull** anything whose bounds miss the visible rect + 40pt.
6. **Tick only while something moves:** a `TimelineView(.animation(paused: !isMoving))` drives the morph, the drag and its settling. When they end it pauses, and the chart redraws only on input changes.
7. **Hit testing without views:** a uniform grid (48pt cells, layout space) rebuilt when positions settle; a tap picks the nearest star within 22pt of screen distance. Keep a `ForEach` of clear 44pt circles only for VoiceOver elements and the context menu, positioned but not drawn.
8. **The live forces** run on the free set only (two links out from the dragged star), all pairs, one tick a frame on the main actor. Over 120 free stars, use one tick every other frame.
9. **Measure it:** Instruments' SwiftUI and Animation Hitches templates on a 300-song debug library, dragging a magnitude 1 star for five seconds, then Constellations to Wheel and back. Hitch ratio under 5 ms/s.

## Accessibility

As m1-network.md, plus:
- The arrangement control says "Constellations" and "Wheel".
- A star's label is unchanged in the Wheel (its key already says where it sits). The reading order there is clockwise from 12B round the outer ring, then from 12A round the inner one, each cell by BPM.
- Dragging isn't needed for anything: Tidy Up and the layout cover it. A star's named actions stay Show in Tree, Play Preview, Show Song.
- Increase Contrast: blooms, nebulae and the vignette off; a 1pt key-colour rim on each core; lines at 100% and at least 1.5pt; dial cells at 14%, codes at 100%.

## Scope

| | Tonight | Follow |
|---|---|---|
| Name | Network becomes Star Map everywhere | |
| Stars | Magnitudes, cores, blooms, spikes, selection, nameplate, lit neighbours | |
| Lines | Taper, rating table, chords in the Wheel | Played bloom |
| Sky | Vignette | Nebulae |
| Wheel | `WheelLayout`, the dial, codes, hub, morph | "N without a key" button |
| Drag | Constellations: move and pin (per session), Wheel pluck | Saved pins and Tidy Up; drop on a star to make a transition |
| Drawing | One canvas, symbols, culling, paused timeline | Bloom sprites, the hit grid, if the chart holds 60 without them on 300 stars |

If the night runs short, cut from the right column of each row, never the Wheel itself: it's the headline.

## What the gate checks

Nick's library, dark. iPhone portrait, iPad landscape, Mac window.
- Wheel at Fit: every code readable, no label over another, no label cut.
- Wheel with Wasted selected: lit cells, hub, nameplate, dimmed others.
- Constellations at Fit with the vignette; a star dragged and dropped (two frames: during and after).
- A recording of Constellations to Wheel and back (contact sheet at 33ms): stars sweep clockwise, nothing blinks.
- Increase Contrast on the Wheel.
- Two frames a second apart at rest are identical.

## Proposed strings

New strings don't need Nick's approval; list them in the status note. Renaming "Network" to "Star Map" rewords approved strings, so it goes to Nick in one table (the lead has it).

| Key | Where | Text |
|---|---|---|
| `starmap.arrangement.constellations` | Arrangement control, View menu | Constellations |
| `starmap.arrangement.wheel` | Arrangement control, View menu | Wheel |
| `starmap.tidy` | More menu, View menu | Tidy Up |
| `starmap.noKey` | Under the Wheel | one: %lld without a key / other: %lld without a key |

Reused: "Show in Tree" (`command.showInTree`) for the nameplate's chevron.
