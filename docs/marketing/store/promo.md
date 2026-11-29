# Promo: the bar, the kit, the pieces

Written 2026-11-28 by the art director, for Nick's rulings at 20:50. **Nothing in this file goes into App Store Connect or out anywhere until Nick has seen it.** Each piece's status is in the table at the end.

## The bar

Promo looks like the app at its best, not like a generated picture. In practice:

- **Drawn by the app's own code.** The nebula is the app's NebulaRenderer and the colours are the app's key palette, compiled unchanged. The stars, the lines and the far stars are ports of the Star Map's drawing (StarMapRenderer.swift and StarField.swift): the bloom, the white-hot core, the four hairline spikes on first-magnitude stars, the route's three halo strokes, its taper and its arrival dot. If a picture needs something the app doesn't draw, it doesn't get it.
- **Nebula behind, a little more than the app.** The clouds sit round the stars in their keys' colours, as in the app, turned up enough to read in a still. Never a texture laid on top, never a lens flare, never a glow round text.
- **Gold is the app's gold (#F7B83D) and means "Pro" or "the hop".** One gold star per picture at most. The routes are in their keys' colours, as the app draws a saved route; gold is never a uniform neon stroke.
- **Depth from the app's means only:** far stars, cloud density, magnitude and a soft vignette. No bevels, no gradients on shapes, no 3D text.
- **No text inside the art** for anything the store captions (purchases, the retention image, events). Where words are ours (store frames, site, social), they're New York Bold on night, as visual-system.md has it.
- **Checked at use size.** Each piece is gated at full size and at the size people see it (60pt for a purchase, a phone's width for social).

## The kit

`Tools/promo/` is a small Swift program that renders every piece, so a change to the app's look is one rebuild away.

- `kit.swift`: the drawing (stars, lines, routes, nebula, far stars, vignette) and `writePNG`, which flattens onto night as RGB with no alpha.
- One file per family: `iap.swift` (the purchases and the retention image), `store.swift` (the store frames and the parts they share: the gold thread, the screen, the caption), `site.swift` (the site's hero sky and social).
- The store frames and social read the raw shots from `build/storeshots/raw/` in the main checkout (run.sh finds it from a worktree, or set `PROMO_RAW`).
- `main.swift`: the piece names.
- `run.sh <piece|family|all> [outdir]`: builds against `App/Features/Network/StarMapNebula.swift` and `Packages/StarhopCore/.../KeyPaletteTable.swift` (read, never edited) and renders into `build/promo/` (ignored). Pieces that pass are copied to `docs/marketing/store/promo/`.

```bash
Tools/promo/run.sh iap
```

## Batch 1: the purchases and the retention image

| Piece | File | The picture |
|---|---|---|
| Pro Yearly (1024) | `promo/iap-yearly.png` | **One turn of the wheel.** The 24 keys as the Wheel lays them out, each in its cloud with the hub quiet. A route runs once round the twelve majors in their colours and starts and ends at a gold first-magnitude star at the top. |
| Pro Lifetime (1024) | `promo/iap-lifetime.png` | **The road that doesn't end.** A sky of small constellations with one long route across it, entering bottom left and leaving top right, a gold star partway. |
| Pro Monthly (1024) | `promo/iap-monthly.png` | **One hop.** 8A to a gold star, large, with their clouds between. |
| Retention (3840 × 2160, 5244 × 2950) | `promo/retention-3840.png`, `promo/retention-5244.png` | **Your sky, waiting.** Eight stars and their saved lines in key colours, in their clouds, composed in the middle so either shape crops cleanly. Nothing gold: gold is for buying, not leaving. |

- At 120px the three purchases read as three shapes: a ring, a road, a hop. None reads as the icon, and none is a screenshot (Apple's rules for purchase art).
- All are RGB with no alpha and square corners.

## Batch 2: store frames, the site's hero, social

| Piece | File | What changed from what we had |
|---|---|---|
| Store frame 1, the sky (1206 × 2622) | `promo/store-01-sky.png` | The flat ground and dots become the promo sky: far stars and the app's nebula in the screens' key colours, in the margins and the band above the screen. The hop is drawn in the route's light (halo and core) instead of a flat stroke, and its star is the app's own first-magnitude star in gold. |
| Store frame 2, the route | `promo/store-02-route.png` | The same. The sky is one panorama cut into frames, so the clouds and the hop run on from frame 1 into frame 2. The Pro tag is the plain serif word (no capsule), as visual-system.md already says. |
| Site hero sky (2400 × 1250) | `promo/site-sky-wide.png`, with `promo/site-hero-preview.png` showing the page's words over it | The real Star Map (the sky banner) over its own nebula: the clouds sit on the chart's clusters in their colours, so it reads as the map's. Same name and size as `site/img/sky-wide.png`. |
| Social still (1080 × 1350) | `promo/social-still.png` | The route frame bigger, the caption over it, one gold hop. No Pro tag off the store. |
| Social cover (1080 × 1920) | `promo/social-cover.png` | The same post as a 9:16 cover: caption and route inside the middle 1080 × 1350 (what a grid shows), "Starhop" small above it. |

- The store frames' changes to visual-system.md (the sky, the hop's light, the app star in place of the eight-point star) go into that doc and the pipeline once Nick passes these.
- Frames 3 to 10 follow the same panorama once he has; the cloud list and the hop's segments extend in `store.swift`.

## Still to come (by Sunday morning)

- Batch 3: the nebula look board for the trailer (three or four 1920 × 1080 frames) and the in-app nebula mocks.
- Batch 4: the storyboard sheet for Nick, and the App Store preview boards from video.md.

## Status

| Piece | Status |
|---|---|
| Purchases (Yearly, Lifetime, Monthly) | Made 2026-11-28. **Held for Nick.** |
| Retention image (both sizes) | Made 2026-11-28. **Held for Nick.** |
| Store frames 1 and 2 | Made 2026-11-28. **Held for Nick.** |
| Site hero sky | Made 2026-11-28. **Held for Nick.** |
| Social still and cover | Made 2026-11-28. **Held for Nick.** |
