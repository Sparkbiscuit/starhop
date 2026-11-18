# The nebula Wheel, as built (29cba04)

**Verdict: passes on iPad.** The nebulae are right: the Wheel finally reads as a sky with the keys in it, not a diagram over one. One should-fix: route visitors in Constellations. iPhone stays open until its frames come in, because iPhone is where the last review's blockers were (nameplate over the dial, see-through, wrong song in the capsule).

Shots: `build/verify/nebula/` (ipad-wheel-wasted, ipad-wheel-contrast, ipad-wheel-route, ipad-constellations, ipad-constellations-route). Spec: `2026-11-17-nebula.md`.

## What works

- **The field.** 11B's seven songs make the brightest cloud, the 2B and 2A greens pool together, and the warm keys run from violet to rust across the bottom. Brightness by count is doing its job: you can see where his library lives before reading a label. 16-bit was the right call.
- **No cells, no minor ticks.** The outer hairline and the B codes are enough to make it a wheel.
- **The nameplate** docks below the dial on the Wheel and stays clear of it. The centre readout (10B, D major, 112) gives the key's name without crowding the stars.
- **Increase Contrast** works: two rings of 1pt key arcs, labels at full colour, every key findable without the haze.
- **Constellations at 8%** is a whisper, which is right. It tints each group without competing with the lines.
- **Wheel routes** come out naturally: a visitor goes where its key and tempo put it, so Spring and GIMME LOVE just appear in 11B and 12B.

## Should fix

**1. Visitors in Constellations sit at the sky's edge** (the builder's flag). Ritual to GIMME LOVE to Spring becomes two strokes running the height of the screen, and the route looks like a crack in the sky. My call: a visitor is placed beside the route neighbour it joins, one ordinary hop away (the layout's median edge length), toward the emptiest direction. Chain them: GIMME LOVE beside Ritual, then Spring beside GIMME LOVE. Fade them in with the route, fade them out when it clears, then frame the camera on the whole route. Nothing in the layout moves for them.

## The builder's other two flags, my calls

**2. Don't count visitors in the subtitle.** It stays "23 songs, 14 transitions" while a route shows. The subtitle describes his map, and visitors aren't on it yet. A count that changes when you ask for a route looks like the route added songs.

**3. At launch, restore where he was looking, not the selection.** Frame the restored focus song, but leave it unselected: no lit neighbours and no nameplate. The sky opens quiet (nothing moves at rest), and one tap gives him the selection back. The tree still opens on the focus song when he flies in.

## Polish

**4. Mark visitors as visitors.** Draw a visitor as an open ring in its key colour rather than a filled star: the finder chart's mark for a target you haven't found yet. It explains, without a word, why that song has no lines of its own. Fill it when he saves a transition to or from it.

**5. Labels against lines.** On the Wheel the Wasted to brand new chanel$ line runs straight through "11A". Draw the A and B codes under the lines and knock the line out behind a code by 3pt, or move the code a few degrees along its ring. Star labels must keep a 4pt gap from the selection ring too ("Wasted" touches it), and route labels must not touch ("Spring" runs into "What the Hell").

**6. The route camera ignores the place switcher.** Framing Spring to Ritual zooms the dial until 6B sits under the switcher and 7B and 5B run into it. Inset the camera's fit by the switcher's height plus 16pt (and the nameplate's, when it shows).

**7. The route stroke's dark casing** makes it look like a road on a map. Drop the casing and keep the key-gradient core with its soft halo. The route should look like light, not paving.

## Still owed

- iPhone frames: Wheel with a song selected, Wheel with a route, Constellations, and Increase Contrast. Check that the nameplate docks clear of the dial, is opaque, and that the capsule names the selected song.
- Mac: one Wheel frame at full window.
- The crossfade between Constellations and the Wheel, as a short recording or three frames.

## iPhone and Mac frames

**iPhone passes** (`phone-wheel-wasted`). The nameplate is opaque and sits above the dial, and the capsule says Wasted. Last review's blockers are closed. One polish: the centre readout's "112" touches the "In Your Eyes" label. Star labels should keep 6pt from the readout, and flip to the star's other side when they can't.

**Mac: one should-fix** (`mac-wheel-wasted`). In a landscape window there's no room above or below the dial, so the nameplate lands on its lower-left rim and hides 7B. When the window is wider than tall, dock it in the wider side margin instead, level with the selected star and clamped to the window, at least 24pt from the rim. Otherwise the Mac Wheel reads as well as the iPad's.

## Round 3 (7dc3e2d), iPad

**Passes for the 9am build.** Two should-fixes, both small: the morph's nebula dims mid-way, and the Wheel route camera still zooms this route. Ship without them if they don't make the cut.

Shots: `build/verify/nebula3/`.

**Closed:** visitors sit beside their neighbours, chained, as open rings, with the camera on the route (`ipad-constellations-route` is exactly it). The subtitle stays at 23. The quiet launch has nothing selected, no nameplate and no readout. Lines knock out behind codes (11A, 1A). "Wasted" clears its ring. The route has no casing.

**The builder's call, kept:** under 1.5× the dial's Fit, the Wheel keeps the whole dial for a route. A smaller zoom costs the shape of the wheel and gains nothing.

### Should fix

**1. The nebula dips mid-morph.** The 11B cloud, mean grey in the same crop: 39 at the start, 23 in the middle, 54 at the end. The 8B and rust clouds do the same (30, 26, 49 and 28, 21, 47). The field should move steadily from Constellations' to the Wheel's. A dip reads as a flicker at 0.8s. Usually it's a crossfade with weights that don't sum to 1 (both `t` and `1 - t` eased separately, or multiplied). Use one eased `t`: `field = mix(constellations, wheel, t)`.

**2. `ipad-wheel-route` still zooms.** Spring, GIMME LOVE and Ritual need about 1.3×, so by the builder's own rule the whole dial should stay. Instead 6B sits under the place switcher and 7B and 5B run into it. Either the threshold isn't reached in this path or the fit is measured before the insets. With the rule applied, this shot is the whole dial with the route lit.

### Polish

**3. The ⑂ badge on a star's nameplate** (`ipad-constellations-wasted`, "10B 112 ⑂2B"). The played key belongs to a hop, and Wasted plays in its own 10B everywhere else, so on a selected star it overstates. The Wheel's nameplate doesn't show it, which is right. Show it only when the nameplate is about a hop (a route step, or a selected line), and in the tree's order: `10B ⑂2B 112`.
