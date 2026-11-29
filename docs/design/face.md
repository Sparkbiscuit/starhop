# Starhop Display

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

The wordmark comes from this face, in the identity exploration (docs/design/art-director.md). Nick picks a finish first; the others stay in the source as one-line styles.
