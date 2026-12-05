# Store screenshots, the App Preview and the product page art

The visual system for everything Starhop shows on the App Store: screenshots for iPhone, iPad, the Mac and the iPhone Duo; the App Preview; the Header and Search Results asset; the two custom product pages; and the Open Graph picture the site borrows. Written 2026-11-28 by the art director for track G. A Sonnet agent builds the render pipeline in `Tools/storeshots/` to this spec. The captions are the marketing agent's (docs/marketing/app-store/screenshots.md); where this doc names a caption, it's showing the slot, and screenshots.md wins.

## The idea: the listing is a star hop

Each screenshot is a real screen floating on a night sky. One gold line, the hop, runs through the whole set: it enters each frame where the last one left it and leaves where the next one picks it up. Swiping through the listing follows one route across the sky, which is what Starhop does for a set. The line is the listing's only gold, so it reads as the thread, not decoration.

What it never has: device bezels, hands, glows or lens flares, gradient meshes, 3D tilts, confetti, stickers ("NEW!", "#1"), emoji, award laurels, or any text that isn't the caption.

## The demo library

Every screen shows the demo library, never Nick's: `Tools/storeshots/demo/Starhop Demo.segue.json` (44 fictional songs, 53 transitions, the set "Friday at Kiln", two ideas), made by `make_demo.py`. All the artist names are checked against the iTunes catalogue (`check_names.py`): none is a real artist.
- **Loading:** a debug flag `-StarhopDemoStore YES` (the pipeline agent adds it in App/Debug) imports the file into an empty library at launch, sets artwork from `Tools/storeshots/demo/covers/` (one PNG per song slug, `make_covers.swift`), and keeps the demo songs away from the backfill, the analyzer and the Apple Music catalogue. They have no Apple IDs, and nothing may go looking for them.
- **Pro is on** in every shot (the `.storekit` file's lifetime purchase, or a debug entitlement), so no gates show.
- **The status bar** is clean on every iOS shot: `xcrun simctl status_bar <device> override --time 9:41 --dataNetwork wifi --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100`.
- **No Apple Music anywhere** in a screenshot: no Apple Music buttons, badges or "Open in Apple Music" rows in frame. The listing's own text may mention it; the pictures don't need to.

## Canvases

| Device | Canvas (portrait unless noted) | ASC slot |
|---|---|---|
| iPhone | **1206 × 2622** (6.3", the size ASC asks for at 1.0); also 1320 × 2868 (6.9") from the same config | iPhone |
| iPhone Duo | **2007 × 2853** portrait (the open inner screen; ASC also takes 2853 × 2007, and 1398 × 2034 or 2034 × 1398 for the outer screen) | iPhone Duo |
| iPad 13" | 2064 × 2752 | iPad 13" display |
| Mac | 2880 × 1800, landscape (the Mac's own listing; it has no Header assets) | Mac |
| Header | 3840 × 1646 (21:9) | the iOS product page's header |
| Search Results | 3:2, 1920 × 1280 to 3840 × 2560, with what matters inside the safe area, at most 2168 × 1030 at (836, 765) | search results; without it ASC uses the screenshots |
| Universal | 5244 × 2950 (16:9), PNG only, safe area 1402 × 962 at (1921, 660) | where Apple uses one asset for both |
| App Preview, iPhone | 886 × 1920 | 6.9" App Preview |
| App Preview, iPad | 1200 × 1600 | 13" App Preview |
| App Preview, Mac | 1920 × 1080 | Mac App Preview |
| Open Graph | 1200 × 630 | the site's share card |

Every file PNG, sRGB, no alpha (ASC rejects transparency), under 8MB. ASC takes up to 10 screenshots and 3 previews per size. Sizes are the lead's reading of ASC on 2026-11-28. Every layout below is in fractions of the canvas, and every number given "on the 1320 canvas" scales with width, so the 1206 set comes from the same config.

## The frame

### The sky

- **Ground:** nightNavy `#060911`, flat.
- **Stars:** a field drawn by the pipeline (CoreGraphics), seeded so every render is the same. About 140 per iPhone canvas, scaled by area elsewhere. Each is a round dot, 2 to 7px on the 1320 canvas, in a key colour (the app's `keyColor`: hue `(175 − (n − 1) × 30) mod 360`, minor `oklch(74% 0.15 h)`, major `oklch(85% 0.115 h)`), at 18% to 55% opacity. Fewer and fainter behind the caption, so it reads. No twinkle shapes, no spikes, no blur: dots, as the Star Map draws far stars.
- **The hop line:** starGold `#F7B83D`, 6px on the 1320 canvas (scale with width elsewhere), round caps, 100% opacity. Each frame N has an entry height and an exit height on its left and right edges; frame N's exit height equals frame N+1's entry height, so the line runs on across the set in the order ASC shows it. Between them the line is one smooth cubic curve that dips under the caption and passes behind the screenshot (hidden by it). Where it leaves the caption area, a small gold star sits on it: a filled eight-point star (the icon's heart; never a four-point sparkle), 44px across on the 1320 canvas, its inner points at 45% of the outer radius so all eight read at listing size (26px read as a tick, gate of 2026-11-28). One star per frame. Frame 1's line starts at its star; the last frame's line ends at its star.
- The heights come from a list in the pipeline's config, not chance, so the curve can be tuned by eye.

### The caption

- **Type:** Starhop Semibold, the face drawn for Starhop (`Tools/promo/face`), in ink1 `#E8ECF4`, at 0.952 of the caption size (its x-height evens with New York Bold's, so a caption fills the same space), leading 1.04, no tracking. Nick, 2026-12-01: the promotional titles should use "our font that we created. It makes no sense not to." The same face sets the promo kit's captions (store.swift's `CaptionFace.starhop`, now the default), the social cover and the films. The Pro tag stays in the system face, as the app draws its own. (Until 2026-12-01: New York Bold, the system serif, which read like a star atlas's plate titles.)
- **Size:** 104px on the 1320 iPhone canvas, 1.08 line height, −0.5% tracking; iPad 128px; the Duo scaled from iPhone by width; Mac 112px.
- **At most two lines,** centred, balanced (break the line where it reads best, not where it overflows; the pipeline takes a manual break from the caption file with `\n`).
- **No second line of smaller text,** apart from the Pro tag. The caption has to read at search-result size, where a subline is mush.
- **Place:** iPhone and iPad, centred in the top 21% of the canvas; Mac, the top 19%.
- **The Pro tag.** A frame showing a Pro feature says so (App Review 2.3.2), but not as "(Pro)" set in the serif headline, which reads as an afterthought. A caption in screenshots.md that ends in " (Pro)" is drawn without those words, and with "Pro" on its own line centred under the caption, 12px below it: New York Bold at 60% of the caption size, in ink2 (not gold: the hop line stays the frame's one gold), with no capsule, fill or border (changed 2026-11-28: the capsule was a stock pill, art-bar.md rule 16). The caption block is the same height on every frame, so frames with and without the tag don't jump in the listing; the screen keeps its place.
- The App Preview's band takes the same tag on its Pro beats.

### The screen

- A real screenshot from the device's own simulator (or the Mac app's window), at full resolution, scaled down onto the canvas. No device frame.
- **iPhone:** 84% of the canvas width, centred, its top at 24% of the canvas height. It runs off the bottom edge by whatever's left; the home indicator is cropped away.
- **iPad:** 86% of the width, top at 22%, running off the bottom.
- **Mac:** the window's content (no title bar shadow), 80% of the width, top at 21%, running off the bottom.
- **The Duo:** follow iPhone for the closed screen and iPad for the open inner screen.
- **Corners:** the device's own screen radius at that scale (iPhone about 152px at 84% on the 1320 canvas, iPad about 46px, Mac windows 24px); only the top two show.
- **Edge:** a 2px hairline, white at 12%, so the screen's dark edge doesn't melt into the night. No drop shadow (it's invisible on night and only muddies).

## The iPhone set (ten)

The first three carry the listing: search shows them, so each must make sense alone at thumbnail size. Since 1.1.1 (Nick's yes, 2026-12-05) they're the Song page, the sky and the route: what to play next first, then the picture nobody else has, then the reason to pay. Captions are the slot names; screenshots.md has the real words.

| # | Screen and state | Launch arguments, on top of `-StarhopDemoStore YES` | Caption slot |
|---|---|---|---|
| 1 | Song page, Golden Mile, scrolled to its sections: key, BPM, energy, two saved Mixes Into, Try Next's first row (1.1.1; raw `song-next`, composed as `01-song`) | `-StarhopSong "Golden Mile" -StarhopSongScroll sections` | Know what to play next. |
| 2 | Star Map, Links, nothing selected, the whole sky in view (raw `01-sky`, composed as `02-sky`) | `-StarhopMapMode links` | Your transitions, mapped. |
| 3 | Star Map, Links, a route from Tidewater to Velvet Static lit (in key colours, as the app lights it; the hop line stays the listing's only gold) (raw `02-route`, composed as `03-route`) | `-StarhopMapMode links -StarhopNetworkRoute "Tidewater\|Glasshouse\|Low Orbit\|Last Tram Home\|Velvet Static"` | Find the way to any request. |
| 4 | Booth mid-night: Now is Low Orbit, three proven options with notes and cues | `-StarhopBooth … -StarhopBoothDemo YES` | Booth slot |
| 5 | One Song on Glasshouse, four steps each way | `-StarhopMapMode onesong` focused on Glasshouse | One Song slot |
| 6 | The set "Friday at Kiln" with its flow chart | the set's page | Sets slot |
| 7 | Jot with "Velvet Static > Dovetail" typed, both ends picked | Jot open with text | Capture slot |
| 8 | Star Map, Keys, the wheel full | `-StarhopMapMode keys` | Harmonic slot |
| 9 | Paste Notes with five lines read into transitions | Paste Notes, demo text | Import slot |
| 10 | Read Screenshots: the review of a notes screenshot and a tracklist, scrolled to the transitions (1.1) | `-StarhopReadScreenshots` with page_sources.py's pictures | Import slot |

## The iPad set (eight)

The canvas is portrait, so shoot starhop-ipad in **portrait** for these (the usual shoot is landscape), with the inspector showing where the screen has one.
1. Star Map, Links, with the inspector on Glasshouse.
2. Find a Path in the sky, route lit, inspector on the route.
3. The set page with the flow chart and the inspector on a transition.
4. Booth (iPad portrait).
5. One Song.
6. Keys with the inspector.
7. The Library table with the inspector.
8. Paste Notes sheet over the map.

## The Mac set (six)

The Mac app at 1440 × 900 points (2880 × 1800 pixels, Retina) through `-StarhopWindowSize 1440x900 -StarhopSnapshot`, so the window is the whole screenshot before compositing. The Mac's screen must be awake (or this is a hand job for Nick).
1. Star Map, Links, sidebar and inspector open.
2. The route.
3. The Library table with every column.
4. The set page with the flow chart.
5. Keys.
6. Booth in its own window.

## The Duo set

Five shots from `starhop-duo` (track B's simulator): the open inner screen with Star Map and the inspector; the route; the set page; One Song; and, if B builds it, the tabletop Booth half open. Same frame rules.

## The two custom product pages

Each gets its own order of shots and its own header asset. Same frame, same line.

**Transitions** (for DJs who keep notes; "save the mixes that work"): 7 Jot, 1 Star Map, 5 One Song, 9 Paste Notes, 4 Booth, 6 Sets. Header: the sky banner in Links.

**Harmonic mixing** (for DJs who search "key", "Camelot", "BPM"): 8 Keys, 3 Song page, the Song page's Try Next close up (a new shot: the mix check list with bands), 6 Sets with the key line on the chart, 2 the route. Header: the sky banner on the Keys wheel.

The captions for these are screenshots.md's; if it has none, the default set's captions serve.

## The sky banner (Header, Search Results, the site's hero)

- **What:** the demo library's Star Map, drawn by the app's own renderer, with no chrome: no toolbar, no view control, no nameplates except one (Velvet Static's, for the route version). Three versions: **Links** with the route lit (key colours, as the app draws it) (the App Store header, default and Transitions page), **Keys** (Harmonic page), and **plain Links** with no route and no nameplate (the site's hero, where the drawn hop line is the one gold; site.md).
- **How:** a debug flag `-StarhopSkyBanner <png> <W>x<H> links|keys` that renders `StarMapCanvas` offscreen at that size with `ImageRenderer` (the Mac build is easiest) and quits. If the canvas won't render offscreen, the fallback is the Mac app at its largest window with the chrome hidden by flags, scaled up by no more than 1.5×; tell me which you used.
- **Composition:** the chart fills the middle 70% of the width; the gold route crosses the middle third. No text in the asset: the store sets the app's name and icon over it, so keep the bottom 30% and the left 25% quiet (the stars may continue there, but no route, no nameplate). Labels draw in full at banner sizes (no "Velvet Sta…"), and the nameplate sits beside Velvet Static, clear of every label.
- **Sizes:** 5244 × 2950, 3840 × 1646 and 1920 × 1280, each composed for its own shape, not cropped from another.
- **1.1.1 (Nick's yes, 2026-12-05):**
  - The Header is the Keys wheel with "Friday at Kiln" lit round it, no text (banner `header-keys-set`).
  - The Search Results art is no longer a banner. It's the caption "Will these two mix? Here's why" beside Slowmo Summer's key and BPM and Try Next's first three rows, in the safe area (`Tools/storeshots/search-art.swift`, run by run.sh from the 6.9" shot `song-trynext`).

## The App Preview (iPhone first; iPad and Mac if time)

- **Length:** 25 seconds (the limit is 30). 30 fps. H.264, the canvas sizes above. Recorded from the simulator with `xcrun simctl io <device> recordVideo` running the demo store, then cut with ffmpeg. Everything is app footage (App Review 2.3.4: no device frames, no people, no footage that isn't the app).
- **No music** unless Nick supplies a licensed track. Previews autoplay muted, so the cut has to work silent. No voice-over.
- **Captions:** straight on the picture, never on a band, plate or glow (Nick, twice; promo.md, Storyboards v3). The screen recording floats at 82% on the app's own nebula and the caption sits on that sky above it, with only a faint drop shadow, changing with each beat. The gold line isn't in the preview.
- **Beats:**

| Time | Footage | Caption slot |
|---|---|---|
| 0 to 4s | The sky in Links arriving: the stars fade in, then the lines draw on (onboarding's page 1, or a relaunch of the map) | Your transitions, mapped. |
| 4 to 9s | Tap Tidewater, then double tap: One Song opens on it; tap a card, the map refocuses | 1 tap to see what follows |
| 9 to 15s | Find a Path from Tidewater to Velvet Static: the route lights hop by hop | Find the way to any request. |
| 15 to 20s | The Song page of Glasshouse: BPM, key, energy, Try Next | Every song gets its BPM and key. |
| 20 to 25s | Booth: Mixed In on Low Orbit, Up Next changes | Booth slot |

- **Poster frame:** at 12s, the route lit.
- The caption words for the beats are screenshots.md's; "1 tap to see what follows" is only a placeholder.

## Open Graph (the site's share card)

1200 × 630: the sky banner (Links, route lit), with the logo (docs/design/wordmark.md) in its clear left side: One hop beside the wordmark, round 5b, at 40px of cap height, its comet's stardust sized as if at 2x, "Know what to play next" under it, straight on the sky with no band. No other words. (Until 2026-12-01: plain A, the face's plain drawn "Starhop" in the same lockup. Until 2026-11-29: the icon over "Starhop" in SF Pro Display Bold on an 82% band.)

## The pipeline (`Tools/storeshots/`)

For the Sonnet agent. Swift scripts (this Mac has no PIL or ImageMagick), and the existing `Tools/shots/shoot.sh` for captures.
- `capture.sh`: boots the right simulator under `build/shots.lock` (the 15-minute rule applies; release between devices), overrides the status bar, launches with `-StarhopDemoStore YES` plus each shot's arguments, and saves raw frames to `build/storeshots/raw/<device>/<nn>-<name>.png`. The Duo goes through `starhop-duo`, coordinated with track B.
- `compose.swift`: reads `config.json` (per device: canvas, shot list, caption, line heights) and the raw frames, draws sky, line, caption and screen, and writes `build/storeshots/final/<set>/<device>/<nn>.png`.
- `banner.sh`, `preview.sh`, `og.swift`: as above.
- `make_covers.swift` lives in `Tools/storeshots/demo/` (mine).
- Final files are committed under `docs/marketing/store/` only once I've passed them; the raw frames stay in build/.

## The gate

I gate the composed sets at reduced size and the first three iPhone shots at full size:
- Every caption on at most two lines, none touching the screen, balanced.
- The line continuous across the whole set (check the edges in pairs), behind every screen, one star per frame.
- Every screen the demo library, the status bar 9:41, no Apple Music in frame, Pro on, nothing loading or empty.
- No clipped text inside the screenshots, no system blue, no debug UI.
- The first three read at 230px wide (a search result's size).
