# Starhop Display

> **Cleared 2026-12-01:** the pictures of superseded rounds that this page names were removed to declutter the repo. Each is still in git: `git show dcaf0f2:<its path>` brings one back.

Starhop's own display face: the store captions, the site's headlines and (next, in the identity exploration) the wordmark. In-app type stays SF. Nick asked for it on 2026-11-28 ("I like the idea of a custom font"), after asking that C3 be "less 'jumbled-looking'" with "just a bit more of the serif-y elements from New York".

## Drawn from nothing

Apple's licence for SF Pro and New York allows no modified or derived versions and doesn't cover web embedding. So nothing here starts from Apple's outlines: no tracing, no editing, no outline read into the build. SF and New York were references by eye and for a handful of proportions (x-height to cap height, stem to bar), the way any type designer looks at other faces.

Every letter is a centreline drawn in Python (`Tools/promo/face/glyphs.py`) and inked by a pen (`pen.py`): an elliptical nib, 134 units wide and 88 tall for the lowercase (144 by 94 for capitals), swept along the line. Wide when it moves down, thin when it moves across: that's the vertical stress New York has and SF doesn't. On top of the pen, each stroke can taper into a join, flare at a free end and be cut at its own angle.

## The face

- **Scope:** a display cut. A to Z, a to z, 0 to 9, `. , : ; - – — ! ? ' " ‘ ’ “ ” ( ) / &` and the space: 82 characters, one weight (OS/2 600). UPM 1000, x-height 510, cap height 700, ascender 735, descender −205.
- **What it takes from SF:** the skeleton. Open apertures, a single-storey g, plain proportions, nothing that would look odd beside the app.
- **What it takes from New York:** the vertical stress; terminals on a, c, e, s and the figures cut nearly upright (86° to 100°), not square to the stroke; the t's slanted top; y's tail flicking left; the diagonals' heavy down-stroke and light up-stroke; joins that thin as they meet a stem.
- **Three finishes on the one skeleton,** for the stems' free ends:
  - **Flare:** each stem widens by 12% over its last 64 units, as if carved.
  - **Wedge:** New York's serifs cut down to small bracketed spurs, 20 units out and 34 up.
  - **Cut:** plain stems with a touch more contrast (thin strokes 80 instead of 88); New York only in the cuts.
- **Spacing:** each letter's white is measured by area against n, H and the zero, so rounds and diagonals sit closer than straights by their own shapes, then corrected by hand for a dozen letters. Set for display (60pt and up); Wedge sets 4 units tighter a side, since its spurs fill some of the gap. 234 kerning pairs cover the caption pairs: T, V, W, Y, F, P and L against what follows, A against them, quotes, figures, and the arms that meet at the x-height (r, v, w, x, y).

## Building it

```bash
Tools/promo/face/build.sh
```

That writes `Tools/promo/face/fonts/StarhopDisplay-{Flare,Wedge,Cut}.otf` (CFF, about 55 KB) and `.woff2` (about 16 KB, for the site). The first run makes a venv in `build/fontenv` with fontTools, skia-pathops and brotli (46 MB, never committed). `build.sh Wedge` builds one cut. The promo kit loads the OTFs straight from the repo (`starhopFont` in `Tools/promo/store.swift`), as the caption faces `sh-flare`, `sh-wedge` and `sh-cut`.

Each name table says "Copyright 2026 Nicholas Christoforakis. Drawn for Starhop." Family "Starhop Display", styles Flare, Wedge and Cut.

## How the pen got clean

Worth knowing before anyone edits `pen.py`:

- **The nib is a real ellipse, swept.** The first engine laid a width square across the stroke, which matches the ellipse on a straight stroke but bumps the inside edge of a tight curve (a's counter, s's spine, every terminal). Sweeping the ellipse itself (the hull of each pair of nib positions, unioned) gives the true envelope.
- **Ends are cut, never capped.** An elliptical nib leaves a rounded cap. A free end is cut square across the stroke by a box exactly the cap's size, so a letter that wraps under its own end (e) keeps its terminal. A terminal with an angle runs straight on past its end, far enough for an oblique cut to meet its inside edge, and the cut takes all of that extension past the line.
- **Unions take each shape on its own.** A plain pathops union sums winding, so a clockwise shape cancels a counter-clockwise one where they overlap. `union_paths` uses an OpBuilder, one union at a time.
- **Slivers under 600 square units are dropped** after a glyph's clips and cuts.

