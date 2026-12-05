# Store screenshots, product page art and the site's frames

`Tools/storeshots/run.sh` rebuilds every picture the App Store listing and the website use, from the app on the
demo library, to the art director's spec (`docs/marketing/store/visual-system.md`) and the marketing agent's captions
(`docs/marketing/app-store/screenshots.md`). Everything lands in `build/storeshots/` (gitignored); the art director
passes the files, and only then do they go under `docs/marketing/store/`.

```
Tools/storeshots/run.sh                 # frames, then composition, all of it
Tools/storeshots/run.sh --no-capture    # compose again from the frames already shot (the quick loop)
Tools/storeshots/run.sh --device ipad   # shoot one device (phone, phonemax, ipad, mac, duo, banner), then compose
Tools/storeshots/run.sh --only 02-route # shoot one frame by name
```

## What comes out

`build/storeshots/out/`:

| Folder | Files | Size |
|---|---|---|
| `iphone/` | `01-song.png`, `02-sky.png`, `03-route.png`, `04-booth.png` ... `10-screens.png` (config.json's `file` names the first three; their raws are `song-next`, `01-sky` and `02-route`), `contact.png`, `contact-joined.png`, `contact-search.png` | 1206 x 2622 (the 6.3" slot) |
| `iphone-69/` | the same ten frames, captions and hop line, `contact.png`, `contact-joined.png`, `contact-search.png` | 1320 x 2868 (the 6.9" slot, APP_IPHONE_67: ASC takes only 1320 x 2868 or 1290 x 2796 there) |
| `ipad/` | seven frames (no One Song: its cards are too small to read at listing size in portrait), contact sheets | 2064 x 2752 (iPad 13", portrait) |
| `mac/` | six frames, contact sheets (only from a live window capture, see Devices) | 2880 x 1800 |
| `duo/` | five frames, contact sheets (when the hinge can be opened) | 2007 x 2853 |
| `header/` | `header-5244x2950`, `header-3840x1646`, and the Keys versions | as named |
| `search-results/` | `search-results-1920x1280` (the 5244 header serves the large slot) | 1920 x 1280 |
| `og/` | `og.png` | 1200 x 630 |
| `site/` | `sky-wide` 2400x1250, `sky-narrow` 1200x1300, `screen-mac` 2200x1375, `screen-phone` and `screen-keys` 600x1305, `booth` 1300x598 | as named |

Every file is a PNG in sRGB with no alpha. `contact.png` shows a device's whole set in a row, so the hop line can be
followed from frame to frame; `contact-search.png` is the first three at the 230px a search result shows.

## The pieces

- **`capture.sh`** takes the raw frames. It makes the demo library and covers if they're stale
  (`demo/make_demo.py`, `demo/make_covers.swift`), builds Debug, then for each device boots its simulator by UDID
  under the shots lock (`build/shots.lock` in the main checkout, shared with `Tools/shots/shoot.sh` and
  `Tools/verify.sh`), sets the status bar (9:41, full battery, full bars) and dark mode, copies the demo folder
  into the app's tmp folder, and launches the app once per line of `shots.txt` with `-StarhopDemoStore YES`. It
  shuts the simulator down and gives the lock back before the next device. One simulator at a time, never more.
- **`shots.txt`** is the shot list: `device|name|wait seconds|launch arguments`. Add a line to add a shot (and its
  entry in `config.json`).
- **`compose.swift`** draws the finals from `config.json`: the night sky (seeded stars in the app's key colours),
  the caption in Starhop Semibold (Tools/promo/face; the run stops if the font isn't built), the gold hop line
  that runs through the whole set with its eight-point star (44px on the 1320 canvas, every notch at 45% of the long
  radius, so all eight points read), the Pro tag on captions that end " (Pro)", and the real
  screen with the device's corner radius and a hairline, running off the bottom edge. It also scales the banner
  renders into the Header, Search Results and site files, draws the Open Graph card, and scales the raw screens
  into the site's frames.
- **`config.json`** holds the captions (screenshots.md's, as written), each device's canvas and layout, and the hop
  line's heights. `line` is the line's height at each frame's edge as a fraction of the canvas height, one more
  than there are frames (frame N's exit is frame N+1's entry); `dip` is how far above the screen the line arches;
  `starX` is where along the frame the star sits on the arch. Tune those by eye and run `run.sh --no-capture`.
- **`lib.sh`** is the shared lock, simulator and demo-folder code.
- **`demo/`** is the art director's demo library (44 made-up songs, 53 transitions, the set "Friday at Kiln") and
  its generated covers.

## The demo store (App/Debug)

`-StarhopDemoStore YES` (Debug builds only) opens `Demo.sqlite`, a scratch library emptied at every launch, and
imports the demo library with each cover as its song's artwork (`App/Debug/DemoStore.swift`). It never opens the
real `Library.sqlite`. The analyzer, the Apple Music backfill, Spotlight, the widget and iCloud sync stay off, and
the Apple Music catalog answers every search with nothing, so a demo song can't match a real one. The Song page
leaves out its Preview and Apple Music tiles, and the sync footer in the iPad sidebar is hidden, since neither
belongs in a store picture. The songs' lengths are credited "From your files" (a web backup records no source, so the
Song page would say "From your backup"; `DemoStore` sets the source after the import).

Other flags the shots use (all listed in `App/Debug/DebugLaunch.swift`): `-StarhopBoothClock`,
`-StarhopBoothDemoSongs`, `-StarhopJotRating`, `-StarhopJotNote`, `-StarhopJotFocus`, `-StarhopPasteNotesText`,
`-StarhopPasteNotesRead`, `-StarhopPasteNotesScroll`, `-StarhopOrientation`, and the sky banner's `-StarhopSkyBanner`
with its size, view, scale, insets, route, select, fit and card-width flags (`App/Debug/SkyBanner.swift`). The banner draws
every label in full and puts the nameplate beside its star, clear of every label and inside the quiet zones (the left
quarter and the bottom 30%); `-StarhopSkyBannerFit` zooms and moves the chart until its stars fill a rectangle, since the
map's own Fit stops at the zoom that suits a window and leaves the chart small in a picture this size.

## Devices

- **iPhone**: `starhop-shots` (iPhone 17 Pro, iOS 27.2). Made once; never deleted.
- **iPhone 6.9"**: `starhop-shots-max` (iPhone 17 Pro Max, iOS 27.2, 1320 x 2868 native), made once and never deleted. `--device phonemax`
  takes the phone's lines in `shots.txt` (not the site's) into `raw/phonemax/`, and `config.json`'s `iphone-69` composes them
  into `out/iphone-69/` with the same layout on the 1320 canvas the spec is written for.
- **iPad 13"**: `starhop-ipad13` (iPad Pro 13-inch M5, iOS 27.2), shot in portrait (a fresh iPad boots in portrait
  and nothing turns it), so the frames are the native 2064 x 2752.
- **Mac**: the real app window, 1440 x 900 points (2880 x 1800 pixels). `capture.sh` has the app write its window's
  number and takes that one window with `screencapture -l`, so the window server draws it (Liquid Glass and the
  sidebar included). That needs Screen Recording for whoever runs it and an unlocked screen. With the screen locked
  (the Mac is locked whenever Nick is away) the capture comes back empty, and the run falls back to a snapshot: the
  app draws its own window into a PNG. A snapshot can't draw the Liquid Glass (the sidebar comes out blank) and the
  Star Map's Canvas comes out as first drawn, so snapshot frames go to `build/storeshots/raw/mac-snapshot/` as
  layout stand-ins and the Star Map frames aren't taken; the composer makes no Mac set from them. `MAC_MODE=snapshot`
  forces that mode. To get the real set: unlock the Mac, leave it awake and run `Tools/storeshots/run.sh --device mac`.
- **iPhone Duo**: `starhop-duo`, with the hinge opened through the iOS Simulator tool's `set_posture`. That needs
  device access a person grants, so a run with nobody there skips the Duo set and says so.

## When Pro lands

The shots pass `-StarhopPro pro` (ignored until the StoreKit branch is in; then it forces Pro, so no gate shows).
When onboarding (track A2) lands, check that a demo-store launch skips it (a first launch would show it over every
frame); if it keys off a first-launch default, make the demo store set that default in `DebugLaunch.prepare`.
