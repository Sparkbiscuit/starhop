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
| Social cover (1080 × 1920) | `promo/social-cover.png` | The same post as a 9:16 cover: caption and route inside the middle 1080 × 1350 (what a grid shows), plain A small above it (the logo, never the name alone). At the reshoot (with the truncated labels, ad-handoff.md 1 and 2), the screen goes on the sky with no phone body or status bar, as the store frames sit the window on the night: the lead, 2026-11-29, holding the still to Nick's rule for social video. |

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

### Round 2: C with a little of A (Nick's ask)

Nick on the sheets: "If there was a way to take C, but stylize the text to just slightly be more like A, that'd be phenomenal." Three sheets, the same three pieces: `promo/fonts/fonts2-store-01.png`, `fonts2-store-02.png` and `fonts2-social-cover.png`. Each shows A and C as they were, then C carrying a little of A three ways, every one on SF Pro's own axes (weight, width, optical size), so it stays the app's own type:

- **C1, denser:** weight 690 (between Semibold and Bold), set tight (tracking -2.4%, leading 1.0). A's colour on the page.
- **C2, with New York's contrast:** Medium, drawn across 3% of an em so the stems gain weight and the bars don't. That's a broad nib's vertical stress, New York's contrast in a sans. The tracking gives the width back.
- **C3, all three, lightly:** weight 560, width 94, the stress at 2.6%, leading 1.03.

**My pick is C3.** At full size it's the nearest to A's density and warmth, and it's still plainly the app's SF. At 230px it reads as well as C. C1 is the safe step, a heavier Apple headline. C2 alone is a little wide. A narrower cut on its own (width 91) was tried and dropped: beside C it was hard to tell apart.

The custom wordmark Nick asked about comes next, in the identity exploration. If one direction's hand suits the captions, they can share it then.

### Round 3: Starhop's own face (Nick's ask)

Nick on round 2: "C3 would be good if it was less 'jumbled-looking' and had just a bit more of the serif-y elements from New York." Then: "I like the idea of a custom font." So round 3 is Starhop Display, a display face drawn for us from nothing (docs/design/face.md), on the same three sheets: `promo/fonts/fonts3-store-01.png`, `fonts3-store-02.png` and `fonts3-social-cover.png`. Each shows A and C3 as they were, then the face in its three finishes:

- **S1, Flare:** the stems widen into their ends, as if carved.
- **S2, Wedge:** New York's serifs cut down to small bracketed wedges.
- **S3, Cut:** plain stems; New York only in the angled cuts of the terminals.

All three share one skeleton: SF's plain proportions and open shapes, New York's vertical stress, upright terminal cuts, slanted t and tail-flicked y. C3's unevenness came from pushing SF where it isn't drawn to go (weight, width and a sideways smear at once), which closes some gaps more than others. This face is spaced by area for display and kerned for the caption pairs, so the rhythm is even.

**My pick is S2, Wedge.** It's the one where the New York Nick asked for is still visible at caption size (the F, i, n, d and h all show their spurs), and it stays clean. S1 is the quieter alternative: more elegant up close, but at caption size it reads close to a plain humanist sans. S3 is nearest to C3 and the least ours. At 230px the three read alike; the face's identity there is its rhythm, which all three share.

### Round 4: three directions, each on one rule (Nick's ask)

Nick on round 3: "None of them look fantastic. Perhaps the art director can be given a bit more leeway, to make a font that fits our aesthetic without looking weirdly disjointed." The lead's brief: no longer held to New York's cues; one construction logic through every letter; it has to hold at 230px.

**Why round 3 read disjointed** (diagnosed at full size beside A): three logics in one letter. A broad nib's stress sat on a humanist sans skeleton with narrow, pinched bowls; joins thinned hard into the stems, so bowls looked stuck on rather than grown (d, p, a); terminals were cut near-upright as in New York, so a, s, e and c ended in slabs heavier than the curves they finished; and the t's slant and the y's flick were serif gestures in a sans. Each letter was reasonable alone, and the line still lumped.