## What's next

The wordmark comes from the face Nick picks, in the identity exploration (docs/design/art-director.md).

## Round 4

Nick passed on round 3's three finishes ("none of them look fantastic... without looking weirdly disjointed"). The diagnosis and the three directions are in docs/marketing/store/promo.md, "Round 4". What changed in the build:

- **Contour, not pen.** `geo.py` builds letters from exact shapes and boolean operations: a round is the band between an outer and an inner superellipse; a bowl meets its stem with its outer curve running half a stem into it and its counter cut flat by the stem's edge, which thins every join the same way; a hook (f, j, g, t, the a's top) lets the stem's outer edge run on into the curve.
- **One terminal rule per face.** `cut_end` in `r4.py` cuts every free end of a round: along the radius (Orbit), level (Vega), or upright with a ball (Atlas). The s is a pen stroke, then cut by the same function round each of its bowls' centres.
- **Unions one shape at a time.** An OpBuilder union over shapes with counters dropped a counter or left touching pieces unmerged (a d's counter cut into its stem). `geo.U` unions pairwise and fixes winding after every operation.
- **Building:** `Tools/promo/face/build.sh --r4` writes `fonts/r4/StarhopR4-{Orbit,Vega,Atlas}.otf`, loaded by the kit as the caption faces `r4-orbit`, `r4-vega` and `r4-atlas`; `Tools/promo/run.sh fonts4` renders the sheet. Each direction is lowercase, H, S, Y, the period and the comma until Nick picks one.

Round 3's `pen.py`, `glyphs.py` and its three OTFs stay in the repo untouched; they build as before with `build.sh`.

## Round 5

Nick on round 4: "None of the 3 title faces are good, we need to keep going. D2 is closest to ok, but not there yet." Round 5 refines D2 Vega three ways, each moving one thing; the diagnosis and the three are in docs/marketing/store/promo.md, "Round 5". What changed in the build:

- **D2 finished, under all three.** Vega's counters ran 12 units past the stems before the stem cut them flat, which left sharp inner corners at every join (n, m, h, d, p, q, a): at display size they read as bites. They now run 2 units past, so a counter meets its stem almost on its tangent. The t's foot and the j's tail were too narrow for their own stroke, so each one's counter was a slit; both are now 74% of n's width (was 62%).
- **A slant terminal rule.** `cut_end` in `r4.py` takes `term="slant"`: every end is cut on one line at `slant` degrees (Sheared uses 24, the t's top), starting where the level cut would leave the counter and running out across the stroke. The side cut away is the way the stroke would run on, and the cut's own edge stands a little inside the counter so it never leaves a step on the stroke.
- **Spaced from the ink inside the zone.** `build4.space` measures each side from the ink inside the x-height (or cap height), not the glyph's whole bounds, so the j's tail hangs under its neighbour instead of pushing it away. Round 5 only; round 4's fonts build as before.
- **Building:** `Tools/promo/face/build.sh --r5` writes `fonts/r5/StarhopR5-{Base,Sheared,RoundA,Display}.otf` from `r5.py`, loaded by the kit as the caption faces `r5-base`, `r5-sheared`, `r5-round-a` and `r5-display`; `Tools/promo/run.sh fonts5` renders the sheet. The four tried and not shown are in `r5.TRIED`.

## Round 6

Nick on round 5: "If all of the round 5 typefaces were combined and also slightly closer to sf pro and ny bold, we could have a winner (but more sf than ny)". Round 6 is one face, E1, E2 and E3 combined, at two distances toward SF Pro (F1 30%, F2 60%). The reasoning and the pick are in docs/marketing/store/promo.md, "Round 6". What changed in the build:

- **Toward SF by measurement only.** `r6.py` holds where SF Pro sits (`TOWARD`), measured from rendered glyphs as fractions of the x-height: the o's squareness, the n's and the s's widths, the round a's width, the c's and the e's openings, the bars against the stems, the sidebearings. `toward(spec, k)` moves each value k of the way there. No Apple outline is traced, edited or blended; every letter is still drawn from `r4.py`'s contours, which keeps within Apple's licence.
- **The slant rule leans with the radius.** `Spec.lean="radius"`: an end on the lower right (or upper left) is cut at minus `slant`, so the c's and the e's lower ends cross the stroke instead of running along it, and both can open. Under one blade (`lean="blade"`, round 5's E1) the e's tip always lands under the bar, however far round its end is placed. The s, a, r, f, j and the t's top are unchanged.
- **A floor under the spacing.** `Spec.floor`: no letter's ink inside its zone comes closer than this to its edge (10 units in round 6), so the open letters (v, w, x, y, the s, the c's tips) stop meeting their neighbours at E3's tightness.
- **The single-storey a's own width.** `Spec.a_bowl_w` sets its bowl against the o, apart from the d's.
- **Building:** `Tools/promo/face/build.sh --r6` writes `fonts/r6/StarhopR6-{F1,F2}.otf`, which the kit loads as the caption faces `r6-f1` and `r6-f2`; `Tools/promo/run.sh fonts6` renders the sheet. The two tried and not shown are in `r6.TRIED`.
- **What it has:** the lowercase, H, S and Y, the comma and the period, just what the captions use. The other capitals, the figures and the punctuation come once Nick picks.

## The finished face

Nick picked F2 (2026-11-29: "F2 is perfect. Let's carry it forward."). `full.py` finishes it as Starhop Semibold 1.0, drawing the other 23 capitals, the ten figures and 42 marks by F2's rules. The sheet for Nick is `docs/marketing/store/promo/fonts/face-starhop.png`: the whole set, store frames 1 and 2 set in it, and eight of the store's captions.

- **Capitals.** Built from the lowercase's parts at cap height: stems and bars at the capitals' weights (`caps`), rounds from F2's superellipse, and the C, G, J and S ends cut on the slant, leaning with the radius. B, D, P and R share one bowl (`flat_bowl`): flat along the top and bottom off the stem, then F2's round, its width set by its height so a short bowl turns as a long one does. The A is wide enough to keep a counter at its weight, and the Q's tail is one straight stroke across the bowl's foot.
- **Figures.** Lining, at cap height, 5% lighter than the capitals so they sit among lowercase. The 2, 3, 5, 6 and 9 end on the slant like the letters. The 1's flag runs down off the stem's top right corner and stops plumb, and the 9 is the 6 turned. They're spaced like the capitals, against H, with a floor of 30 (`Spec.fig_floor`) so the open ones (2, 4, 7) get room in a number.
- **Marks.** The curly quotes are the comma's shape. The dashes centre on the lowercase and the arithmetic signs sit a little higher, on the figures. The brackets and braces run from above the capitals to the descender. The & is two pen strokes on one centreline, its tail level on the baseline and its arm cut on the slant. The @ is a small single-storey a whose stem runs down into a hook and up into the ring. Each mark's sides are set by hand (`full.SIDES`); kerning for the open capitals (A, T, V, W, Y, L, P, F), the quotes, the 7 and the f is in `full.KERN_FULL`.
- **One bug, found in the figures.** A stroke that runs on past its end before `cut_end` cuts it can cross the round's axis, where the cut (one quadrant) doesn't reach, and leave a sliver beside the end (the 2, the 3 and the ? had one). Those glyphs now clear the empty side under the end; any later glyph whose run-in crosses an axis needs the same.
- **Building:** `Tools/promo/face/build.sh --full` writes `fonts/Starhop-Semibold.otf` (105 characters). The kit loads it as the caption face `starhop`, and `Tools/promo/run.sh face` renders the sheet. `build4.build` now takes the family, PostScript name, style and version, so the rounds still build as before.
- **Not in it yet:** accented letters, ©, ™, the tilde and the caret. They get drawn when a caption needs one.
