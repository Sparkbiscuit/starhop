# The rating mark: one star

**Picked 2026-12-01.** A rating is one star, lit a point at a time: a 4 lights four of its five points, and a 5 is the whole star. Nick, choosing between this (D) and five plain stars (A): "whichever one of those two you would pick, go with that." It replaces the flames everywhere a rating shows or is set. The video has it now. The app takes it with 1.0.1, so the video shows the app as it ships.

![The star at every value](rating-mark/star.png)

Why it isn't the flames, the tally or five stars:
- **The flames** read as emoji. Nick: "the flames are quite AI/vibecode-coded everywhere they appear, including in the video."
- **The tally** that replaced them didn't read in the video. Nick: it "doesn't read as much of anything except weird little vertical lines."
- **Five stars** are "a bit default and plain, but a good backup."

This one is Starhop's: one star per mix, the brand's own thing, and one glyph at every size, so no row and no number.

## The mark

- **The star.** Five points, a little fuller than a regular star (the inner radius half the outer), softly rounded (a round join a fifth of the radius wide). It's centred on its own box, not on its centre of rotation. Star gold.
- **Lighting.** A rating of n lights n points, clockwise from the top. 0 is not rated: every point dim. 5 is the whole star.
- **Unlit points** are `ink3` at 38%: a quiet star, about 1.6:1 on the sheet. Gold against them is about 7:1, so the count reads in greyscale and to every kind of colour vision.
- **Increase Contrast and Differentiate Without Color.** The published accessibility labels claim both. With either setting on, unlit points are drawn as outlines instead: each point's own edge in full `ink3` (4.1:1 on the sheet), 4.5% of the star's width, never under 0.9 pt. Lit points stay solid, so the count is a shape as well as a lightness, and the empty input is plain to see.
- **The seams** between the points are cut, not drawn, so the ground or the sky shows through. They're 3.5% of the star's width, never under 0.75 pt. They keep each point countable, even on a 5.
- **On a row selected in the accent colour** (the Mac's lists), lit points go white and unlit ones white at 35%, as the flames went white.

## Sizes

| Where | The star's width |
|---|---|
| The input: the Jot sheet, the transition editor | 50 pt, leading in the rating row where the five flames started |
| Lists: transition rows, song pages, set rows, Route sheets, Paste Notes' review, Mix check | 14 pt at the default text size, scaling with Dynamic Type (a `@ScaledMetric` relative to `.body`) |
| Booth's Up Next technique line (BoothStyle) | 19.5 pt beside its 20 pt type, 11 pt after the text, centred on the cap height |
| Booth's options | 15 pt |
| The map's edge label (MapEdgeLabel, `.mark` mode) | 11 pt, the star alone with no number. It's narrower than a flame and a digit, so the label-width fixtures (MapFixtures) will move. |

## The input (FlameRating, renamed RatingStar)

- **Setting it.** A tap on a point sets the rating to that point. The targets are five 72° sectors from the star's centre, each reaching 44 pt out, past the tips. A tap on the point that's already the rating clears it to 0, as now.
- **On the Mac,** a click on a point sets it, and the Rating menu sets it from the keyboard.
- **VoiceOver** keeps one adjustable element: "Rated 3 of 5", "Not rated", swipe up or down to change.
- **Motion.** A point lights from the star's middle out to its tip in 0.2 s, easing out, and the star gives a 6% bounce as it takes it. With Reduce Motion the point fades in. The video uses 0.26 s, so the light reads at its size.

## What stays as it is

- **On screen only. 🔥 stays the plain-text format.**
  - Paste Notes reads 🔥 from DJs' own notes.
  - Set sheet exports write one 🔥 a point ("↳ Blend · In G♭ 🔥🔥🔥"), which must still paste back in.
  - So nothing that reads or writes ratings as text changes, and Paste Notes' hint ("Each 🔥 rates the link") stays true.
- **The Live Activity and the widgets** show no rating.
- **web/** is the old prototype, not shipped. It waits for the rebuild.

## Strings that change

- The Mac's Rating menu, `command.rating.flames` ("%lld Flame/Flames"), becomes "%lld of 5", which matches VoiceOver's "Rated 3 of 5". Approved by Nick, 2026-12-01.
- The store description's "your flame ratings" becomes "your ratings" with 1.0.1. 1.0's copy is locked.

## Where

Everywhere `Flames` and `FlameRating` draw today:
- The Jot sheet, the transition editor and transition rows.
- Song pages, set rows, Route sheets and Paste Notes' review.
- Mix check's views, the map's edge labels and Booth.
- The video's Jot sheet and Booth: done, `ratingStar` in `Tools/video/film/ui.swift`. It's the same drawing as `rating-mark/star.swift`.

## How it was chosen

**Round one, 2026-11-30: the tally.** A rating of 1 to 5 was that many pen strokes, and five was the gate (four crossed by a fifth), the mark you'd make in a notebook. It went into the video. Two other ideas were ruled out with it:
- A five-segment level meter read as a dashed line or a progress bar, and EnergyMeter is already bars.
- Pips and a numeral were drawn too (`rating-mark/mocks.swift`, `candidates.png`).

![Round one's candidates](rating-mark/candidates.png)

**Round two, 2026-12-01: after the tally.** Three options, each drawn where the video shows a rating (`rating-mark/options.swift`):
- **A. Five stars, gold filled.** Clear, and the DJ's own scale (rekordbox, Traktor and Apple Music rate tracks in stars), but default.
- **B. Pips.** The sheet already has a key-colour dot beside each song, and a row of dots reads as a page indicator.
- **C. One star and the number** ("★ 4"). Compact, but you read a digit where you'd see stars.

![Round two](rating-mark/options.png)

**Round three, the same day: the star, three more ways** (`rating-mark/options-star.swift`):
- **D. One star, lit point by point.** The pick.
- **E. Hops.** The set points join with gold arcs, as the icon's hop does. At list size it turns into a squiggle, and the dots are B's pips again.
- **F. Lit stars.** A's stars with the icon's light, a hot middle and a soft glow. Glowing gold stars are a mobile game's level score, and in lists it's A.

![Round three](rating-mark/options-star.png)

## The star means the rating, and only the rating (2026-12-01, late night)

The Nick pass on 1.0.1 found a second gold star: the transition header's Star button (a stock SF star, gold when on) sat right above the rating star, and the Song and set rows showed both side by side, meaning different things. Art director's ruling; Nick may overrule:
- **Starred becomes a favourite, drawn as a heart, never gold.** The header's toggle is `heart.fill` in `ink1` when on and `heart` in `ink2` when off (22 pt, the same seam, its replace and bounce kept); the rows show `heart.fill` at 10 pt in `ink2` before the rating star, only when on.
- **The words:** Favorite and Unfavorite in the menu (Photos' pair), Favorite in the rows' VoiceOver. The keys stay (`command.star`, `command.unstar`, `transition.starred`); the values change.
- **No other star glyph** stands for anything but the rating: the Library sort menu's "Starhop Pro…" item loses its `star` icon.

