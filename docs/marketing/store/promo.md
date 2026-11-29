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
- One file per family: `iap.swift` (the purchases and the retention image), `store.swift` (the store frames and the parts they share: the gold thread, the screen, the caption), `site.swift` (the site's hero sky and social), `look.swift` (the trailer's look board and the in-app nebula mocks).
- The store frames and social read the raw shots from `build/storeshots/raw/` in the main checkout (run.sh finds it from a worktree, or set `PROMO_RAW`).
- `main.swift`: the piece names.
- `run.sh <piece|family|all> [outdir]`: builds against `App/Features/Network/StarMapNebula.swift` and `Packages/StarhopCore/.../KeyPaletteTable.swift` (read, never edited) and renders into `build/promo/` (ignored). Pieces that pass are copied to `docs/marketing/store/promo/`.

```bash
Tools/promo/run.sh iap
```

## Batch 1: the purchases and the retention image

| Piece | File | The picture |
|---|---|---|
| Pro Yearly (1024) | `promo/iap-yearly.png` | **One turn of the Wheel, without the emblem** (redone 2026-11-28 night; before and after in `promo/iap-yearly-sheet.png`). The first version was the Wheel face on, a gold star at its crown, and Nick read it as "almost a religious symbol". Now the Wheel is tipped back and turned, as look-board C shows it, large enough to leave the frame on the right, so it's a place the eye is in, not an object on a plate. The route goes once round the majors from a gold star on the near left: gold is a point on the year, not its crown. Stars vary in brightness and the route has no arrival dots, since evenly spaced beads in a ring are the rosary again. Tried and dropped on the way: the same Wheel from low across its plane, one open turn of a spiral, twelve stars in a loose loop, and a filled-in sky (too close to Lifetime at 60pt). |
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

## Batch 3: the trailer's nebula look board, and the in-app mocks

Four 1920 × 1080 style frames for the trailer, each a camera idea as much as a look (`promo/look-board.png` has all four, labelled):

| Frame | File | The look | The camera |
|---|---|---|---|
| A Deep field | `promo/look-deep.png` | Three cloud layers at three scales (far haze, the bank, near wisps softened as if out of focus), two layers of far stars, a constellation in the middle distance. | A slow push in, the near layer passing the lens first. |
| B The hop | `promo/look-hop.png` | Two stars large, the route between them through a lane of cloud in their colours. | Tracking along the line from star to star. |
| C The Wheel | `promo/look-wheel.png` | The Wheel seen at an angle, its clouds and lines in its plane, the stars round and the near side brighter. | An orbit round the wheel. |
| D The drop | `promo/look-drop.png` | One gold star, the cloud behind it lit warm against the cool sky, its lines reaching out. | A push in on the mix, on the drop. |

- All four use only the app's drawing, so each works in 2.5D (layers moved apart) if Blender isn't a yes; in Blender they're the reference for the volumes and the lights.
- They're for Nick to pick a direction or mix them; the trailer storyboard (batch 4) builds on his pick.

The in-app nebula mocks, with the reasons, are in `docs/design/nebula-moments.md` (pairs in `docs/design/nebula-mocks/`).

## Batch 4: the storyboard sheet and the preview board

- **The storyboard sheet** (`promo/storyboard-sheet.pdf`, US Letter landscape, six pages): four panels a page, each a 16:9 sketch box with its shot number, bars and time, what's on screen, the camera move and the caption, pre-filled from video.md's trailer beat map (14 shots). Every panel is one fixed size on every page (fixed 2026-11-28 night: a long "On screen" line used to shrink its box, so boxes on a page differed; now each box is 326 × 183pt, measured on all six pages). The camera moves are in grey as suggestions. The last two pages are blank for shots Nick adds. It prints, or takes a pencil in any PDF app on the iPad.
- **The App Store preview board** (`promo/preview-board.png`, with each frame as `promo/preview-bar<N>.png` at the iPhone preview's 886 × 1920): video.md's preview beat map as frames, nine of its fourteen bars (the held bars repeat their frame). Each frame is a real screen at 84% under the caption band on the promo sky, as the preview will be, with no gold line. The screens are today's store shots and gate shots standing in for the takes; Booth's two (bars 5 and 7) were gate shots, which are **Nick's real library**, not seed data; that was wrong for anything promotional. They're now "shot pending" panels until the store capture's two preview-booth lines run with `-StarhopDemoStore YES`, and the board re-renders with them. Every take, and everything that ships, comes from the fictional demo library: no real artist or song name.
- The preview stays real app footage throughout (App Review 2.3.4). The nebula is only in the band, never over the screen.

## Batch 5: the title face (for Nick's pick)

Nick on batch 2: "I don't adore the font on the promo titles. That could just be me though, so let's try a couple other versions and compare." Three sheets, one per piece, each with the same caption in four faces at the same apparent size, then at the size people see it:

- `promo/fonts/fonts-store-01.png` and `fonts-store-02.png`: the store frames, and each at a search result's 230px.
- `promo/fonts/fonts-social-cover.png`: the 9:16 cover, and its middle 4:5 as a profile grid shows it.

The four are a two-by-two, so the sheet answers whether it's the serif or the weight he doesn't like:

| | Heavier | Lighter |
|---|---|---|
| **Serif** | A New York Bold (now) | B New York Regular |
| **Sans, the app's own** | C SF Pro Display Semibold | D SF Pro Display Medium |

**My pick is C.** The caption then speaks the same type as the screen under it, so a frame has one voice instead of a serif headline laid over an SF app; that two-voice look is what a template's "premium" headline does. The sky, the nebula and the gold hop carry the identity, and they're ours; the caption's job is to read at 230px, and C reads best there. B is the most elegant up close and the weakest small. D is C, quieter, for a calmer listing.

Tried in the probe and dropped: SF Pro Rounded (too friendly for a tool used in a dark booth) and SF Compact (no different from SF Pro at this size). No outside face: the trendy display serifs are themselves an AI-site tell, and Apple's families are licensed for exactly this.

Once Nick picks, the face goes into visual-system.md, `drawCaption`'s default and `Tools/storeshots/compose.swift`, then the six batch 2 fixes. `Tools/promo/run.sh fonts` rebuilds the sheets (`fonts.swift`; `CaptionFace` in store.swift).

## Status

| Piece | Status |
|---|---|
| Purchases (Yearly, Lifetime, Monthly) | Made 2026-11-28; Yearly redone that night. **Held for Nick.** |
| Retention image (both sizes) | Made 2026-11-28. **Held for Nick.** |
| Store frames 1 and 2 | Made 2026-11-28. **Held for Nick.** |
| Site hero sky | Made 2026-11-28. **Held for Nick.** |
| Social still and cover | Made 2026-11-28. **Held for Nick.** |
| Trailer look board | Made 2026-11-28. **For Nick to pick.** |
| In-app nebula mocks | Made 2026-11-28. Into the 04:00 wave unless Nick objects. |
| Storyboard sheet | Made 2026-11-28; boxes fixed that night. **For Nick to sketch into.** |
| Preview board (iPhone) | Draft 2026-11-28; Booth's bars wait on two demo-library frames. **For Nick.** |
| Title-face sheets | Made 2026-11-28 night. **For Nick to pick** (my pick C, SF Pro Display Semibold). |
| Icon alternatives | Made 2026-11-28 night, in docs/design/icon.md. **For Nick's pick at the cut** (my pick A, Three Stars). |