So round 4 changes the method as well as the look. The letters are built by contour rather than by a pen: every round is the band between two superellipses, so its thickness at every angle follows from two numbers the whole face shares; a join thins because the bowl's outer curve leaves the stem through its middle, the same way in b, d, p, q, a, g, n, m, h, u and r; and every terminal in a face (c, e, r, f, j, g, t, a, s) is cut by `cut_end` on that face's one rule. Drawn from nothing, as before: no Apple outline, no OFL face (a face of our own outright needed no download, and the OFL faces that would suit, such as Jost or Instrument Serif, are already common on the web).

The sheet is `promo/fonts/fonts4-store-01.png`: store frame 1 in A and the three directions, each frame at search size with the wordmark at a nav bar's size beside it, then the wordmark large.

- **D1, Orbit:** built from the circle and the line. Every round is the same near-circle, the stroke monoline (the rounds' tops 13% lighter so they look even), every terminal cut along a radius, every diagonal meeting in a point, a single-storey a. The lineage is the geometric sans that went to the Moon on Apollo 11's plaque; ours is set wider and heavier, for a headline on the nebula.
- **D2, Vega:** built on the squircle, the curve of the icon and every card in the app. Rounds are superellipses, terminals level cuts, diagonals end in a short flat, a two-storey a and a hooked t. The quietest of the three and the nearest to the app's own type.
- **D3, Atlas:** a serif. Rounds carry a strong vertical stress, stems end in bracketed slab serifs, and every open round ends in a ball: the stars of the face, the same round as the i's dot and the period. The s takes upright beaks instead (balls made it a dollar sign). The plate lettering of a star atlas, in a heavier display cut.

**My pick is D1, Orbit.** It's the only one of the three whose one rule you can see from across the room: circles beside straight lines, in every letter. That fits Starhop's sky (orbits, not ornament), it sits beside the app's SF without arguing, and at 230px it's the strongest of ours, close to A's weight. As the wordmark, the round a beside the o and p gives "Starhop" a rhythm no other direction has. Vega is the safe alternative: clean, but on its own it could be anyone's. Atlas is the closest to A in spirit, more ours and more of a star atlas, but at search size its hairlines thin out where A's don't, and Nick moved away from A once already.

Each direction is lowercase, H, S, Y, the period and the comma for now: enough for this frame and the wordmark. The pick gets the rest (capitals, figures, punctuation, kerning) before anything uses it, and the wordmark and icon identity work starts from it.

### Round 5: D2 three ways, one move each (Nick's ask)

Nick on round 4: "None of the 3 title faces are good, we need to keep going. D2 is closest to ok, but not there yet." The sheet is `promo/fonts/fonts5-store-01.png`: A and D2 as they were, then D2 three ways (E1 to E3), each with store frame 1 at full size and at search size and the wordmark, and a last row showing the finish all three share.

**What keeps D2 from there** (seen at full size beside SF Pro and A):

- **It reads as the system font, slightly off.** Its skeleton is SF's (open apertures, a two-storey a, plain proportions) and its grammar is DIN's (level-cut ends, squarish rounds, flat-ended diagonals). Every choice is sound and none of them is ours, so the whole could be anyone's. The lead's guess was right.
- **It wasn't finished.** At display size its bowls bit into their stems (sharp inner corners in n, m, h, d, p, q and a), the t's foot had a slit in it and the j's tail had a sliver for a counter.
- **Its weight and spacing are sound, but light for the frame.** It's about SF Semibold, spaced normally: a step lighter than A on the nebula.

**The three**, each on D2 finished (bowls meet their stems smoothly; the t's foot and the j's tail are real curves, and the j tucks under its neighbour):

- **E1, Sheared:** every end is cut on one slant, the t's top's, instead of level: one blade's angle through the S, t, a, r, c, e, s, f, g and j, leaning forward like a hop. Character, by one rule.
- **E2, Round a:** the a is single-storey, built like the o, d and q. Character in one letter: Starhop's a answers its o.
- **E3, Display:** stems 15% heavier and spaced tighter, so the caption holds the frame the way A does. Presence, with no new shapes.

**My pick is E1, Sheared.** It's the only one that gives Vega something of its own you can name ("every end on the t's slant") without adding a second logic. The wordmark's S, t, a and r all carry it, and at caption size it reads as drawn rather than as the system font. E3 says whether weight was the gap: if Nick likes its colour, the shear goes on at E3's weight next. E2 is the friendliest, and the nearest to a geometric sans off the web.

Tried and not shown (`r5.TRIED`): the squircle pushed (from an exponent of 3.1 up it turns into the stock sci-fi face, the space cliché), stroke contrast (industrial), 90% width (a condensed DIN, more generic, not less) and gentler shears (14 and 18 degrees, too close to level to read as a move). At 230px all five read alike but for weight; E3 is the nearest to A there.

### Round 6: the three in one, nudged toward SF (Nick's ask)

Nick on round 5: "If all of the round 5 typefaces were combined and also slightly closer to sf pro and ny bold, we could have a winner (but more sf than ny)". The sheet is `promo/fonts/fonts6-store-01.png`. It shows A and E1 to E3 for reference, then F1 and F2: the three in one, at two distances toward SF. Each has store frame 1 at full size, at search size and as the wordmark. A last row puts E1's "select" beside F2's.

**The face.** It combines E1's shear on every end, E2's single-storey a, and E3's weight and spacing. It then moves toward SF Pro (Semibold to Bold) by numbers measured from rendered glyphs. No Apple outline is traced, edited or blended; every letter is still drawn from our own contours.
- The rounds are less square (the o's exponent from 2.7 toward SF's 2.2).
- The n and the s are wider, and the round a narrower.
- The bars sit a little thinner than the stems: SF's ratio with a touch of New York Bold's contrast.
- There is slightly more room between letters.

F1 goes 30% of the way and F2 60%.

**One change to E1's shear, and why.** Under one blade the e couldn't open. Its lower end was cut along the stroke rather than across it, so the tip always landed under the bar: E1's e measured 0.03 x-heights open, against SF's 0.13. Now an end on the lower right leans the other way. The e's and the c's lower ends are cut across the stroke, and both open about as far as SF's. Every other end (the S, the t's top, the a, r, s, f and j) keeps E1's blade. The bottom row shows the difference.

