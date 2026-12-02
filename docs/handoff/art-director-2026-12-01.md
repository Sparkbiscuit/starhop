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
- **The take director exists** (video.md, "The take director"; `Tools/video/take.sh`). Every App Preview take is recorded through it, so the app's motion lands on the beat. Never use `recordVideo` and hand taps instead.
- **Marketing is its own session** ("Starhop marketing strategy", `docs/marketing/playbook/`). Its strategy and words are its own; its pictures come to you for the gate, and it messages you when they're ready.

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
- **The lead** is the "Starhop 1.0.1 release" session (from 2026-12-01, night). Message it with SendMessage, using the session id from its latest message to you.
- **One branch for 1.0.1** (the lead, 2026-12-01 night): once the share card is verified, `share-card` merges straight into main, and the gate and the shoot run from main. The lead merges main into `ad/m3-design`. Until then, shoot on codex-101 (ec0d040).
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
| **Booth v3.1** (the cue sheet, the note as typed, the crossfader) | [booth.md](../design/booth.md) "v3.1"; mocks in `docs/design/booth-v3/` | On release-1.0.1. The gate's last recheck, of 82612a9, is section 3.1. |
| **The purchase art, the retention image, Header and Search Results** | `docs/marketing/store/promo/` (`iap-*`, `retention-*`, `header-*`, `search-results-1920.png`) | `Tools/promo/run.sh <piece>`. Nick said yes, and the lead uploads them. |
| **The store screenshots' look and Frame B** | [visual-system.md](../marketing/store/visual-system.md), `docs/marketing/store/ppo/` | Nick said yes. They're recaptured on 1.0.1 (section 3.3). |
| **Storyboards v3** (App Preview, trailer, social) | `docs/marketing/store/storyboard/*-v3*`; Nick's own drawings in `storyboard/nick/` | `Tools/promo/storyboard/build.sh`. Nick said yes; they're produced on 1.0.1. |
| **The music: v3** | the main checkout's `build/music/` (stems, `tempo.json`) | Nick: "This is the version we should keep." Apple Loops, chopped and re-sequenced. **It can't be made again; never delete it.** |
| **The site: the sky and the live Star Map** | [site-sky.md](../design/site-sky.md), [site.md](../design/site.md); deployed 2026-12-01 | `Tools/site/make-sky.sh` and `site/starmap.js`. The map's data comes from `export-starmap` (in `Tools/site/Sources`). |
| **The glass audit's two calls, both no glass** | art-director.md's desk notes; [path-and-add.md](../design/path-and-add.md) | Songs Between stays as words. The Library filter bar's token stays a `surface2` capsule. |

## 3. Open for 1.0.1, in order

The lead's HANDOFF.md has the whole release. Yours is the share card, the gate and the shoot. **1.0.1 ships as soon as everything has passed** (Nick, Dec 1 at night: "fold it into 1.0.1, and ship it ASAP"). There's no date to aim for, so the gate is the critical path.

### 3.0 The live board (updated 2026-12-01, late night, by the second art director)

The latest state; 3.1 onwards is the first art director's account, kept for its detail.
- **Booth v3.1: passed** (booth.md, "The recheck, round 3", af2a9cd). The Duo's screenshot needs `--display=3`.
- **The App Previews: done** (826a0f2, filed in `docs/marketing/store/video/`). Nick asked for more motion design, then go; the lead uploads them.
- **The Mac's six store frames: shot** from d532254 while Nick's Mac was free (`.claude/worktrees/ad-mac/build/storeshots/raw/mac/`), not yet composed. The demo's four long titles were shortened (5de3b91) because Keys cut them; reshoot nothing on the Mac unless a frame fails composing.
- **The share card: passed** (share-card.md, "The gate"); its fixes landed at 0004344, and 40391ef keeps paths at the 0.65x floor.
- **The store screenshots, Frame B and the social pair: passed and with Nick** (2026-12-01, late night; sheets in `build/nick-review/1.0.1/`). Composed in `build/storeshots/out/` (iPhone 6.3 and 6.9, iPad 13, Mac); the lead uploads on his yes. Owed: the iPad's 03-set again once the favourite heart is on main (rating-mark.md, the star means the rating only).
- **1.1 (Nick: submit Thursday, Dec 4):** the four specs are written (7fd4f24, 5d7c3de): share-links.md, sample-sky.md, pair-card.md, screenshot-import.md, in that order of urgency. Thursday also brings marketing's three custom product pages (requests, notes, beginners): their first three frames each, captions finalized with the frames. Gate each through its Debug flag as it lands; the 1.1 store frames on the final code Thursday. Booth's landscape and the fader's overshoot are in 1.1 too (art-gaps 16, 18).
- **take.sh's throwaway wait,** 8 s to 15, once take.sh is on main (it's mine; the lead merges).

