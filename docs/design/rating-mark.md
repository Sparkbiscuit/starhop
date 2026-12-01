# The rating mark: a tally, not flames

**Proposed 2026-11-30, waiting on Nick.** Nick: "the flames are quite AI/vibecode-coded everywhere they appear, including in the video." A row of gold flame symbols reads as emoji, the stock "hot" rating of a generated app. This replaces them everywhere a rating shows or is set.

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
  - Five slots, one per point, each 44pt wide on touch as today: four upright strokes, 28pt tall, and a fifth that's a lone diagonal in the last slot (the gate's stroke, before it crosses). Unset ones are `ink3` at 45%.
  - A tap on slot n sets n. A tap on the current rating clears it to 0, as before.
  - Saved, a 5 shows as the gate everywhere else.
  - A tap draws the stroke on, foot to top, in 0.15 s. With Reduce Motion it fades in.
- **Unchanged:**
  - VoiceOver still says "Rated 3 of 5" and "Not rated", and the input is still one adjustable element.
  - No strings change.
  - On a selected row in the accent colour (the Mac's lists), the strokes go white, as the flames did.
- **Where:** everywhere `Flames` and `FlameRating` draw today:
  - The Jot sheet, the transition editor and transition rows.
  - Song pages, set rows, Route sheets and Paste Notes.
  - Mix check's views, the map's edge labels, Booth, Booth's Live Activity and widget.
  - The web app.
  - The video's Jot sheet.

The alternative, B, is a five-segment level meter, lit from the left: a mixer's channel meter on its side. It's clean, but at list size it reads as a dashed line or a progress bar.

`rating-mark/mocks.swift` draws the candidates: `swift docs/design/rating-mark/mocks.swift <outdir>`.