**And the spacing.** At E3's tightness v, w, x and y ran into each other, and the c's tips nearly touched the next letter. Now no letter's ink comes closer than 10 units to its edge.

**My pick is F2.** Since round 2 Nick has been steering toward SF. At 60% the rounds settle and the caption reads as finished type, while the shear, the round a and the weight keep it ours. Beside SF it's plainly a different face. F1 keeps more of the squircle, the link to the icon, if Nick would rather it stay further from SF. The two are one face, one setting apart, so his pick finishes it.

Tried and not shown (`r6.TRIED`):
- The three combined with no move toward SF. Its e is shut, which is why the change above was needed.
- F2 under E1's single blade, with its e opened as far as that blade allows: about 0.06 x-heights, ending in a needle tip.

**After the pick.** The face has only what the captions use: lowercase, H, S and Y, the comma and the period. Before it goes into anything else, it needs the remaining capitals, the figures and the punctuation, drawn by the same rules and proofed the same way.

### The finished face: Starhop Semibold

Nick picked F2 ("F2 is perfect. Let's carry it forward."). It's now a whole face: every capital, the figures and the punctuation, drawn by F2's rules (docs/design/face.md, "The finished face"). The sheet is `promo/fonts/face-starhop.png`. It shows the character set, store frames 1 and 2 set in it, and eight of the store's captions.

- **The capitals** take the lowercase's parts at cap height. The C, G, J and S end on the slant, and B, D, P and R share one bowl, flat off the stem and then F2's round.
- **The figures** sit at cap height, a touch lighter than the capitals, spaced so a number like 2026.11.29 or 128 BPM reads evenly.
- **The marks** cover what the store, the site and the trailer's titles use: quotes curly and straight, three dashes, brackets, arrows, the middle dot, %, $, & and @.

Proofed at 300 to 600 points glyph by glyph, then in the captions. Fixed on the way: A's counter (it was closing at this weight), Q's tail, slivers left beside the 2's, the 3's and the ?'s ends, the 1's flag, the 5's joint, the 2's foot, the & and the @ (both redrawn), and figures spaced too tight.

Not yet in it: accents, ©, ™. Next: fold it in where the captions are drawn (visual-system.md, drawCaption, and the store compositor after telling the lead), then Frame B.

## Look-dev: the trailer's nebula in Blender (2026-11-28 night)

