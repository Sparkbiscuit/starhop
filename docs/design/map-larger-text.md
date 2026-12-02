# The Star Map's names at Larger Text

**For 1.1.** Written 2026-12-01, night, by the art director, for the lead and the builders. Art director's calls; Nick may overrule. One of the three accessibility holds: the store's Larger Text label needs text that grows to at least 200%, and the Star Map's names stop at 15 pt (`min(labelSize, 15)` in StarMapView, 1.36× of 11), its cards about the same, and Booth's band names are a fixed 13 pt. With this built and gated, and the VoiceOver walk done, the held labels can be published (docs/marketing/app-store/listing.md).

## The rule: names grow to twice their size, then stop

Every name the map draws grows with Dynamic Type to exactly twice its default size, and no further. Past 2×, the sky can't hold names that big and stay a map, and 2× is Apple's bar. Nothing the map names is ever cut with "…" (art-bar.md: a name reads whole or isn't drawn).

| What | Default | Grows with | Stops at |
|---|---|---|---|
| A star's name | 11 pt `.caption2` medium | `.caption2` | 22 pt (between AX1's 20 and AX2's 24) |
| The Wheel's ring of key codes | as now | `.caption2` | 2× their default |
| Booth's band: a name | 13 pt medium | `.footnote` | 26 pt |
| Booth's band: a key code | 10 pt `booth` semibold | `.caption2` | 20 pt |
| The nameplate's title, artists, key and BPM | `.subheadline` semibold, `.caption` | their styles | AX5 (no cap; it's a card, not the sky) |

## How a bigger name sits on the sky

- **Its shadow grows with it.** The 2 pt `nightNavy` shadow drawn twice becomes 2 pt × size ÷ 11, at most 4 pt, so a big name keeps its edge on a bright cloud.
- **Its width grows with it.** 120 pt at most becomes 120 × size ÷ 11, and never more than half the map's width. In the Wheel, 96 pt becomes 96 × size ÷ 11, at most 160.
- **Two lines before none.** A name wider than its limit breaks at a word onto a second line, aligned as its placement is (leading on the right of its star, trailing on the left, centred above or below). It never takes a third line. A name that won't fit in two isn't drawn; the nameplate and VoiceOver still have it. In the Wheel, two lines are allowed only above or below a star, never outward along the radius.
- **Fewer names, never smaller ones.** The placement pass keeps its order: the selected, playing, hovered and dragged stars always, then the selection's linked stars, then its harmonic neighbours, then the rest. Bigger names just mean fewer fit, and the order decides which. The rest, the unlinked stars, are named only once the map is zoomed in past Fit × 1.25 today. That threshold scales with the names: Fit × 1.25 × (size ÷ 15) when the size is over 15 pt, so at 22 pt, Fit × 1.83.
- **The camera makes room.** At accessibility sizes the map opens at Fit × 1.25 (at most 1.5). It follows the names instead: Fit × √(size ÷ 11), at most 1.6, so 1.41 at 22 pt. Pinching out still reaches Fit.

## The nameplate (the selected star's card)

