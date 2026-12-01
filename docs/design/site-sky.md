# The site's hero: the sky and the live Star Map

Written 2026-12-01 by the art director, for Nick's yes to the site with one change: "I want a less 'procedural noise' hero sky, and it should have little stars. When you put it on the site, I'd like an interactive star map overlaid, that glows the current star and its links, fading as it gets further from the cursor."

There are two layers. The **sky** is a picture: night, little stars, a quiet Milky Way, and no clouds of noise. The **map** is drawn live over it: the demo library's own Star Map, real positions and saved links from the app's layout, with the pointer as a light. The colour comes from the map: each star lights its own patch of sky in its key colour, so the nebula sits exactly on the map at every width and brightens where the light is.

![At rest: Velvet Static lit](site-sky/rest-1440.png)

The stills in `site-sky/` are drawn on the real sky with the real star positions (from the app's banner render). **The links and names in them are placeholders**: each star joined to its two nearest, and names guessed. The build uses the app's own.

| Still | What it shows |
|---|---|
| `rest-1440.png` | The page as it opens at 1440 wide: Velvet Static lit, its links and its neighbours' names. |
| `lit-1440.png` | The pointer on a star in the warm cluster: that star current, the light falling off around it. |
| `between-1440.png` | The pointer (the ring) off the map's right edge: no star current, only the falloff. |
| `rest-390.png` | A phone at 390 wide, as it opens: only the current star is named. |

## The sky (the picture)

- **Files:** `site/img/sky-wide` (2400 × 1250) and `sky-narrow` (1200 × 1300), each as `.webp` at full size, `@1x.webp` at half, and `.png` at half for the fallback. The names and sizes are unchanged, so the `<picture>` needs no edit.
- **Made by** `Tools/site/make-sky.sh` (which runs `Tools/site/sky.swift`). It's deterministic.
- **What's in it:**
  - About 5,000 stars you can pick out and 30,000 too faint to: many faint and few bright, mostly white, some blue-white, a few warm, as a real sky's are. The brightest get a small soft halo. No spikes, no sparkle.
  - A Milky Way on a gentle diagonal: low on the left, high on the right, across the visible top. It's made of the faint stars, thickening into star clouds and thinning at two dark rifts. Its own light is a breath over the night, pale at its heart and bluer at its edges.
  - A faint cool lift high in the middle, so the night isn't flat.
  - Nothing else. No colour wash and no clouds: the map brings those.
- **Without script** the sky is the whole picture: a quiet night sky. That's fine.

## The hero, re-set for the map

The map needs the sky's top half clear of the words.

| | Desktop | Phone (max-width 700px) |
|---|---|---|
| `--sky-h` | `min(50vw, 720px)` (was `min(45vw, 650px)`) | `125vw` (was `108vw`) |
| The fade (`.sky::after`) | clear to 52%, night by 74% (was 22% to 58%) | clear to 56%, night by 76% |
| The words start (`.hero-words` padding-top) | `0.68 × --sky-h` (was 0.6) | `0.70 × --sky-h` |

Keep the short fade at the top, from night at 0 to clear at 40px.

## The map's box

The overlay is one `<canvas>` filling `.sky`. It sits under `.sky::after`, so the map dims into the words with the sky. The map is fitted (contain) into a box:
- **Desktop:** centred, its top at 6% of `--sky-h`, 46% of `--sky-h` tall. At 1440 that's about 440 × 330px.
- **Phone:** centred, its top at 5%, 90% of the viewport wide. If that runs past 56% of `--sky-h`, shrink it to end there.

The box holds the star centres. Leave room past them for a lit star's halo and its name, so nothing clips at the box's edge.

## The data

Export it from the app's layout of the demo library (the same map the store art and the banner show):
- **Each star:** id, title, Camelot key, and position normalised to the layout's bounds. Its colour is `KeyPaletteTable`'s dark colour for the key: A or B, as the app draws it.
- **Each saved link:** its two ids, and the app's curve if the export can give it. Otherwise use a quadratic whose control point sits 12% of the link's length off its middle, bending the way the app's do.
- **No artists.** Titles only, and they're the demo library's invented ones. Check that no real artist or song name comes through.

Show every star and every link. Don't thin the map.

## At rest (the first view)

Every star is quiet. One is lit as if the pointer were resting on it: **Velvet Static**, with its links and its neighbours' names. So the page opens showing what it does.

| Part | At rest |
|---|---|
| A star's dot | radius 2.5px, its key colour at 55% |
| A star's halo | radial, radius 14px, its key colour at 10%, added (`globalCompositeOperation = "lighter"`) |
| A star's cloud (the nebula) | radial, radius 72px (phone 56), its key colour at 9% at the middle, added. Stops: 0 at 100%, 0.3 at 45%, 0.65 at 12%, 1 at 0. These clouds overlapping are the map's nebula: smooth, no noise. |
| A link | 1px, a gradient between its two stars' key colours, 16% |
| Names | none, except the lit star and its neighbours |

## The light

Call the pointer's position the light. For anything at distance d (CSS px) from it, its light is **L = exp(−(d / R)²)**, with R = 160px on desktop and 120px on a phone. Brightness rises with L everywhere, so the map is brighter near the pointer and fades back into the sky away from it.

| Part | With light L |
|---|---|
| A star's dot | radius 2.5 + 1.1·L px, opacity 55% + 45%·L |
| A star's hot middle | a white dot 45% of the dot's radius, 90%·L, drawn only when L > 0.2 |
| A star's halo | radius 14 + 4·L px, 10% + 30%·L |
| A star's cloud | 9% + 14%·L at its middle |
| A link | 16% + 34%·L, taking L at the link's middle |

**The current star** is the nearest star within 56px of the pointer, or 44px of a touch. It takes L = 1.
- **Its links:** 1.75px at 90%, each with a soft glow over it (a 6px blur in its start colour at 60%, added).
- **The stars at their other ends:** L of at least 0.85.
- **Names:**
  - The current star's title at 13px semibold in `--ink1`.
  - Its linked stars' titles at 12px regular in `--ink1` at 72%. On a phone only the current star is named.
  - Use the site's text font. Starhop Semibold is for titles.
  - A name sits 9px from its star's edge, on the first side that crosses no lit link, no other name and not the box's edge: right, left, above, below. A linked star's name tries the side away from the current star first.
  - Shadow `0 1px 2px rgb(0 0 0 / 0.6)`, and no plate behind it.

**Off the map:** with no star within reach there's no current star, only the falloff. Nothing is named.

**No gold.** The hop line stays the first view's one gold, so the light is each star's own key colour.

## Motion

- **The light follows the pointer, eased:** each frame, `light += (pointer − light) × (1 − e^(−dt / 90ms))`.
- **Brightness** changes ease over 160ms.
- **When a star becomes current,** its links draw from it outward over 240ms, ease-out, as a route lights in the app. Its names fade in over the same time.
- **When the pointer leaves the hero,** wait 1.2 s, then the light eases back to Velvet Static over 600ms.
- **On load,** the map fades in over 400ms as the hop line starts to draw.
- **With Reduce Motion:**
  - The light jumps to the pointer, and the current star's links and names appear at once (a 100ms opacity change at most).
  - The map is simply there on load.
  - When the pointer leaves, the light stays where it was.

## Phone and touch

There's no hover, so a touch is the light:
- A tap in the map's box makes the nearest star within 44px current. A tap on empty sky changes nothing.
- A drag that starts sideways moves the light. Set `touch-action: pan-y` on the hero's sky area so a vertical drag still scrolls the page.
- Lifting the finger leaves the light where it is.

## Under the hood

- **Events:** listen for pointer events on `.hero`, since the words' box covers the sky. Ignore any that start on a link or the badge. Keep the arrow cursor: the map isn't a link.
- **Accessibility:** the canvas is `aria-hidden`, with no focus stops and no keys. It's decoration that the words already say.
- **The canvas** is drawn at `devicePixelRatio`.
- **The rest layer:** draw the clouds, links and dots at rest into an offscreen canvas once per resize. Each frame, draw only what the light touches (L > 0.02) and the current star's links.
- **Animation:** no `requestAnimationFrame` loop while nothing moves. Stop entirely when the hero is off screen (IntersectionObserver) or the tab is hidden.
- **Privacy:** nothing is requested, stored or measured beyond the pointer and the layout, as with hop.js.
- **`index.html`'s comment** above the sky ("Stand-in sky…") is stale. Point it here instead.

## What I check at the gate

1. Desktop at 1440 and 1920, the 700px boundary, and a phone at 390.
2. The rest frame.
3. The pointer on a star in each cluster, between clusters, and off the map.
4. Leaving the hero, and coming back.
5. Reduce Motion, and the page with scripts off.
6. Names never collide with a lit link, another name or the box's edge.
7. The words read clearly over the fade.
8. No gold but the hop line.
9. The frame time while moving.