Look-dev only, as agreed: no shot production before Nick's storyboard. `Tools/promo/blender/lookdev.py` builds looks A and D from the look board as real volumes in Nick's Blender (5.3, headless, on the M2 Max's GPU). `Tools/promo/run.sh lookdev` draws the sheet, `promo/lookdev-sheet.png`: each flat look beside its volume, with what a frame costs, and four frames of a push in.

- **What Blender adds:** depth, and stars that light the cloud from inside, so each sits in its own light the way the app's stars sit in their bloom. On a push in the near wisps pass the lens out of focus, which the 2.5D fallback can only fake with blurred layers.
- **How it's built:** three clouds at three scales (far haze, the bank, near wisps), each fractal noise warped by a second noise so it billows, held to a soft slab so it reads as a bank and not a fog, coloured along its length by the key colours (KeyPaletteTable's A ring) and glowing a little on its own. A point light in each star in its key colour; the star white-hot to its colour at the limb; the lines thin emissive curves in the key colour; far stars in the sky; bloom and a soft vignette in the compositor; AgX for the highlights. Every value is a `--set` override, so a variant is a re-run.
- **Cost per frame:** Cycles 960 × 540 at 64 samples, 27.7s; EEVEE at the same size, 6.1s; Cycles 1920 × 1080 at 32 samples, 47.3s, 2.1 MB as PNG. Twenty seconds of nebula (480 frames) is about 6 hours of Cycles at 1080p, overnight, and about 1 GB; EEVEE does it in under an hour, softer (its volumes lose the fine structure and some of the light round the stars). Plan: Cycles for the shots that hold on the nebula, EEVEE for anything quick or behind app footage.
- **The push in** (`promo/lookdev-push-in.mp4`, 2 seconds at 640 × 360): Cycles at 24 samples, 6.1s a frame; EEVEE 0.75s. The near wisps pass soft, the constellation grows without its lines shimmering, and the cloud doesn't crawl: on the last two frames, where the camera has nearly stopped, the difference at ten times gain is only the lines' sub-pixel shift. The per-frame denoiser holds at these samples.
- **For production:** the far stars go in their own pass, sharp. The depth of field that softens the near wisps also blurs the sky's stars into dots at 1080p. The volume also reads heavier and bluer than the board; grade it toward the board's restraint (less density, more of the teal) once Nick has picked his looks.
- **video.md's trailer rules predate this.** They say one 3D move only (the Duo folding) and no glows. Nick's yes to Blender and "real camera work" (21:05) changes the first; his storyboard settles how far. The bloom here is the stars' own, as the app draws them, not a lens effect, and there are no flares or leaks. video.md is rewritten with the storyboard.
- **C, the Wheel, doesn't pass yet** (`wheel` in the script, eight variants). Seen whole, the ring of evenly spaced white stars with its ring line reads as a rosary or an orbit diagram; framed close on an arc, the cloud becomes a smooth rainbow tube, an RGB gaming ring, not a nebula. Next time: the wheel's colour as broad billows like A's bank, desaturated toward the night and lying under the stars rather than threading them, stars only where a song is, and no ring line. Or the trailer's Keys bars use the app's own Keys screen, as the beat map already says.
- **Not yet tried:** B, the hop, tracking along the line. It waits on which looks the storyboard keeps.
- **Fixed on the way:** the first gold star (D) came out as a sunburst, eight even gold rays from a centred star; Nick read radial gold as religious twice. D now has five uneven lines, most leaving one side, the star off centre, and the cloud behind it warm.

## Storyboards v3 (2026-11-29): the words straight on the picture

Nick on v2, the second time he's said it: "having the caption text on the weird black background is so strange and gross... Put the text directly on the background or do some very subtle drop shadow thing. This looks like a powerpoint for no reason." `storyboard/trailer-v3.pdf`, `social-v3.pdf`, `app-preview-v3.pdf`; v2 is in git history. Everything else in v2 stands (below).

