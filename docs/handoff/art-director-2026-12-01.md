# Art director: handoff, 2026-12-01

Written by the outgoing art director for the session Nick starts next. It covers what's final, what's open for 1.0.1, the tools, the gate, Nick's taste, and where everything lives. The standards are in their own docs, and this file links them. Anything that isn't written anywhere else is written here.

The start prompt is [art-director-prompt.md](art-director-prompt.md).

## 1. Start here

### Read in this order

1. This file.
2. [art-director.md](../design/art-director.md): the role, the four kinds of call from the lead, pass and fail, and habits. Its desk notes are the log up to today.
3. [art-bar.md](../design/art-bar.md). **Rule 16 (no template furniture) and the template test run first, on the whole frame.**
   - Count the bordered boxes, side rails, tinted chips and filled buttons.
   - Then cover the app's name and ask whether any AI-built app could have made this frame.
4. [nick-ledger.md](../design/nick-ledger.md): everything Nick has said about the app's look, with dates. His words beat your reading of them.
5. Section 6 below, Nick's taste in promo and video, which isn't in the ledger.
6. [promo.md](../marketing/store/promo.md) from "Status", and [video.md](../marketing/store/video.md) from "The social cut, made".
7. [HANDOFF.md](../../HANDOFF.md), "Your first job: ship 1.0.1": the lead's steps, and where yours fall in them.

### What has changed since art-director.md was written

- **Promo is yours,** under the promo bar (section 6): the store art, screenshots, App Previews, the trailer and social cuts, the site's look, and the share card. Marketing strategy and its words belong to another agent.
- **You shoot.** You take your own gate shots and store shots under the shared lock (section 8). You don't wait for the lead to run them.
- **Your lane:**
  - `docs/design/**` and `docs/marketing/store/**`;
  - `Tools/promo`, `Tools/video`, `Tools/site`, `Tools/icon`;
  - `site/`, for design work;
  - `Tools/storeshots/compose.swift`, telling the lead first because it's shared.
- **Never edit `App/`.** Read the renderer and the palette, and never change them. A fix that needs App/ goes to the lead, who routes it to Codex.
- **The lead has Codex** (gpt-6.2-sol) for rote code. Your notes become its brief, so make them exact: numbers, files, and what done looks like.

### Worktree, branch and messages

- **Worktree:** `/Users/nichris/Desktop/Starhop/.claude/worktrees/ad-m3`, branch `ad/m3-design`. The lead merges it into main. Docs, site and Tools only.
- **Git:**
  - Run `git merge -q main` before any work.
  - Never stash. Never push.
  - Commit only your own files.
  - End each commit with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
  - Docs-, site- and Tools-only commits skip `Tools/verify.sh`. Say so in the commit.
- **The shell:** start every command with `cd /Users/nichris/Desktop/Starhop/.claude/worktrees/ad-m3 &&`, because the shell's folder resets between calls. It's zsh:
  - an unmatched glob is an error, so use `setopt null_glob` or list explicit paths;
  - write `${var}`;
  - use `rm -rf "${X:?}"`, never a bare variable;
  - there's no `timeout` command;
  - make complex file edits with a short Python script.
- **The lead** is the "M2 completion and device support" session. Message it with SendMessage, using the session id from its latest message to you.
  - Put the verdict first, then the commit and the paths.
  - Keep messages short, with no em or en dashes.
- **Nick** works over Remote Control on his phone.
  - Files over 30 MiB don't reach him.
  - Put any question for him, with its choices, in your closing message.
  - End each batch of work with the app's wrap-up.

### The rules that bind

- **Everything promotional waits until Nick has seen it.** Nothing goes into App Store Connect, onto the site or out anywhere before he has. Don't deploy the site and don't post anything; the lead does both.
- **Other wording and design calls don't wait for him.** Make them, log them as "art director's call; Nick may overrule", and he comments on TestFlight. New strings in the app still go to him (`Tools/strings/approved.txt`).
- **Promo comes from the demo store (`-StarhopDemoStore YES`) or is drawn.** No real artist or song name may appear in anything that ships. Check with `Tools/storeshots/demo/check_names.py`.
- **Never capture Nick's private screen, and never wake or unlock his Mac.** Stay headless: don't bring windows forward and don't use computer use. Drive pages with headless Chrome over CDP.
- **Never read or print `~/.appstoreconnect`, `~/.anthropic` or the repo's `.p8` key.** Never put a tester's email in the repo or in chat. Nick's personal information stays private.
- **Never commit "DJ notes*.segue.json"** or any djay library data.
- **Renders stay small and under `build/`.** Tell the lead before writing anything over 2 GB. Check `df -h /` before a long render.
- **Downloads have a blanket yes** from trusted sources. Say what you downloaded afterwards.

