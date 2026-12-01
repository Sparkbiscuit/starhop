# Art director: handoff, 2026-11-28 night

> **Cleared 2026-12-01:** the pictures of superseded rounds that this page names were removed to declutter the repo. Each is still in git: `git show dcaf0f2:<its path>` brings one back.

Written by the outgoing art director session for the fresh one Nick is starting around 23:00 (Opus 5.5, extra-high: "I'd like it maximally smart and really trying"). It's an upgrade, not a reprimand. Read this first, then the standards in the order below. The standards live in their own docs; this file links them and holds only what isn't written anywhere else.

## 1. The role and how the work runs

**The role** is in [art-director.md](../art-director.md): purpose, lane, the four kinds of call from the lead, pass and fail, habits, restart. Two things have changed since it was written:
- **Promo is mine now** (Nick, 20:50): the store art, the site's pictures, social, the trailer's look and the video boards, under the promo bar (below). Marketing strategy and words are another agent's.
- **I shoot when the lead asks.** The doc says the lead runs the shoots. Tonight the lead had me shoot the Mac audit lines and the Booth long-title set myself with `Tools/shots/shoot.sh`, under the shared lock.

**Read the standards in this order:**
1. [art-bar.md](../art-bar.md). **Rule 16 (no template furniture) and the template test run first**, on the spec and on the shots: count the bordered boxes, side rails, tinted chips and filled buttons; any rail, any box per list item, or more than one filled control fails. Then cover the app's name and ask whether the frame could come from any AI-built app. The test runs on the whole frame first.
2. [nick-ledger.md](../nick-ledger.md): everything Nick has said about the look, with dates. His words beat my reading of them.
3. [visual-system.md](../../marketing/store/visual-system.md): the store frames, captions, canvases and the pipeline spec. Batch 2 (below) updates its sky and hop once Nick passes the fonts.
4. [booth.md](../booth.md): Booth's spec and every gate rule since the redesign (the tabletop gate, group E, Back's one-line rule, Now's title shrinking, then wrapping, then cutting).
5. [rows.md](../rows.md): keys as bare codes and rows without boxes. This is the rows-redesign the lead is merging.
6. [promo.md](../../marketing/store/promo.md): the promo bar, the kit and all four batches with their status.