- **No backing behind any caption, in any frame.** The soft dark glow is gone. The only help is a drop shadow: soft, faint (40%), a few pixels down. Every frame checked at full size and at phone size; each reads with no box.
- **The App Preview's screens float on the app's own nebula** (`Tools/promo/preview-sky.swift`, the Star Map's NebulaRenderer in a ring of key colours, kept dark), at 82% of the frame with even margins and a soft shadow under them. Each caption sits on that sky above its screen. v2 sat them on flat black above a shrunken screen, the slide look Nick named. The Star Map itself stays full bleed, its caption in its own sky.
- **The trailer's request beat** (bars 17 to 18): the caption moves up into clear sky, between the Request bar and the stars, since the lit path now runs through the lower fifth.
- The boards' size tags sit under each frame on the page, not on the picture.
- **Open, before any App Preview is uploaded:** whether the floating screens on the app's nebula sit within App Review 2.3.4 (the lead, 2026-11-29: keep them for now; 1.0 goes to review without a preview). If the call is full bleed, a dense screen (song page, set, Booth) goes without a caption rather than get a box.

## Storyboards v2 (2026-11-29): sell it to someone scrolling

Nick on the merged boards: no text on black bars, the picture fills the frame; far too abstract, more of the app; the drop has to show what the app is for; clear to someone who has never heard of Starhop, at a glance. And: make more of the calls. These boards make them. `storyboard/trailer-v2.pdf`, `social-v2.pdf`, `app-preview-v2.pdf`; the merged boards are in git history.

- **The spine.** A DJ's question in the first second ("What do you play next?"), the app's answer (Try Next, with its reasons), a mix played, then saved in seconds. **The drop is the save:** the gold hop snaps between two stars and the Saved card lands with five flames. It reads with the sound off. After the drop, what the map does with what you saved: the whole map, a request found across it, Booth mid-set, a set checked. One idea a beat, one caption at a time.
- **Pieces of the app in the galaxy.** Drawn from the demo store's own screens and words, floating as glass (`Tools/promo/storyboard/frames.py`): the song card, Try Next, Jot a Transition with its Relative and flames, Saved, Booth's Request and "Path to Tidewater, 4 hops", Booth's big Now and Up Next with cue points and Mixed In, a set's mix chips ("Key +1 · ≈+0.9%"). Names on the stars, with key chips where the key is the point: the route to the request steps 12A, 11A, 10A, 9A, 8A. Never a phone, never a screenshot in the ads.
- **The cast**, all the demo library's: Velvet Static (12A, 127) into Dovetail (12B, 128), the note "Swap the hats first, then the bass on the drop"; the request Tidewater, by Last Tram Home, Low Orbit and Glasshouse; the set Friday at Kiln. The lead's example pair named two real songs, so it isn't used.
- **Captions on the picture.** Big, in Starhop Semibold, with a soft dark glow shaped to the words and gone at its edge, never a band. 16:9: the lower fifth. 9:16: just under the apps' top bar; the bottom fifth and the right edge stay clear for their buttons, a rule, not black. App Preview: only where the screen is clear of its own text. The Jot sheet's empty half (the keyboard down), the sky's own top. Where a screen has no clear area (the song page, One Song, Find a Path, Booth, a set), the status bar goes and the screen sits a tenth smaller on the bottom edge, on its own background, and the caption takes the clear top, well above the nav buttons, Booth's End and its clock. A flat colour where the screen's edges are flat; One Song's blurred sky is carried outward from its own edges, so there's no seam. No bands.
- **The App Preview** is the clearest of the three: the app itself, full screen. Save a mix (Jot), know what's next (a song page and Mixes Into), the drop on the whole Star Map, then One Song, Find a Path (Pro), Booth (Pro), a set, and Starhop with "Know what to play next". No 3D lift-off; the ring-out is a straight pull back on the sky.

| Trailer, 16:9, 52 s | |
|---|---|
| 1 to 2 | Hook: Velvet Static's card beside its star. "What do you play next?" |
| 3 to 4 | Try Next, three songs and how well. "See what fits, and why" |
| 5 to 8 | Dovetail picked, the mix check on the line; then the blend runs along it |
| 9 to 12 | Jot: typed, filled, flames, five flames and Save glowing. "Save it in seconds" |
| 13, the drop | Saved: the gold hop snaps, the card lands. "Never lose a mix that worked" |
| 14 to 16 | Pull back into the whole map, names on the stars. "Your transitions, mapped" |
| 17 to 18 | Request Tidewater; the path lights, keys stepping down. "Find the way to any request" |
| 19 to 20 | Booth, then Mixed In. "Your next mix, mid-set" |
| 21 to 22 | Friday at Kiln lifts out; every mix checked. "Plan the set, check every mix" |
| 23 to 28 | Orbit ("On iPhone, iPad and Mac, in sync": sync ships in 1.0), rise, A5's sign-off (bar 26), then the end card (bar 27): plain A (One hop, Starhop, "Know what to play next"), the badge, "Free to start, on iPhone, iPad and Mac" |

| Social, 9:16, 23.8 s | |
|---|---|
| 0 s | Jot, flames filling. "Never lose a mix that worked" |
| 1.9 s, the drop | Saved |
| 3.8 s | Pull back into the map. "Your transitions, mapped" |
| 7.6 s | Try Next. "Know what to play next" |
| 9.5 s, the vocal | Request, then the path. "Find the way to any request" |
| 13.3 s | Booth, then Mixed In on the fill. "Your next mix, mid-set" |
| 17.1 s, the button | A5's sign-off; at 19.0 s the end card, plain A, "Free to start, on iPhone, iPad and Mac" under the badge |

**The lead's fixes (2026-11-29):** every App Preview caption in clear space (above); the trailer's bar 23 says sync; both end cards say "Free to start" under the badge, Apple's clear space kept (a quarter of the badge's height above, half below). The Jot sheet with the keyboard down is a real demo capture now (`Tools/promo/storyboard/shots.txt`).