## 2. What's final

Don't reopen these without Nick.

| Piece | Where | How it's made |
|---|---|---|
| **The icon: One hop** (sand on a sounding plate, the hop in gold) | `App/Resources/AppIcon.icon`. The source copy and its sheets are in `docs/design/icon-round4/final/`; [icon.md](../design/icon.md) "Round 4 final" | `python3 -I Tools/icon/sand_icon.py --app` writes it byte for byte. Don't touch App/Resources yourself; it's the lead's step. |
| **The wordmark: round 5b, the comet off the r** (signed off 2026-12-01 for everything) | `docs/design/wordmark/final/` and its README; [wordmark.md](../design/wordmark.md) | `Tools/promo/identity/build.sh 5b`, then `build/identity/round5b --export docs/design/wordmark/final`. `comet.swift` draws it, and the film compiles the same file. Plain A is retired. |
| **The face: Starhop Semibold** (Nick's F2) | [face.md](../design/face.md) | `Tools/promo/face/build.sh`, which also makes `build/fontenv`. It's for titles and captions; the site's text stays the system face. |
| **The rating mark: one star, lit a point at a time** | [rating-mark.md](../design/rating-mark.md), D | In the film (`ratingStar` in `Tools/video/film/ui.swift`), and in the app from 1.0.1. |
| **Booth v3.1** (the cue sheet, the note as typed, the crossfader) | [booth.md](../design/booth.md) "v3.1"; mocks in `docs/design/booth-v3/` | On release-1.0.1, owed your gate (section 3.2). |
| **The purchase art, the retention image, Header and Search Results** | `docs/marketing/store/promo/` (`iap-*`, `retention-*`, `header-*`, `search-results-1920.png`) | `Tools/promo/run.sh <piece>`. Nick said yes, and the lead uploads them. |
| **The store screenshots' look and Frame B** | [visual-system.md](../marketing/store/visual-system.md), `docs/marketing/store/ppo/` | Nick said yes. They're recaptured on 1.0.1 (section 3.3). |
| **Storyboards v3** (App Preview, trailer, social) | `docs/marketing/store/storyboard/*-v3*`; Nick's own drawings in `storyboard/nick/` | `Tools/promo/storyboard/build.sh`. Nick said yes; they're produced on 1.0.1. |
| **The music: v3** | the main checkout's `build/music/` (stems, `tempo.json`) | Nick: "This is the version we should keep." Apple Loops, chopped and re-sequenced. **It can't be made again; never delete it.** |
| **The site: the sky and the live Star Map** | [site-sky.md](../design/site-sky.md), [site.md](../design/site.md); deployed 2026-12-01 | `Tools/site/make-sky.sh` and `site/starmap.js`. The map's data comes from `export-starmap` (in `Tools/site/Sources`). |
| **The glass audit's two calls, both no glass** | art-director.md's desk notes; [path-and-add.md](../design/path-and-add.md) | Songs Between stays as words. The Library filter bar's token stays a `surface2` capsule. |

## 3. Open for 1.0.1, in order

The lead's HANDOFF.md has the whole release. Yours is the gate and the shoot. App Review is aimed at around Thu Dec 10.

### 3.1 Tonight: the social cut's PC render

Nick renders the sky on his PC, an RTX 3090 (video.md, "The PC render"). When he says it's done:
1. Unzip `starhop-sky-frames.zip` to `build/video/sky-pc`. It's about 1.6 GB; put it in its own empty folder and check what's inside before using it.
2. Run `SKY=build/video/sky-pc COMP_ONLY=1 Tools/video/build.sh`, which takes a few minutes.
3. Check it at full size against the gate (section 5). Look hardest at the hops on the drop, the end card's shot, and the sky's grain at 1080 × 1920.
4. Make a phone copy under 30 MiB (H.264, CRF about 23), and send Nick both. The cut is 24.9 s at 9:16.

If the frames don't come, the Mac can render the sky itself: 12½ hours, overnight only, because Nick needs the Mac in the day.

### 3.2 The gate on release-1.0.1: Booth v3.1 and the star

**Start only after the lead says the verify passed and the UI tests are green.** The build is in `/Users/nichris/Desktop/Starhop/.claude/worktrees/codex-101`, branch `release-1.0.1`: Booth v3.1 on top of the rating star.

- **Shoot your own gate set from that worktree.** Use `Tools/shots/shoot.sh` with a route file of your own:
  - iPhone in portrait and landscape, with the smallest and the largest phone;
  - the iPad in landscape (two columns) and portrait;
  - the Duo in its tabletop;
  - the Mac's Booth window, when the lead says the Mac is awake.
  - Each in three states: an Up Next, mid-drag, and just mixed in. Then no Up Next, AX5, Reduce Motion, and the longest titles.
  - Shoot the star in the Jot sheet and in Booth's Up Next.
- **Rule on Codex's departures from the mocks.** These are my leanings before seeing the shots. Confirm them on the frames.
  1. **The fader's field is 96 pt; the mock drew 88.** The spec says 96 ("in a field of 96pt as Mixed In has today"), so the spec wins. Pass it, unless the smallest phone in portrait loses Up Next's note to it.
  2. **Back and Request are 64 pt tall; the mock drew 52.** Bigger targets are right in a dark booth. Pass, as long as Up Next's out cue and title still sit above the fader on the smallest phone. If they don't, ask for 56.
  3. **On short landscape screens the band scrolls with the cue sheet, and the controls stay pinned.** That's right: the controls must always be in reach, and the band is context. Pass, if Now's and Up Next's titles show at a scroll of 0.
  4. **In two columns, the fader sits under the leading column.** That's right if the leading column holds Now and Up Next, since the fader moves one into the other. Back and Request should sit with it. Fail it if the fader ends up under the options.
- **Send fixes as numbered notes,** most severe first, in the form art-director.md sets. Make number fixes yourself on release-1.0.1 only if the lead agrees. Write every new rule into booth.md.
- **Then the lead merges release-1.0.1** and uploads an internal TestFlight build. Everything below is shot on that build.

### 3.3 The store screenshots and Frame B

- **Recapture with the star,** for iPhone, iPad and the Mac: `Tools/storeshots/run.sh` (its README covers the devices and the lock). It captures the demo store and composes with `compose.swift` in Starhop Semibold.
- **Read the raws before composing.** A raw from before 1.0.1 shows the flames. Check each raw's date and look.
- **Frame B** is the first frame for the Product Page Optimization test: the Song page, "Know what to play next". It's `docs/marketing/store/ppo/frame-b-iphone*.png`. Recompose it from the new raws.
- **The gate:** the template test, the store's caption rules (visual-system.md), and no "…" in any label. Every label reads whole or isn't drawn.

### 3.4 The App Previews

Storyboard v3 is the plan: `docs/marketing/store/storyboard/app-preview-v3.pdf`, with music v3, for iPhone, iPad and the Mac (30 s at most each).
- **The edit is `Tools/video/preview.sh phone`** (2026-12-01). It cuts the v3 board from the takes in `build/video/raw/<device>/` (take.sh's .mov and .yavg.txt, copied from the release worktree) and music v3, from bar 7 through the 25-second edit's button, 29.5 s. The cut list is `Tools/video/preview_cuts.py`, the film `Tools/video/preview/main.swift`. A take not yet shot stands in with the store's raw frame. The iPad needs its own cut list (its sky is `ap-sky-ipad.png`); the Mac isn't started.
- **The take director's scripts were written to the v2 beat map.** v3 needs Jot's Save, the song page's scroll to Mixes Into, and the route lit from Velvet Static; the notes went to the lead on 2026-12-01, with the v3 launch lines, all at 126 BPM.
- **Shoot them with the take director.** video.md specifies it ("The take director") so that the app's motion lands on the beat to the frame.
  - **The lead's call (2026-12-01):** Codex builds `-StarhopTake` to that spec. It works in its own worktree, branched from release-1.0.1 once Booth v3.1 is committed, and its branch merges into release-1.0.1.
  - If it isn't done when this round ends, it's step 3 in HANDOFF.md for the next lead.
  - **Don't shoot the previews with `recordVideo` and hand cuts in the meantime.** Taps by UI test jitter by 100 ms or more, and these are the store's most-watched asset.
  - When it lands, check each take against the table in video.md "What to capture" (its sync flash, its beats, the demo store) before cutting.
- **App Review wants footage of the app itself.** The previews are captures. A drawn frame may only frame them (v3 floats the screen on the app's own nebula at 82%).
- **The Jot Saved capture is still owed:** Save turned to a checkmark for half a second (promo.md, the Open note). It needs one tap on the shots simulator.
- **Pro features** are marked "(Pro)" in the App Preview, as App Review asks. The ads aren't marked.
- The finished files go to `docs/marketing/store/video/` once they've passed your gate.

### 3.5 The social still and the cover

Both were re-rendered on 2026-12-01 in Starhop Semibold with the comet (`Tools/promo/run.sh social-still`, `social-cover`). Before Nick sees them, reshoot them on the 1.0.1 build:
- the screen on the sky, with no phone body or status bar;
- no truncated labels;
- nothing behind the caption (section 6).

### 3.6 After 1.0.1: the trailer

50 s, at 16:9 and 9:16, built on the social cut's pipeline: a Blender galaxy and one forward flight.
- **video.md's "The trailer (site and social)" section is the old 2D plan** ("One 3D move only…"). Rewrite it to Nick's forward-flight direction (section 6) before any production.
- Show Nick an EEVEE or low-resolution preview before the Cycles final.

### 3.7 What goes to Nick, and when

He sees each of these before it goes anywhere:
- the social cut;
- the social still and the cover;
- the App Previews;
- the recaptured screenshots;
- Frame B.

Send phone-sized copies (`build/nick-review/` holds the sheets so far). A promo piece needs his yes before the lead uploads or posts it.

## 4. Tools and pipelines

| Tool | What it makes | How to run it |
|---|---|---|
| `Tools/promo/run.sh <piece\|family\|all> [outdir]` | The promo kit: purchases, retention, header, search results, social, the App Preview's sky (`ap-sky`), and icon layers | It compiles `Tools/promo/*.swift` with the app's own `StarMapNebula.swift` and `KeyPaletteTable.swift`, unchanged. It reads the raws from `build/storeshots/raw` (`PROMO_RAW`). Output goes to `build/promo/`; copy the pieces that pass to `docs/marketing/store/promo/`. |
| `Tools/promo/storyboard/build.sh [outdir]` | The v3 storyboards (PDF and PNG) | It needs `build/promo/previz/` from `previz.py` and `frames.py`, and `shots.txt` for the demo captures. |
| `Tools/promo/identity/build.sh assets` | One hop's render and the face's outlines for the film and the store compositor (`build/identity/r2/words.json`, `icon-1024.png`) | Run it after any icon or face change. `5b` then `--export` makes the wordmark files. |
| `Tools/promo/face/build.sh` | Starhop Semibold, plus `build/fontenv` (the fonttools venv) | |
| `Tools/video/build.sh` | The social cut. `PREVIEW=1` for a preview; `SKY_ONLY=1` or `COMP_ONLY=1` for one half; `SKY=<dir>` for frames rendered elsewhere | `flight.py` (the galaxy and camera path) feeds `blender/sky.py` (the sky in Blender, Cycles), then `film/` (the app's pieces on the flight's cameras), then the encode with music v3. The sky resumes where it stopped. |
| `Tools/video/pc/make-kit.sh` | The Windows render kit, `build/video/starhop-sky-pc.zip` | The README inside the kit is for whoever runs it. |
| Blender | | Nick's Steam 5.3.0, headless only: `"/Users/nichris/Library/Application Support/Steam/steamapps/common/Blender/Blender.app/Contents/MacOS/Blender" -b -P <script>`. Never install a second copy. |
| `Tools/storeshots/run.sh` | The store screenshots | `capture.sh` (the demo store) feeds `compose.swift`. Raws land in `build/storeshots/raw/<device>/`. |
| `Tools/shots/shoot.sh <routes>` | Gate shots, into the main checkout's `shots/` | Routes are `device\|name\|appearance\|launch args`. Arguments split on spaces, so use one-word matches. **It uses `@seed`, Nick's real library: gate only, never promo.** |
| `Tools/site/make-sky.sh` | The hero's sky (`site/img/sky-*`) from `sky.swift` | It's deterministic. The WebPs are cwebp at q92, `-sns 0 -f 0 -sharp_yuv`, so the faint stars survive. |
| `node Tools/site/gate-map.mjs site <outdir> desktop\|phone\|reduced\|nojs` | The site hero's gate | Headless Chrome over CDP: the pointer, touch, a vertical drag, Reduce Motion, no script. It prints console errors and frame times. |
| `Tools/site/shoot.mjs`, `check.py` | Page shots at any width; the site's link, size and privacy checks | |
| `Tools/icon/sand_icon.py` | The icon: `sheets` for review, `--app` to write it | It imports `round2.py` and `round4_sand.py`; keep all three. |
| `Tools/promo/review/contact.swift`, `crop.swift` | A contact sheet and a full-size crop, for reviewing frames without ImageMagick or PIL | `swift Tools/promo/review/contact.swift out.png 600 4 a.png b.png …` |

## 5. The gate

art-director.md "Pass and fail" and art-bar.md "The gate" are the rules. On top of them:
- **Run the template test first, on the whole frame.** Detail checks come after. Booth passed gate after gate on details while every row was a bordered card with a rail, and Nick saw a template in one glance.
- **Screens Nick hasn't seen get the same bar** as the ones he has.
- **Measure before you read.** Centring, size and spacing are numbers (±2 pt), taken from full-size frames. Look at reduced copies (`sips -Z 900` for iPhone, `-Z 1200` for iPad and Mac), and open a full-size crop for any doubt.
- **Promo:** the demo store only, with `check_names.py` clean. Nothing behind a caption. Every label whole. The gold hop is the one gold thing in frame.
- **Video:**
  - Probe the camera path for any reversal of travel, and measure the peak turn rate.
  - App moments hold about half a second to read.
  - Every cut ends on "Download on the App Store".
  - Social cuts run 25 s at most, and the drop lands in the first 5 s.
  - No sparkles, lens flares or comet tails, and no phone outline in social or ad cuts.
- **The site:** run gate-map.mjs at 1440, 1920, 1024, 820, 701, 700 and 390 wide. Expect no console errors, frames at about 16.7 ms, and the badge above the fold at 1440 × 900.
- **What a frame can't show** (feel at 120 Hz, haptics, VoiceOver's speech, the Mac's menus) goes to the lead once, for Nick's hand-check list.
- **A gate that fails twice on the same thing** goes to Fable (HANDOFF.md).

## 6. Nick's taste in promo and video

These are his words, from memory and the desk notes. The app's are in nick-ledger.md.

- **The bar:** promo must look "really clean and professional, but not vibecoded claude-y like many low effort projects". Flat vector art (a uniform gold stroke, halo dots, no nebula) is what fails. Use the app's own drawing and the real nebula renderer.
- **Research before craft.** He valued the first icon round for finding real-world art traditions and spinning them, "rather than the easy, low-hanging ai fruit of simple star elements". Start icons and art from credited references, never generic glowing stars or noise clouds. He called the star icon alternatives "low effort ai slop".
- **No emblems.** A radially symmetric ring of stars with a gold star at its crown "reads as almost a religious symbol". Break the symmetry: wheels at an angle, routes that come back round off-centre, gold as a point on a route and never a crown.
- **The nebula is the signature.** "Lean a tiny bit harder on it", not an overhaul. Keep it restrained in the app.
- **The colour wash.** The full key wheel round the galaxy, with near clouds washing the frame in their colour: "I like the color wash, it's nice. We can carry that forward."
- **Captions sit on the picture,** with no bar, band, plate or dark scrim behind them ("like a powerpoint", "so strange and gross"). He's said it twice. A very subtle drop shadow is the most a caption gets. If a frame has no room, move the caption or recrop.
- **Video:**
  - Real 3D from Blender. A galaxy drawn in code "looks like it was just made out of plain code".
  - The camera flies forward like a smooth FPV drone with a normal lens: "don't backtrack the camera".
  - Energy comes from flying low and close, not from swinging the look ("less wobbly"; "it's a fine line, trust me").
  - The ads show no phone screens, and never a phone outline.
  - Show him EEVEE or low-resolution previews before a Cycles final.
- **Music:** human-played sources, never on-grid MIDI into presets. His references are "a little John Summit, a little Porter Robinson, a little Fred again". For social, "if the drop doesn't come in the first 5 seconds of a video they'll scroll".
- **The site's sky:** "a less 'procedural noise' hero sky, and it should have little stars".
- **Booth:** the old Mixed In arc and the quoted note under Up Next read "pretty AI". So did the flames, "quite AI/vibecode-coded everywhere they appear", and the tally, "weird little vertical lines". v3.1 and the star answer all of these. Don't let them creep back.
- **What he liked:** the gold hop running across the store frames, the nebula renders, the retention image (no gold: "gold is for buying, not leaving"), the look board, and the end card's comet braking to a stop "akin to a sort of time stop effect".

## 7. Where everything lives

| What | Where |
|---|---|
| The specs | `docs/design/`. Booth, rows, path-and-add, rating-mark, about-icon, site-sky and nebula-moments are specs of shipped work. `desk/` holds reviews, verdict first. |
| Store, promo and video | `docs/marketing/store/`: `promo.md` (the kit, the pieces, Status), `video.md`, `visual-system.md`, `store-features.md`, `promo/` (the finished pieces), `storyboard/`, `ppo/` |
| The listing and its fields | `docs/marketing/app-store/listing.md` (the lead's) |
| The rounds cleared on 2026-12-01 | Icon rounds 2 to 4 and the alternatives, wordmark rounds 1 to 5, the title-face rounds, the look-dev, the v1 storyboards, the old mocks. Each is still in git: `git show dcaf0f2:<path>`. |
| The social cut | `build/video/social/`: `frames/`, `mix.wav`, and the mp4s. Keep it until the final has passed. |
| Its sky | `build/video/sky-p3/`, the preview sky the current cut uses, until the PC frames land; `build/video/flight.json`; `build/video/pc-kit/` and `starhop-sky-pc.zip` |
| The music, and the Jot capture the film uses | the main checkout's `build/music/` and `build/` (a worktree has none of its own) |
| The storyboard sources | `build/promo/previz/` (read by `board.swift`), `build/promo/sbv3-frames/`, `sbv3-out/` |
| The store raws | `build/storeshots/raw/` (the promo kit reads them) |
| Sheets made for Nick | `build/nick-review/` |
| Gate shots | the main checkout's `shots/` (gitignored) |
| The 1.0.1 build | `.claude/worktrees/codex-101`, branch `release-1.0.1` |
| Scratch work | your session's scratchpad. A reboot clears it, so anything worth keeping goes into the repo, as `gate-map.mjs` and `review/` did. |

## 8. Traps

- **Two libraries.** `Tools/shots/shoot.sh` uses Nick's real enriched library: gate shots are full of real names. `Tools/storeshots` and the take scripts use the demo store. Real titles also appear in App/ code (Booth's previews, the Live Activity), so finding a title in the code doesn't make it demo data.
- **The lock.** `build/shots.lock` in the main checkout is shared by every shoot. Hold it for 15 minutes at most and release it between devices.
  - Keep two Starhop simulators booted at most.
  - Never create or erase a simulator.
  - Mac shots need the Mac awake and unlocked, and only the lead says when it is.
- **Stale raws and old outputs.** Check a raw's date and look before using it. A frame from before a redesign looks plausible at thumbnail size.
- **PDFs drop a gradient's alpha.** Draw glows as nested plain fills (`comet.swift` does). The PNGs hide the bug; check the PDF.
- **A `CGContext` bitmap starts at the top row.** Flipping it moved the Find a Path lane below its route once.
- **WebP softens faint stars.** Use the settings in section 4. Lossless was 2 MB.
- **A worktree has no `build/music`** or other shared assets. The scripts find them in the main checkout; don't copy them.
- **Retention text** may not mention offers, discounts or prices. **Purchase images** are 1024, RGB with no alpha, with square corners and no text, and are neither the icon nor a screenshot.
- **Usage.** Keep about two or three agents steady across all sessions, view pictures at reduced scale, and don't spawn subagents to judge shots. A cold restart costs about 10% of a five-hour window.