Then, as needed: [art-gaps.md](../art-gaps.md) (the backlog), [nebula-moments.md](../nebula-moments.md), [icon.md](../icon.md), [path-and-add.md](../path-and-add.md), [plans-screen.md](../plans-screen.md), [video.md](../../marketing/store/video.md), [store-features.md](../../marketing/store/store-features.md), and the sprint plan `docs/plans/sprint-2026-11-28.md` (Nick's 20:50 section).

**The worktrees:**
- `/Users/nichris/Desktop/Starhop/.claude/worktrees/ad-m3` on `ad/m3-design`. All of tonight's work is here.
- `/Users/nichris/Desktop/Starhop/.claude/worktrees/ad-polish` on `ad/visual-polish`. It's older; check it before using it.

**Branch habits:**
- Merge main before any work (`git merge -q main`), and never stash.
- Commit often, only your own files, and never push: the lead merges `ad/m3-design` into main.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Docs-only commits skip verify.sh; say so. Any code batch needs `Tools/verify.sh --quick` before it's called ready.
- New Localizable keys go in `Tools/strings/approved.txt`.
- **Never edit `App/`** while the rows, Duo and onboarding agents are on it. Read the renderer and palette, never change them.

**Handing work to the lead:**
- Send messages with SendMessage to the lead's address, which is in each of its messages (`uds:/tmp/cc-socks/...`).
- Put the verdict first, then the commit and the paths. Keep it short: no em or en dashes, the point first.
- Gates on agents' shots: read the shots, rule on each flag (pass, fix, or accept with a reason), and write any new rule into the spec doc. Desk reviews go in `docs/design/desk/`, verdict first.

**Tools/promo** (mine, its own files only):
- `Tools/promo/run.sh <piece|family|all> [outdir]` builds a small Swift program against the app's own `App/Features/Network/StarMapNebula.swift` and `Packages/StarhopCore/.../KeyPaletteTable.swift`, compiled unchanged. It renders into `build/promo/` (gitignored).
- Pieces that pass are copied to `docs/marketing/store/promo/`.
- The families:
  - `iap`, `retention`
  - `store` (store frames)
  - `site`, `social`
  - `look` (the trailer look board)
  - `mock` (in-app nebula mocks)
  - `storyboard`, `preview`
- `kit.swift` ports the Star Map's stars, spikes, saved lines, route hops and far stars. `store.swift` has the shared frame parts: `drawGoldThread`, `drawScreen`, `drawCaption` and `skyClouds`.
- It reads the raw store frames from the main checkout's `build/storeshots/raw/` (`PROMO_RAW`) and the gate shots from the main checkout's `shots/` (`PROMO_SHOTS`); run.sh finds both from a worktree.

**Shots:**
- **Store frames** come from `Tools/storeshots/run.sh` (its README has the details). It runs `capture.sh` with **`-StarhopDemoStore YES`**, which is the fictional demo library, then composes. Raw frames land in `build/storeshots/raw/<device>/`.
- **Gate shots** come from `Tools/shots/shoot.sh` with route files (`device|name|appearance|args`; arguments split on spaces, so use one-word matches such as `-StarhopBooth Rivers`). They land in `shots/<route>/`, which is gitignored.
- **Both share `build/shots.lock`** in the main checkout. Hold it 15 minutes at most. Keep two simulators booted at most.
- **Never capture Nick's private screen, and never wake or unlock his Mac.** Mac shots need it awake and unlocked, and the lead tells you when it is.
- **Looking at pictures:** view reduced copies in the scratchpad. `sips -Z 900` for iPhone and `-Z 1200` for iPad and Mac. Make side-by-side sheets with ffmpeg `hstack` (no ImageMagick or PIL on this Mac).

## 2. Open items

### Nick's verdicts on promo batches 1 to 4 (relayed by the lead, about 21:00)

Nick: "Great job. Send my regards to the art director as well please."

| Batch | What it is | Nick's verdict | What's owed |
|---|---|---|---|
| 1 (c4dba98) | Purchase art (`iap-yearly`, `iap-lifetime`, `iap-monthly`) and the retention image, in the app's own drawing with nebula | "I like them all except the yearly image (key wheel) which reads as almost a religious symbol? (that's my gripe with the current app icon as well. Idk why. Food for thought.)" | Redo Yearly; icon alternatives (below) |
| 2 (6914590) | Store frames 01 and 02 on a nebula panorama, the site hero sky, the social still and 9:16 cover | "The batch 2 screenshots look good, though I don't adore the font on the promo titles. That could just be me though, so let's try a couple other versions and compare." | Font comparison, then the six fixes (below) |
| 3 (113008d) | The trailer look board (A deep field, B the hop, C the Wheel, D the drop) and the in-app nebula mocks | "I like the look of the trailer stuff so far." On the mocks: "I def agree on the star map/find a path changes being good to build." | All four looks stay in play until his storyboard places them. Map and Path nebula go to the 04:00 wave. Mixed In and Plans are held (below). |
| 4 (7c18bd9) | The storyboard sheet (PDF) and the iPhone preview board | No verdict yet. The lead found two problems (below). | Box alignment; demo-library frames only |

Everything promotional stays **held until Nick has seen it**. Nothing goes into App Store Connect or out anywhere without that.

### The promo bar (Nick, 20:50)

Promo must look clean and professional, "not vibecoded claude-y". In practice that means:
- the app's own drawing, with nebula behind;
- gold used sparingly;
- no glows, stickers, bevels or template pills;
- checked at the size people see it.

promo.md has the full bar. The memory files `promo-bar` and `nebula-signature` hold the same.

### 1. Title-font comparison (from batch 2)

- **Pieces:** `store-01-sky`, `store-02-route` and `social-cover`.
- **Faces:** two or three alternatives, side by side with the current New York Bold, like for like. One must be **SF Pro at a display weight**, the app's own type, as the plain baseline.
- **Other candidates:** worth trying are a lighter or semibold New York, and SF Pro Rounded or SF Compact as the app's own family. Avoid a stock "tech" display face.
- **Presentation:** one sheet per piece, faces in a row with labels, then the pieces at thumbnail size.
- **Where:** the caption is drawn by `drawCaption` in `Tools/promo/store.swift`, so add a font parameter.