### 3.1 Tonight's state (2026-12-01, night)

**The gate's verdicts.** Both are in [booth.md](../design/booth.md), verdict first, with their shots in `build/gate-101/` in this worktree.
- **"v3.1 and the star's gate"** (release-1.0.1 at d69fdce): Booth went back with three fixes, and the star passed. The take director's sync flash didn't record; it holds 50 ms now (c2149a8) and records.
- **"v3.1's fixes, the recheck"** (58e67a6), shots in `build/gate-101/shots-fix/`:
  - Fixes 1 to 3 pass.
  - Fix 4 fails on the Duo flat: option titles broke inside words. The one-column phone options also lost their width to fix 2.
  - **iPad: two Show Sidebar buttons.** On iPadOS 27.2 our `RootSidebarButton` showed beside the system's.
- **The lead's answers are merged on release-1.0.1 at 82612a9.**
  - **c2bd794, the options:** a "set"-wide leading column in two columns, and titles that shrink before they wrap, never breaking a word.
    - One departure: where a word doesn't fit at 85%, the whole title scales, not just that line (SwiftUI can't scale one line of a wrapped Text).
    - Pass it unless a demo title reaches that step.
  - **504d574, the sidebar:** ours shows only before iPadOS 27.2. 27.0 and 27.1 keep ours, since no simulator exists for them.
- **82612a9 is green** (verify, BoothTests, BoothLiveActivityTests, SidebarTests on both iPads), and so is ec0d040, which is test-only. **The recheck's round 2 is part done:** booth.md, "The recheck, round 2", with shots in `build/gate-101/shots-fix2/`.
  - The sidebar passes on both iPads.
  - The phone's long titles follow the rule.
  - **Still owed:** the Duo flat (open it with `set_posture` first; it was left closed) and "Lemonade Lido" whole on the 17 Pro (the first launch after an install came up empty). The routes are in `build/gate-101/booth-fix.txt` and `booth-fix-duo.txt`; booth.md says what each must show.

**The App Preview takes,** recorded with `Tools/video/take.sh` (section 4) on the demo store at 126 BPM, then copied to `build/video/raw/<device>/` in this worktree.
- **The phone** (starhop-shots-max):
  - `sky-arrive` and `set-kiln`, on 58e67a6.
  - `song`, `route`, `jot-flames` and `booth-mix`, on de04f72 with the v3 scripts.
  - Plus `onesong-glasshouse.png`, a still (below).
  - They stand. Booth's options fit at the default size in that take, so c2bd794 doesn't change it.