**Open:** Jot's Saved state (Save turned to a checkmark, for half a second) needs one tap on the shots simulator, and Claude's access to it hasn't been granted; bar 9 shows the tap on Save until then. The ads' Booth and Pro features aren't marked "(Pro)"; only the App Preview needs that, as App Review asks. **For the lead, then Nick; Eevee previews after his yes, with the full key-wheel wash.**

## Status

| Piece | Status |
|---|---|
| Purchases (Yearly, Lifetime, Monthly) | Made 2026-11-28; Yearly redone that night. **Held for Nick.** |
| Retention image (both sizes) | Made 2026-11-28. **Held for Nick.** |
| Store frames 1 and 2 | Made 2026-11-28. **Held for Nick.** |
| Site hero sky | Made 2026-11-28. **Held for Nick.** |
| Social still and cover | Made 2026-11-28. **Held for Nick.** |
| Social cut (9:16, 24.9 s) | Second cut 2026-11-30, on Nick's notes on the first: room to establish before the drop (now 4.29 s), four captions up 3.5 to 5.3 s, one continuous camera that rides the route as it lights, the app's own Jot sheet and Booth's redesign moving on the app's springs. `build/video/social/starhop-social.mp4` (`Tools/video/build.sh`; video.md). **Held for Nick.** |
| Trailer look board | Made 2026-11-28. **For Nick to pick.** |
| In-app nebula mocks | Made 2026-11-28. Into the 04:00 wave unless Nick objects. |
| Storyboard sheet | Made 2026-11-28; boxes fixed that night. **For Nick to sketch into.** |
| Preview board (iPhone) | Draft 2026-11-28; Booth's bars wait on two demo-library frames. **For Nick.** |
| Title-face sheets | Made 2026-11-28 night; Nick leans C "slightly more like A". Round 2 (`fonts2-*`) made that night; Nick asked for C3 less jumbled with more New York, then a custom face. Round 3 (`fonts3-*`, Starhop Display) made that night; Nick passed on all three ("none of them look fantastic"). Round 4 (`fonts4-store-01`, three directions on one rule each) made 2026-11-29; Nick: none good, D2 closest. Round 5 (`fonts5-store-01`, D2 three ways) made 2026-11-29; Nick: combine all three, slightly nearer SF. Round 6 (`fonts6-store-01`, the three in one at 30% and 60% toward SF) made 2026-11-29. **Nick picked F2** (2026-11-29, "F2 is perfect"). Finished 2026-11-29 as Starhop Semibold (`face-starhop`: every capital, the figures, the punctuation); with Nick. Next: Frame B. |
| Icon alternatives | Made 2026-11-28 night, in docs/design/icon.md. **For Nick's pick at the cut** (my pick A, Three Stars). |
| Blender look-dev (A and D, a push in) | Made 2026-11-28 night, `promo/lookdev-sheet.png`. **For Nick, with his storyboard.** |
| Storyboard templates (music v3) | Made 2026-11-29, `storyboard/trailer.pdf` (52 s) and `app-preview.pdf` (bars 7 to 20 and a ring-out, 28.2 s), blank. **With Nick, drawing his.** |
| Storyboards, merged (Nick's and the AD's) | Made 2026-11-29; Nick: too abstract, text on bars, the drop doesn't show the app. Replaced by v2 (in git history). |
| Storyboards v2 | Made 2026-11-29; the lead's three fixes made that evening. Nick: the captions on a black background look like PowerPoint (his second time). Replaced by v3 (in git history). |
| Storyboards v3 | Made 2026-11-29, `storyboard/trailer-v3.pdf`, `social-v3.pdf`, `app-preview-v3.pdf`: no backing behind any caption, a faint drop shadow only; the App Preview's screens float on the app's own nebula. **With the lead, then Nick; Eevee previews after his yes.** |
| Wordmark, round 1 | Made 2026-11-29 night, docs/design/wordmark/round1/wordmarks.pdf (wordmark.md): four directions, A icon and name, B icon over name, C the word, D lowercase, each on the end card at the badge's scale and small on dark and light. Nick on the stand-in: "I do not like this logo one bit." The storyboards' end cards say "Wordmark TBD" until he picks. **With the lead, then Nick.** |
| Wordmark, round 2 | Made 2026-11-29 night, docs/design/wordmark/round2/wordmarks.pdf (wordmark.md). Nick on round 1's A: "A is fine, just a bit plain isn't it". It keeps A's lockup with one detail inside the letters: A1 the r's arm as the hop, A2 the t's bar on the hop's arc, A3 the h and p cut on the t's slant. A4 is the gold line. The sign-off's motion is in four stills. AD pick: A1, A3 the quiet alternative. **With the lead, then Nick.** |
| Wordmark, round 3 | Made 2026-11-29 night, docs/design/wordmark/round3/wordmarks.pdf (wordmark.md). Nick wanted A1's r to become a shooting star's trail, with the star as the full stop. A5 is A1 plus a Star Map star in StarGold as the full stop; the trail over "hop" and the fading trail both failed. The sign-off flies the star in four stills. AD verdict: the videos' sign-off on the night, not the logo (small and on light it's a template gold full stop); the logo stays A1 or plain A. **With the lead, then Nick.** |
| Wordmark, decided | 2026-11-29 (wordmark.md). Nick: "Logo as plain A, in the trailer with motion we can use A5." The storyboards v3 now carry both. In the trailer (bar 26) and the social cut (the button), A5 lands as the full stop, then the video cuts on the next downbeat to plain A's end card. The App Preview ends on plain A, with no A5. The site's header, its share card and the social cover take plain A too (on the branch; the site isn't deployed with them). **With the lead, then Nick.** |
| First-frame test, Frame B | Made 2026-11-29, `ppo/frame-b-iphone.png` and `ppo/frame-b-iphone-69.png`: Golden Mile's Song page (Mixes Into with flames, Try Next's "Should work"), "Know what to play next", in the live set's own style so only the first frame differs (store-features.md). **For the lead, then Nick; then a Product Page Optimization treatment.** |
| Product page Header | Made 2026-11-29, `promo/header-5244.png` and `promo/header-3840.png` (`Tools/promo/run.sh header`): the app's own banner render (the route to Tidewater lit, Velvet Static's card), screened over the promo sky, its clouds on the chart's clusters in their keys' colours; the card stays the app's opaque glass. The chart hangs at 96% from the top so the card clears the store's bottom 30%; the left quarter carries stars and faint labels only. No text. Search Results, `promo/search-results-1920.png` (1920 × 1280, `run.sh header-search`), made the same evening by the same rules. It's drawn from the 5244 render, not raw/banner/search.png, which shortens labels at that size ("Velvet Sta…"): the chart at 110% of the width, hung from the top, the card ending at 66%, the sky and clouds drawn for 3:2. It reads at a search result's 230px. **For the lead, then Nick.** |
