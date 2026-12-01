# The wordmark, final

Round 5b, "One stroke", signed off by Nick on 2026-12-01 as Starhop's permanent wordmark everywhere: the videos, the promotional materials and the app's About ([wordmark.md](../../wordmark.md)). Plain A is retired.

**What it is.** The word in Starhop's face, with A1's r. The r's arm narrows and fades from the word's ink to gold, then passes behind the h. A comet leaves the h's far side, its trail in stardust and its star at rest over the o.

**Made by** `Tools/promo/identity/build.sh 5b`, then `build/identity/round5b --export docs/design/wordmark/final`. `Tools/promo/identity/comet.swift` draws it, and the film compiles that same file, so the end card is the same drawing.

## The files

Every file is a PDF (vector) with a PNG at three times its size, on a clear ground. **Night** is for dark grounds: a white word, the icon's pale gold, a white-hot star. **Day** is for light grounds: the word in 0E1220, and the same star with each gold a step richer.

| File | Size (pt) | Cap height | Baseline above the bottom edge |
|---|---|---|---|
| `starhop-wordmark-night-12pt`, `-day-12pt` | 62.1 × 20.7 | 12 | 3.8 |
| `starhop-wordmark-night-20pt`, `-day-20pt` | 103.6 × 34.6 | 20 | 6.3 |
| `starhop-wordmark-night-32pt`, `-day-32pt` | 165.7 × 55.3 | 32 | 10.1 |
| `starhop-wordmark-night-64pt`, `-day-64pt` | 331.4 × 110.6 | 64 | 20.1 |
| `starhop-wordmark-word-night`, `-word-day` | 103.6 × 27.7 | 20 | 6.3 |

- **The comet's files** come at the cap they're used at. The stardust's grain is drawn a point or so across for that size, so use the nearest file. Scaling one up by half or down by a fifth is fine; beyond that, export the size you need.
- **Small sizes.** Between 10 and 20 pt of cap height the comet is optically sized: the star a little bigger and its middle solid gold, so it reads as a star on light. The 12 pt files are drawn that way; use them from 10 to about 16 pt.
- **The word alone** (`-word-`) is plain outlines and scales freely. Use it only where the cap height is under 10 pt: the comet is left off there, and the r stays this r. It is never plain A.
- **The PDFs keep the light soft.** A PDF keeps a fill's alpha but drops a gradient's, so `comet.swift` draws the star's glow as nested discs and the trail's fade as nested cuts, each a plain fill. Until 2026-12-01's re-export the comet PDFs drew the glow as a flat orange coin (the lead caught it in About); the PNGs were always right.
- **Every file** is 10 units of the face wider than the word on the left, and the word starts at the same place in each. The comet's files are taller only above, for the star and its light.

## Where it goes

- **The app:** About's header (Settings ▸ About, and the Mac's Settings window), at 20 pt of cap height under the icon (docs/design/about-icon), and the iPad sidebar's inline title at 12 pt. Always night: the app is dark everywhere (Nick, 2026-11-17), so the day files ride along as each image set's light variant and nothing draws them. Its accessibility label is "Starhop". Built on main in 0c74d96.
- **The videos:** the end card of the social cut and the trailer, the App Preview's last frame, with the shot (the star leaves the r and brakes to a stop mid-air).
- **Promotion:** the share card, the site's header (12px, `site/img/starhop@2x.png` and `@3x`), the social cover, the store art. Each goes to Nick before it goes anywhere.
- **Everywhere else it can go.** Nick: "Ideally, the comet goes everywhere it possibly can." Reach for the word alone only under 10 pt.