- **The iPad** (starhop-ipad13, 13", portrait): all seven, plus a still of One Song.
  - **They need reshooting on ec0d040:** every root shows the doubled Show Sidebar. Only `sky-arrive` was retaken on the night of Dec 1 (flash at 8.155 s, beat 0 at 9.107 s, in portrait), in codex-101's `build/video/raw/ipad/`, before the lead's hold. The other six, and the One Song still, are owed.
  - **The iPad lines,** run from codex-101 with `AFTER=<seconds> Tools/video/take.sh [--no-build] ipad <take> -- <flags>`. Check that the iPad 13 is in portrait first; take.sh records whatever orientation it was left in.
    - `sky-arrive` (AFTER=16): `-sidebarVisibility hidden -StarhopMapMode links -StarhopTake sky-arrive -StarhopTakeBPM 126`
    - `song` (AFTER=21): `-StarhopSection library -StarhopSort bpm -StarhopTakeLead 5 -StarhopTake song -StarhopTakeBPM 126`
    - `route` (AFTER=13): `-sidebarVisibility hidden -StarhopMapMode links -StarhopNetworkSelect "Velvet Static" -StarhopRouteHopSeconds 0.4762 -StarhopTake route -StarhopTakeBPM 126`
    - `jot-flames` (AFTER=16): `-sidebarVisibility hidden -StarhopMapMode links -StarhopJot "Velvet Static|Dovetail" -StarhopJotNote "Swap the hats first, then the bass on the drop" -StarhopTake jot-flames -StarhopTakeBPM 126`
    - `booth-mix` (AFTER=22): `-StarhopBooth "Friday at Kiln" -StarhopBoothMixed 5 -StarhopBoothUpNext "Kalimba Rain" -StarhopBoothClock "11:41 PM" -StarhopTake booth-mix -StarhopTakeBPM 126`
    - `set-kiln` (AFTER=11): `-sidebarVisibility hidden -StarhopSet "Friday at Kiln"`
    - The One Song still: a plain launch with `-sidebarVisibility hidden -StarhopMapMode onesong -StarhopFocus Glasshouse`, about 13 s, then a screenshot saved as `onesong-glasshouse.png`.
    - The phone's lines are the same without `-sidebarVisibility hidden`, on `phone`.
  - **Reshoot `song` with `-StarhopTakeLead 5`.** Its take stalled on the main thread, so the flash came 1.6 s late and ran 200 ms. `preview_cuts.py` covers it with `"beat0": {"song": 10.9}` in the iPad's settings; drop that line after the reshoot.
- **One Song through take.sh draws no tree on shots-max.** Frames stop about 5 s after launch, though a plain launch with the same flags draws the tree by 12 s, and the iPad 13 draws it. The lead has the note. The probable cause is the throwaway first launch's state. Bar 14 uses a still from a plain launch, which reads the same for a 2-second hold.

**The edit.** `Tools/video/preview.sh phone|ipad` cuts storyboard v3 from those takes, with music v3. The drafts are in `build/video/preview/`:
- `starhop-preview-phone.mp4`, 886 × 1920, about 8 MB;
- `starhop-preview-ipad.mp4`, 1200 × 1600, about 12 MB.

Both are 29.5 s, H.264 at 30 fps, with AAC at 256k. Nick has both drafts; they're held. The edit:
- **Why 29.5 s, not the board's 28.2.** The music is bars 7 to 20 of the take, then the 25-second edit's button from bar 21. The button's chord rings until about 29 s, and a fade at 28.2 s cut it mid-chord. It's still under Apple's 30.
- **The ending fades the app's top and bottom bars** into the sky behind the map, so the lockup sits in clear sky.
- **Touches** are drawn circles, and Mixed In is a drag along the fader (`tap(b, beat, x, y, x2, y2, d)`).
- **The iPad's cut list:**
  - The song inspector is pushed to 2.2× with the Library's date column at the left.
  - Jot is pushed from 1.3× to 1.45×.
  - One Song isn't pushed: its tree spans the width.
  - The route draws on the touch, with no lateness.
- **When the iPad takes are reshot,** run `Tools/video/preview.sh ipad` again and look at bars 10 to 12 (song) and 17 to 18 (Booth) at full size.
- **The Mac isn't started.** Decide whether the Mac listing gets a preview at all; the iPhone and iPad ones carry the store.

### 3.2 First: the share card (1.0.1)

It's the one addition to 1.0.1, and the release waits on it.
- **The design is done:** [share-card.md](../design/share-card.md) and its mocks in `docs/design/share-card/`, commit 1844b7d.
  - The mocks are SkyBanner renders of the demo store, with the type set by `Tools/promo/share-card/main.swift`.
  - Nick has them, with no comment yet.
  - Read it with fresh eyes before Codex gets far. Anything you'd change, change in the spec and tell the lead.
- **One ruling to keep or overturn:** the path keeps its keys' colours, as the app draws a lit route. milestones.md and HANDOFF.md now point at the spec for it (8bbaef6).
- **Revised and sent, 2026-12-01 night:** the lane at three times the Star Map's strength (the mocks' `"lane": 3`), no `ink3` type, and the chart's sizes follow the zoom (share-card.md, "Revised"). Codex's harness renders drew the chart's discs at 1× at every zoom (bokeh on the set, a thin path on the route) and the lane at 1; those notes went to the lead for Codex.
- **Codex built it** from the spec (Dec 1, night; uncommitted until the lead verifies it), on branch `share-card` in `.claude/worktrees/codex-share`, with a Debug flag, `-StarhopShareCard <png>` with `-StarhopShareCardRoute` or `-StarhopShareCardSet`. The lead tells you when it's merged into release-1.0.1 and ready for the gate.
- **The gate on the build:**
  - Shoot the cases in the spec's "Checking it" through that flag on the demo store.
  - Measure them against the mocks: the type's sizes and baselines, the fade, the lane, and the names only on the path.
  - Check both entry points: Find a Path's toolbar, and the set's Share menu.
  - Run the template test on the whole card first.