### 2. The Yearly redo and the icon alternatives (from batch 1)

- **Why Yearly reads as religious:**
  - perfect radial symmetry;
  - a radiant spiked gold star at the crown;
  - gold on dark, which reads as a halo, a rosary or a sacred wheel.
- **The icon has the same read, and it's earned.** icon.md shows the shipping icon is **the Rose Window**: the Camelot wheel as stained glass, after the rose windows of Chartres and Notre-Dame, with a gold star at its heart. The runner-up, **Gilded Sky**, is Giotto's Scrovegni Chapel vault. Both references are church art, so Nick's instinct is right about where they come from.
- **Yearly:** break the symmetry. Options:
  - a year as a route that comes back round, off-centre and open;
  - the wheel seen at an angle (the look board's frame C already does this, and Nick liked it);
  - a path through twelve stars that isn't a circle.

  Gold is a point on the route, not a crown. Keep it distinct from Lifetime (the long road) and Monthly (one hop) at 60pt.
- **Icon:** bring one or two alternatives that keep its identity (key colours, a hop, night) but lose the window, the radial panes and the haloed centre. For example, a hop between two stars in key colours on night, off-centre, with the app's own star drawing. Show them beside the current icon at real sizes: the home screen at 60pt, Settings at 29pt, App Store search, and the 1024. **The pick is Nick's, at the cut.**
- **The icon tooling:** `Tools/icon/` and icon.md's "What the process taught". Icons render through Xcode's Icon Composer renderer (`ictool`).
- **Memory:** `no-emblem-read` records this preference for every later piece.

### 3. The six batch 2 fixes (the lead, agreed; fold in after the font call)

1. **Truncated labels.** No label with "…" in any promo image ("Slow Motion Summ…", "Gold on Your Coll…", "Long Way Ba…"), and none sitting on a line. Shorten the demo titles that show, thin the labels, or zoom so they fit. Each label reads whole or isn't drawn.
2. **The song card in frame 2 and on social cuts the labels behind it** ("ertow", "ta", "Bis die Sonne k…"). Clear the card's surroundings, or dim everything under it to stars without words.
3. **Don't lock in furniture that's changing tonight:**
   - the bordered "12A" chip (rows.md 1 makes it a bare code);
   - the bordered song card (SongCard.swift is in rows-redesign);
   - the Keys / Links / One Song capsule (1.0.1).

   The final frames get shot after rows merges.
4. **Frame 1's screen has an empty black top third.** Frame the map so it fills the screen.
5. **The app looks plainer than its marketing.** The Map and Path nebula (04:00 wave) close this gap. Reshoot once they're built.
6. **The social cover's "Starhop" wordmark** is low-contrast grey serif. Commit to it (the real wordmark, or the icon plus name) or drop it.

Once Nick passes a face, fold the new sky, the hop's light and the app star into visual-system.md and `Tools/storeshots/compose.swift` for frames 3 to 10. That pipeline is a shared tool: tell the lead first.

### 4. The in-app nebula (batch 3)

- **Map** (constellation peak 0.04 to 0.08 in `NetworkModel.constellationNebulaRecipe`) and **Path** (a lane of cloud along the lit route) are approved. They go into the **04:00 wave with group F, after rows-redesign merges**, since both touch the Star Map. nebula-moments.md has the numbers. Gate them at the wave.
- **Mixed In** is held. The lead: the green cloud behind Now "reads as a smudge, flat dark-green smoke on black with no light in it", and it sits behind the one title a DJ reads in the dark. Redo it as a bloom of light that rises from the new star and fades, with the look board's structure and kept off Now's title, or drop it.
- **Plans** is held. The cloud bank is blotchy at phone scale (two soft blobs). Rework it to batch 1's fine structure after group A's sheet changes merge, or drop it.
- **The mock shots are wrong source material.** `docs/design/nebula-mocks/mixed.png` uses a gate shot showing Nick's real library. Replace it with a demo-library frame when it's redone.

### 5. The storyboard sheet and the preview board (batch 4)

- **Box alignment.** On page 1 of `storyboard-sheet.pdf`, Shot 2's box is narrower and shorter than Shot 1's, and Shot 3's narrower than Shot 4's. A long "On screen" line wraps and shrinks its box. Fix all four sketch boxes to one size on every page: give each box a fixed frame, not an aspect-fit inside a flexible stack (`Tools/promo/board.swift`, `StoryPage`).
- **Real song names.** The preview board's Booth frames (bars 5 and 7) show **Nick's real library**: "brand new chanel$", "Ritual" by Tiësto, "Batman Theme". They're fine as stand-ins, but **every take must come from the fictional demo library (`-StarhopDemoStore YES`), and no real artist or song name may appear in anything that ships.**
- **promo.md is wrong on this point.** It calls those frames "the app's seed data". Correct it.

### 6. Blender and the trailer

- **Nick said yes.** Blender is his Steam copy, 5.3.0, already installed; **don't install another.** Run it headless:

  `"/Users/nichris/Library/Application Support/Steam/steamapps/common/Blender/Blender.app/Contents/MacOS/Blender" -b -P <script.py>`
- **Nick:** "I'll send a rough storyboard eventually, see what you can do without it for now, don't start actual video work without it obv."
- **Until his storyboard arrives, look-dev only:**
  - a nebula volume test;
  - a camera-move test;
  - a few test stills, with render times.

  No shot production, capture or cutting.
- **The look board** (look-deep, look-hop, look-wheel, look-drop) is the reference for the volumes and lights. All four looks stay in play.
- **Disk:** about 21 GB free. Keep test renders small (stills, or a few low-res seconds) under `build/`, delete what isn't kept, and **tell the lead before anything over 2 GB**.
- **The 2.5D fallback** (layers moved apart) is still there if Blender disappoints.

### 7. The music redo and what a tempo change means

- **Nick on the first music:** "kinda thin and cheap, as well as being the wrong vibe. Think more deep edm/happy house vibes perhaps?" The redo moves to **Logic tonight** (lead, 23:00), in the 04:00 window.
- **The tempo may move.** The opener "Say It Slower" may leave 112 BPM; deep house sits around 118 to 122. **The lead sends the final tempos.** If they move:
  - **video.md's beat maps:** every "Starts" time and frame number in the preview beat map changes (a bar is 240/BPM seconds), and so do the trailer's.
  - **The take director's `-StarhopTakeBPM`** values change too.
  - **Say It Slower's BPM in the demo library** must match, in `Tools/storeshots/demo/make_demo.py` (the `say-it-slower` row, 112), then regenerate `Starhop Demo.segue.json` (bpm 112.0 there). Otherwise the app shows a number the music contradicts.
  - **The closer**, Cherry Lights at 124 in the same two files, may move as well.
  - **The storyboard sheet's times** are rendered from `trailerBeats` in board.swift, so re-render it.
- Nothing has been cut to the beat yet, so the change is cheap now.

### 8. Gates owed

- **The Duo tabletop**, merged at main 5f774d9 (verify --quick passed on 6a5b3d8). Shots:
  - `/Users/nichris/Desktop/Starhop/shots/duo-tabletop/`: 110° half-open with and without Up Next, AX3, book posture;
  - `long-title/`: "I Follow Rivers (The Magician Remix)" as Now on iPhone portrait and landscape, iPad landscape, the Mac and the tabletop, plus the Back states after Mixed In.

  The agent's flags and my first read:
  1. Now gets 44pt where it fits; its column borrows Up Next's gap and is 307pt wide. Check that Up Next still reads as its own column.
  2. Mixed In is 230 by 96pt, the tallest control but not the largest by area (rows are about 415 by 60). It's probably fine; check that it still reads as the one primary action.
  3. In iPhone landscape a long Now clips Up Next's lower lines. This is the height-limited case already accepted; confirm the clip is clean (whole lines, no half line).
  4. The flat half's one-line note stays at 15pt at AX3 and looks small next to the scaled type. This is likely a real miss: it should scale with Dynamic Type.
  5. There's no iPhone portrait "after Mixed In" Back shot (another agent had the phone). Check the other devices cover Back's one-line rule, and ask for the line if not.
  6. On the tabletop the long title cuts after two lines, as the rule says. Pass if it cuts at a word, not mid-word.
- **Group A** (`onboarding-plans` branch: onboarding pages 2 and 3, and Plans). Partial shots were landing in `shots/onboarding-plans/phone-mac/` at 20:49. Gate when the lead says it's done. It also changes the Plans sheet (the fade, glyphs and tint) that the Plans nebula waits for.
- **rows-redesign**, when it lands: rows.md's gate section. Keys become bare codes, there are no boxes, and the template test runs first.
- **The 04:00 wave**: group F (with the Map and Path nebula) and group G. Then the walk, and the reshoot gate (09:00 to 14:00, through `-StarhopDemoStore`).

### 9. Anything else in flight

- **Store features** (store-features.md): the lead enters the retention message and the purchase images in App Store Connect **only after Nick passes the art**. Yearly is being redone, so its image isn't final.
- **The custom-page frames** b2 and b5 (Booth) and h3 and h4 (Harmonic) are for the store-shots agent at the 09:00 reshoot.
- **Release waits on iCloud sync** (memory `release-waits-on-sync`), with no "coming soon" fallback.
- **Usage pacing:** the window was at 60% at 21:00, burning about 40% an hour across all sessions. Keep about two or three agents steady, view pictures at reduced scale, and don't spawn subagents to judge shots.
- **A resume note** for 23:05 is in the side-session notes folder `local_88698f9c-…/ad-resume-2305.md`. This handoff supersedes it.

## 3. Judgement not written elsewhere

**What Nick has rejected, and why:**
- **The first purchase and retention art** was flat vector with a uniform gold stroke, halo dots and no nebula. The lead's read, which Nick's promo bar confirms: it looked generated. The redo passed because it uses the app's own drawing (bloom, white-hot core, hairline spikes, the route's three halo strokes and taper) with the real nebula renderer behind it.
- **Gold as a neon ring or a zigzag** looked cheap. Routes in their keys' colours, with gold only at one star, passed.
- **Radial, gold-crowned emblems** read as religious (Yearly, the icon).
- **The first music** was thin, cheap and the wrong vibe.
- **New York Bold on the promo titles** isn't rejected, but he's unsure.
- **Earlier (in nick-ledger.md):** template furniture on Booth: "All of the buttons, all of the boxes, and especially the colored rail on the side."

