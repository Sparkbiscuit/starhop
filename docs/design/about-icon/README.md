# About's icon

Nick, 2026-12-01, on About's header: "the three star thing above it is a relic, replace with some version of the app's icon please (consult art director)". The art director's call: **the icon itself**, the tile as the system draws it, over the wordmark. It's the shape people tap on the home screen and see in the store, and the lockup everywhere else is the icon beside the mark, so About stacks the same two.

**The files** (made by Icon Composer's `ictool` from `App/Resources/AppIcon.icon`, the Default rendition; the icon has no separate dark rendition):
- `about-icon-ios@2x.png`, `@3x`: iPhone and iPad, the iOS tile.
- `about-icon-mac@1x.png`, `@2x`: the Mac, the macOS tile.

Each is exported at 80 pt, full-bleed (the tile fills the image; only its corners are clear), so it can grow with the text. They are bitmaps because the icon's art is.

**The layout**, at the wordmark's 20 pt of cap height:
- The tile is **60 × 60 pt**, centred over the wordmark's file.
- **18 pt** from the tile's bottom edge to the wordmark's cap top. The comet's star rises about 4 pt above the cap top, its light about 8, right under the tile's lower right corner. 18 keeps that light clear. At 14 it nearly touches.
- Both scale with the wordmark (the same @ScaledMetric factor): the tile is 3 times the cap height up to 80 pt, and the gap 0.9 times the cap height with no cap, so the star's light stays clear at the largest sizes.
- No shadow, border or glow of our own. It's decorative to VoiceOver; the wordmark already says "Starhop".

`about-header-mock.png` compares 60 at 18, 60 at 14, 72 at 18 and 52 at 16, night over day. The first is the pick.