- **Whether a store screenshot or the previews show it is your call.** The lead's note says they don't have to.

### 3.3 The social cut's PC render

Nick renders the sky on his PC, an RTX 3090 (video.md, "The PC render"). The frames hadn't arrived by the night of Dec 1. When he says they're done:
1. Unzip `starhop-sky-frames.zip` to `build/video/sky-pc`. It's about 1.6 GB; put it in its own empty folder and check what's inside before using it.
2. Run `SKY=build/video/sky-pc COMP_ONLY=1 Tools/video/build.sh`, which takes a few minutes.
3. Check it at full size against the gate (section 5). Look hardest at the hops on the drop, the end card's shot, and the sky's grain at 1080 × 1920.
4. Make a phone copy under 30 MiB (H.264, CRF about 23), and send Nick both. The cut is 24.9 s at 9:16.

If the frames don't come, the Mac can render the sky itself: 12½ hours, overnight only, because Nick needs the Mac in the day.

### 3.4 The store screenshots and Frame B

Shoot these on the 1.0.1 build, after the recheck passes.
- **Recapture with the star,** for iPhone, iPad and the Mac: `Tools/storeshots/run.sh` (its README covers the devices and the lock). It captures the demo store and composes with `compose.swift` in Starhop Semibold.
- **They don't wait for the share card.** The route frame is the Star Map with the path lit, not Find a Path's sheet, and the set's Share button doesn't change when the menu gains an item. They can be shot on ec0d040.
- **Read the raws before composing.** A raw from before 1.0.1 shows the flames. The current route raw also cuts a map label ("Bis die Sonne k…"), which the store gate doesn't allow. Check each raw's date and look.
- **Frame B** is the first frame for the Product Page Optimization test: the Song page, "Know what to play next". It's `docs/marketing/store/ppo/frame-b-iphone*.png`. Recompose it from the new raws.
- **The gate:** the template test, the store's caption rules (visual-system.md), and no "…" in any name or label: every one reads whole or isn't drawn. A note the user wrote may end where the app cuts it (Booth's Up Next note on the iPhone); fix the demo data first when it's ours (the set's "Warm-up." note, the four long titles, 2026-12-01).

### 3.5 The App Previews, finished

From section 3.1's state:
1. Reshoot the iPad takes.
2. Cut both again.
3. Gate them (video.md, "What to capture"; each take's flash and beats; the demo store).

Then:
- **App Review wants footage of the app itself.** The previews are captures; the drawn sky only frames them.
- **Pro features are marked "(Pro)"** (Find a Path and Booth). The ads aren't marked.
- **The finished files** go to `docs/marketing/store/video/` once they've passed and Nick has said yes.

### 3.6 The social still and the cover

Both were re-rendered on 2026-12-01 in Starhop Semibold with the comet (`Tools/promo/run.sh social-still`, `social-cover`). Before Nick sees them, reshoot them on the 1.0.1 build:
- the screen on the sky, with no phone body or status bar;
- no truncated labels;
- nothing behind the caption (section 6).

### 3.7 Marketing's social art

The marketing session made the profile art for @starhopapp. Nick asked for the profiles to be set up on Dec 1, before the gate, so v1 is live on X and YouTube. That's the copy in `docs/marketing/social/`, with `make.swift`. TikTok and Instagram have nothing yet.

**v2 is in `build/social-profile/v2/` in the main checkout, gated on the night of Dec 1:**
- **The X header and the YouTube banner pass.** They're the app's own render of the links view, with the lit route, over the site's sky with a Lighten blend.
- **The profile fails.** Its edge fade smears the strands and draws a soft disc inside the round crop, which leans toward an emblem.
- **The fix sent:** the icon art itself at full bleed, no fade and no sky. Its hop's stars sit at about 0.69 of the radius. Check it at 48 px; v1's 1.16× zoom is the fallback.

Gate the redo when it comes. Nick sees the set before it replaces v1 or goes onto TikTok and Instagram.

### 3.8 After 1.0.1: the trailer

50 s, at 16:9 and 9:16, built on the social cut's pipeline: a Blender galaxy and one forward flight.
- **video.md's "The trailer (site and social)" section is the old 2D plan** ("One 3D move only…"). Rewrite it to Nick's forward-flight direction (section 6) before any production.
- Show Nick an EEVEE or low-resolution preview before the Cycles final.

### 3.9 What goes to Nick, and when

He sees each of these before it goes anywhere:
- the share card's build, at its gate;
- the social cut;
- the social still and the cover;
- the App Previews (he has the drafts);
- the recaptured screenshots;
- Frame B;
- marketing's profile redo.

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
| `Tools/video/take.sh <device> <take> [flags]` | One App Preview take through the take director, on the demo store: the .mov, and a .yavg.txt it checks for the sync flash and beat 0 | Copy the takes to `build/video/raw/<device>/`. `-StarhopTakeLead 5` gives a slow launch room before the flash. |
| `Tools/video/preview.sh phone\|ipad` | The App Preview, cut from those takes with music v3 | The cut list is `Tools/video/preview_cuts.py` (beats, crops, captions, pushes, touches); the film is `Tools/video/preview/main.swift`. Output in `build/video/preview/`. |
| SkyBanner (Debug, in App/) | The Star Map as one picture, from the demo store, no chrome: `-StarhopSkyBanner <png>` with Size, Scale, Insets, Route, Fit, Pan and Select (App/Debug/SkyBanner.swift's header) | Writes to the app's tmp folder, then quits. To show only some names, launch it on a copy of the demo JSON whose other titles are invisible (share-card main.swift's header). |
| `Tools/promo/share-card/main.swift` | The share card's mocks, from a SkyBanner render and a card JSON | Its header has the build line and the two skies' flags. |
| `Tools/storeshots/run.sh` | The store screenshots | `capture.sh` (the demo store) feeds `compose.swift`. Raws land in `build/storeshots/raw/<device>/`. |
| `Tools/shots/shoot.sh <routes>` | Gate shots, into the main checkout's `shots/` | Routes are `device\|name\|appearance\|launch args`. Arguments split on spaces, so use one-word matches. **It uses `@seed`, Nick's real library: gate only, never promo.** |
| `Tools/site/make-sky.sh` | The hero's sky (`site/img/sky-*`) from `sky.swift` | It's deterministic. The WebPs are cwebp at q92, `-sns 0 -f 0 -sharp_yuv`, so the faint stars survive. |
| `node Tools/site/gate-map.mjs site <outdir> desktop\|phone\|reduced\|nojs` | The site hero's gate | Headless Chrome over CDP: the pointer, touch, a vertical drag, Reduce Motion, no script. It prints console errors and frame times. |
| `Tools/site/shoot.mjs`, `check.py` | Page shots at any width; the site's link, size and privacy checks | |
| `Tools/icon/sand_icon.py` | The icon: `sheets` for review, `--app` to write it | It imports `round2.py` and `round4_sand.py`; keep all three. |
| `Tools/promo/review/gate-shots.sh` | Gate shots on the demo store from any checkout's Debug build | `CHECKOUT=<worktree> Tools/promo/review/gate-shots.sh <routes.txt> <out dir>`; lines are `device\|name\|args` (phone, max, ipad, ipad11, duo), and only the first two bars split, so arguments may carry their own. It waits for the demo library before the first shot. |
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
  - Every social and trailer cut ends on "Download on the App Store"; the App Previews end on the lockup alone.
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
| The 1.0.1 build | `.claude/worktrees/codex-101`, branch `release-1.0.1`. Its Debug app is in `build/DerivedData` there. |
| The App Preview takes and drafts | `build/video/raw/phone`, `build/video/raw/ipad` and `build/video/preview/`, in this worktree |
| The 1.0.1 gate's shots | `build/gate-101/` in this worktree (`shots/`, `shots-ipad/`, `shots-duo/`, `shots-fix/`) |
| The share card | `docs/design/share-card.md` and `share-card/`; its skies and work files in `build/share-card/` |
| Marketing's social art | live v1 in `docs/marketing/social/`; v2 in the main checkout's `build/social-profile/v2/` |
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