**What passed:**
- the retention image (8 stars, no gold: "gold is for buying, not leaving");
- Lifetime's road and Monthly's hop;
- the store frames' sky, the gold hop running across frames, and the site hero's cloud (the lead: "a real step up");
- the look board;
- the Map and Path nebula.

**The traps:**
- **Two libraries.** `Tools/shots/shoot.sh` (gate shots) uses `@seed`, which is **Nick's real enriched library** ("DJ notes.enriched.segue.json"). Gate shots are full of real artist and song names. `Tools/storeshots` uses **`-StarhopDemoStore YES`**, the fictional demo library. Anything promotional must come from the demo store or be drawn. Never commit his "DJ notes*.segue.json" or any djay library data. Real titles also appear in App/ code (Booth previews, Live Activity), so finding a title in the code doesn't make it demo data.
- **Stale raws.** `build/storeshots/raw/phone/04-booth.png` and `site-booth.png` show the **old Booth look** (before the redesign). Don't use them; reshoot Booth after rows merges. The other raws date from the morning, so check a raw's date and look before using it.
- **Old composed frames.** `build/storeshots/out/` still holds the old composed frames, with the flat dots, a thin gold stroke, the small eight-point star and the old "Pro" capsule. They aren't the new style.
- **Route arguments split on spaces.** A quoted multi-word title opens the empty state; use a one-word match.
- **Bitmap sampling.** A `CGContext` bitmap's memory starts at the top row. Flipping it put the Find a Path nebula lane below the route.
- **Retention text** may not mention offers, discounts or prices (App Review rejects it). The current message is in store-features.md.
- **Purchase images:** 1024, RGB, no alpha, square corners, no text, and not the icon or a screenshot. The retention image is 3840 × 2160 or 5244 × 2950.
- **The SkyBanner debug flag** renders the real Star Map with labels on and has no no-labels switch. Adding one is an App/ edit, which isn't allowed tonight. Ask the lead to route it to an agent that may touch App/ if fix 1 needs it.
- **Never read or print** `~/.appstoreconnect`, `~/.anthropic` or the repo's `.p8` key. Never put a tester's email in the repo or chat. Nick's personal information stays private.