It follows Dynamic Type to AX5, like every card in Starhop:
- **On iPhone at accessibility sizes,** it docks to the bottom, full width less 16 pt each side, 12 pt above the tab bar. It no longer floats by the star, where it would cover half the sky; the star keeps its selection ring, so which one it names stays clear.
- **On the iPad and the Mac** it still floats, anchored as now. Its width is 200 to 280 pt × the type's growth, at most the map's width less 32.
- **The title** wraps with no line cap, never "…" (2026-12-02, the lead's code review: `.lineLimit(3)` cut a 44-character title at AX5, where three lines hold about 35 characters). It keeps WholeWordText's rule for a word too wide.
- **The artists** wrap to two lines. If they need a third, they're left out whole, and VoiceOver still reads them (whole-names.md, rule 3).
- **The docked nameplate** grows upward with its words. Past 60% of the map's height, the words scroll inside it, with the indicator showing, and the artwork and chevron row stays put.
  - **The key and BPM ride in that row** when the card stacks, between the artwork and the chevron. StackedNameplateLayout places them there; they're the same views, not swapped. So the song's facts never scroll away.
  - **The fold is soft**, using the system's soft scroll edge (`.scrollEdgeEffectStyle(.soft, for: [.top, .bottom])`). A line at the fold fades into it rather than being sliced (the gate, 2026-12-02: "8A 124" and "Extended" cut in half at AX5).
- The key badge and BPM row grow with `.caption`.
- **The gate:** the 17 Pro at AX3 and AX5, docked, with a 44-character title and a long artist credit; the iPad's floating nameplate at AX5.

## Booth's band

The band is a picture of the map, so it keeps its height. At accessibility sizes it names only Now and the lit next star (Up Next's, or the option Mixed In is on). Every other name on the band goes, so the two that matter can be big. The band's names never overlap the cue sheet's type below it: a name that would cross the band's bottom 12 pt goes above its star instead.

## What the gate checks

On the iPhone 17 Pro and the iPad 13", at Large (the default), xxxLarge, AX1, AX3 and AX5 (`-UIPreferredContentSizeCategoryName`), with the demo store:
- the map in Constellations and in the Wheel, nothing selected, then Glasshouse selected;
- the nameplate;
- Booth (Friday at Kiln, Up Next on).

It passes when:
- the names measure at least 22 pt from AX2 up;
- no name overlaps another name or a card, and no "…" appears anywhere;
- the selection's name is always drawn;
- Booth's band names Now and the next star, clear of the cue sheet;
- the 60 fps budget holds while panning at AX5 (star-map.md, Drawing it at 60fps).

The Mac follows its own text size setting where macOS gives one, by the same table.

## Then

With the gate passed and the VoiceOver walk done, Larger Text goes to Yes for iPhone and iPad in listing.md's table, and the lead publishes the held labels.

## The gate (2026-12-01, night): not yet

At main a53e960, iPhone 17 Pro from L to AX5, iPad at AX3 (ad-m3/build/gate-11/m/ax-*). The default size is unchanged; AX1 passes. Five fixes:
1. **The nameplate at AX5:** it stacks at accessibility sizes (the artwork and chevron on top, the words at full width), and words never break inside themselves.
2. **The docked nameplate:** it docks at the top when the selected star or its name would be within 12 pt of it.
3. **The Wheel's centre readout** is an obstacle for the label pass. **So are the ring's twelve key codes** (2026-12-02, evening, from the Nick pass: a selected star near the rim drew "9BGlasshouse"). It's the same mechanism, at every size, in 1.1. A name that would touch a code takes its star's next placement. Gate: the sample's Keys view with Glasshouse selected, and every star near the rim, at the default size and AX3. **Passes (nickfix-c, 2026-12-02):** Glasshouse sits under its star at the default size and over it at AX3, clear of 9B, and the rim sweep (22 stars at the default size, 19 at AX3) has no name on a code. At AX3, Parking Lot Prom ends about 7 pt from the readout, and that stands: the readout is the selected song's own key and BPM, so "Parking Lot Prom 10B 120" reads truly as one phrase.
4. **Booth's rating star** stays with its last word.
5. **At AX sizes** the view control and the tab bar are obstacles for labels.

The share card's set framed about 70% of its 1.0.1 size at the default size, so the new measurement mustn't move it.
- **The re-gate at main 328f8ad: passes on the map.**
  - The nameplate stacks at accessibility sizes and docks where it covers less.
  - The Wheel's readout is an obstacle; names stay above the view control.
  - The share card's set is back to its gated size: a nameless card keeps no room for names.
  - Booth still to fix: "8 bars" never breaks between the number and its unit, and at accessibility sizes Up Next gives up its last line whole rather than drawing it half inside the fade above the fader.
- **Booth at main e31e308: passes, and with it the whole spec.** "8 bars" holds together. At accessibility sizes Up Next gives up whole lines (the note, then the technique and star) and ends clear of the fade; only the options pass under it. Larger Text waits only on the VoiceOver walk.
- **The card-names gate (2026-12-02, at main 6ad4b04c): the nameplate passes on iOS 26.5.**
  - Docked, the key and BPM ride in the artwork row, so the 44-character title fits at AX5 without scrolling.
  - The 70 scrolls, its words fading over their last 24 pt at the fold, and at the top once scrolled. The system's soft edge drew nothing there on 26.5, so our own fade does it.
  - **Passes on iOS 27.2 too** (ui-ios27/, starhop-shots): the fades match 26.5 at the top and the fold, with no stacking from the system's edge. The nameplate's part of the spec closes.
