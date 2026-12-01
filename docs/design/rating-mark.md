# The rating mark: a tally, not flames

**2026-12-01: the tally is out.** Nick, on seeing it in the video: it "doesn't read as much of anything except weird little vertical lines". Three options went to him, each drawn where the video shows it (the Jot sheet, Booth's line, a song page's saved transitions):

![Three options](rating-mark/options.png)

- **A. Stars** (the pick put to Nick). Five stars to set it, gold filled, unset ones hollow (a shape, not only a colour). Lists and Booth show the stars it earned. It's the DJ's own scale: rekordbox, Traktor and Apple Music rate tracks in stars. Starhop's star has a fuller body than a regular star (inner radius half the outer) and softly rounded points.
- **B. Pips.** Five dots, lit from the left, unset ones rings. Ruled against: the sheet already has a key-colour dot beside each song, and a row of dots reads as a page indicator.
- **C. One star and the number.** The same five stars to set it; lists and Booth show "★ 4". Compact, but a digit is read where stars are seen.

**Round two, the same day.** Nick: the stars are "a bit default and plain, but a good backup. Is there anything else we can do with the star concept?"

![The star, three more ways](rating-mark/options-star.png)

- **D. One star, lit point by point** (the pick put to Nick). One star per mix; a rating lights that many of its five points, clockwise from the top, and a 5 is the whole star. The star is always whole: unlit points are dim, and hairline seams in the ground's own dark keep each point countable. It's one glyph at every size, so lists, Booth and the map's edge label all take it without a number. In the video the points light on the build's beats. As the input, a tap on a point sets the rating to that point; VoiceOver stays one adjustable element.
- **E. Hops.** The set points join with gold arcs, as the icon's hop does. At list size it turns into a squiggle, and the dots are B's pips again.
- **F. Lit stars.** A's stars with the icon's light: a hot middle and a soft glow. Prettier in the sheet, but glowing gold stars are a mobile game's level score, and in lists it's A.

Whichever Nick picks replaces the flames in the app too, so the video shows the app as it ships. `rating-mark/options.swift` draws the board. The tally write-up below stays as the record of what was tried.

**Proposed 2026-11-30, superseded 2026-12-01.** Nick: "the flames are quite AI/vibecode-coded everywhere they appear, including in the video." A row of gold flame symbols reads as emoji, the stock "hot" rating of a generated app. This replaces them everywhere a rating shows or is set.

![The candidates in context](rating-mark/candidates.png)

## The pick: a tally

A rating of 1 to 5 is that many strokes, jotted. Five is the gate: four strokes crossed by a fifth. It's the mark you'd make in a notebook, and the sheet that sets it is called Jot.

- **The stroke** is a pen line: even in width, round at both ends, leaning 3° forward. Star gold, as the flames were. (A taper, the map's line, was tried: at the input's size it read as a row of matchsticks.)
- **Sizes:**

  | Where | Height | Stroke width | Spacing |
  |---|---|---|---|
  | Lists | 12 to 15pt (`.caption`, scaled) | 14% of the height, never under 1.4pt | 42% of the height between strokes |
  | The input | 26pt | as above | as above |

- **The input** (FlameRating, renamed RatingTally):
  - Five slots, one per point, each a 44pt target on touch as today: four upright strokes, 28pt tall, and a fifth that's a lone diagonal in the last slot (the gate's stroke, before it crosses).
  - Unset slots are a different shape, not only a different colour: a dot where the stroke's foot will be, in `ink3` (3:1 or more on the sheet). The published accessibility labels claim Differentiate Without Color Alone and Sufficient Contrast, so gold against grey alone won't do.
  - A tap on slot n sets n. A tap on the current rating clears it to 0, as before.
  - Saved, a 5 shows as the gate everywhere else.
  - A tap draws the stroke on, foot to top, in 0.15 s. With Reduce Motion it fades in.
- **The map's edge label** (MapEdgeLabel, `.mark` mode) shows the tally alone at its 11pt, with no number: four strokes are about as wide as a flame and a digit. The map's label-width fixtures (MapFixtures) will move.
- **Booth** has its own size (BoothStyle), 18pt on Up Next's technique line and 15pt in the options.
- **On screen only. 🔥 stays the plain-text format.** Paste Notes reads 🔥 from DJs' own notes, and set sheet exports write one 🔥 a point ("↳ Blend · In G♭ 🔥🔥🔥"), which must still paste back in. So nothing that reads or writes ratings as text changes, and Paste Notes' hint ("Each 🔥 rates the link") stays true.
- **Strings that change** (new ones go to Nick):
  - The Mac's Rating menu, `command.rating.flames` ("%lld Flame/Flames"), becomes "%lld of 5", which matches VoiceOver's "Rated 3 of 5".
  - The store description's "your flame ratings" becomes "your ratings" with 1.0.1 (1.0's copy is locked).
- **Unchanged:**
  - VoiceOver still says "Rated 3 of 5" and "Not rated", and the input is still one adjustable element.
  - On a selected row in the accent colour (the Mac's lists), the strokes go white, as the flames did.
- **Where:** everywhere `Flames` and `FlameRating` draw today:
  - The Jot sheet, the transition editor and transition rows.
  - Song pages, set rows, Route sheets and Paste Notes' review.
  - Mix check's views, the map's edge labels and Booth.
  - The video's Jot sheet.
  - Not the Live Activity or the widgets, which show no rating. web/ is the old prototype, not shipped; it waits for the rebuild.

The alternative, B, is a five-segment level meter, lit from the left: a mixer's channel meter on its side. It's ruled out:
- At list size it reads as a dashed line or a progress bar.
- EnergyMeter is already bars, and energy and rating sit side by side on song and transition rows.

`rating-mark/mocks.swift` draws the candidates: `swift docs/design/rating-mark/mocks.swift <outdir>`.
