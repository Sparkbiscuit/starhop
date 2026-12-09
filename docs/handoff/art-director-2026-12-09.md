# Art director: handoff, 2026-12-09

Written by the outgoing art director for the session that carries 1.2. It covers what's final, what's open for 1.2 in order, the tools, the gate, Nick's taste, and where everything lives. The standards live in their own docs, which this file links. Anything written nowhere else is written here. Facts match docs/plans/1.2.md and docs/decisions.md as of main 854b8e47 and later.

The start prompt is [art-director-prompt.md](art-director-prompt.md). The last handoff, [art-director-2026-12-01.md](art-director-2026-12-01.md), still holds the older pipelines (the social cut, the PC render kit, the site sky), and its sections 4 and 8 still apply where this file doesn't replace them.

Nick, on Dec 9, to the three sessions: "Thank you very much, truly, you've all done fantastic work."

## 1. Start here

### Read in this order

1. This file.
2. [art-director.md](../design/art-director.md): the role, the four kinds of call, pass and fail, and habits.
3. [art-bar.md](../design/art-bar.md): rule 16 (no template furniture), and the template test, run first on the whole frame.
4. [nick-ledger.md](../design/nick-ledger.md): everything Nick has said about the app's look. Note:
   - **N28 is amended (Dec 9):** "We can do tips and we can do a walkthrough if we need to. As long as we actually need to." Visible doors still come first, and a tip covers only what a door can't.
   - **N8:** names take one line, but sentences wrap.
   - **N23:** one meaning per tap.
   - **N41:** no template furniture.
   - **N42:** no flames anywhere.
   - **N44:** no emblems.
5. [docs/plans/1.2.md](../plans/1.2.md): the release, its date and Nick's answers.
6. [1.2-art-director.md](../design/1.2-art-director.md): the view behind 1.2, the walk's design findings, and the calls.
7. The five 1.2 specs (section 3.1).
8. Section 6 below, Nick's taste in promo, store and video.

### What changed since 2026-12-01

- **1.1, 1.1.1 and the Mac 1.0 shipped.** 1.1.2 is in App Review (section 2).
- **The store listing was the download leak** (section 2, the search card). That's the biggest lesson of the month.
- **Social stills look like the app's own Star Map** (Nick, Dec 3).
  - There's no "visualized with Starhop", no end card and no availability line, and the layouts vary.
  - Skies are occasional, and marketing's plan holds new skies and carousels until Jan 10.
  - Nick's own footage may be graded, stabilized and captioned: "It can look nice and polished, it just can't look like unsupervised, human out of the loop claudeslop".
- **Marketing's plan, through Jan 10,** is video of Nick mixing two named songs. The AD cuts his clips (section 3.6).
- **The 1.2 specs are written,** and building waits for Nick's go: "Don't start building yet".

### Worktree, branch and messages

- **Worktree:** `/Users/nichris/Desktop/Starhop/.claude/worktrees/ad-m3`, branch `ad/m3-design`. The lead merges it. It holds docs, site and Tools only.
- **Git:**
  - Run `git merge -q main` before any work.
  - Never stash and never push.
  - Commit only your own files.
  - End each commit with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
  - Docs-, site- and Tools-only commits skip `Tools/verify.sh`, and the commit says so.
  - When the lead freezes main for a verify or an upload, keep your commits on your branch until it reopens.
- **The shell:**
  - Start every command with `cd /Users/nichris/Desktop/Starhop/.claude/worktrees/ad-m3 &&`, since the folder resets between calls.
  - It's zsh, so an unmatched glob is an error.
  - Guard removals as `rm -f "${DIR:?}/file"`. A bare variable trips the safety check.
  - Make multi-line edits with a short Python script in the scratchpad, never inline with quotes.
- **The lead** is the "Starhop 1.0.1 release" session, unless its own handoff names a successor. **Marketing** is "Starhop marketing strategy". Message both with SendMessage, using the `from` id on their latest message, or ListAgents.
  - Lead with the verdict, then the commit and paths.
  - Keep messages short, with no em or en dashes.
- **Nick** works over Remote Control on his phone. Keep pictures phone-sized (under 30 MiB), and put any question, with its choices, at the end of your message.

### The rules that bind

- **Promo waits for Nick.** Every new promo piece (store art, frames, previews, the icon) goes to him before it goes anywhere. Exceptions:
  - re-cuts within Apple's rules;
  - store frames under a direction he has already approved. Nick's "DEFINITELY fix whatever is wrong with our app store listings" (Dec 9) covered 1.1.2's.
- **Other design and wording calls are yours.** Log them as "art director's call; Nick may overrule". New app strings go to `Tools/strings/approved.txt`.
- **Never edit `App/`.** A fix that needs app code goes to the lead.
- **Real artist and song names may appear in social posts only** (famous-set skies, Nick's own clips). Never in the app, the store or App Review material. Promo comes from the demo store, or it's drawn. Check with `Tools/storeshots/demo/check_names.py`.
- **Never capture Nick's private screen, and never wake or unlock his Mac.** Stay headless: no windows brought forward, and no computer use.
- **Never read or print `~/.appstoreconnect`, `~/.anthropic` or the repo's `.p8`.** Never put a tester's email in the repo or in chat.
- **Never commit "DJ notes*.segue.json"** or any djay library data.
- **The simulator lock:**
  - `build/shots.lock` in the main checkout, held 15 minutes at most;
  - two Starhop simulators booted at most;
  - never create or erase one;
  - wait for the lead's word when its verify holds them.
- **Don't deploy the site and don't post.** The lead and marketing do.

## 2. What's final (Dec 10)

| What | State | Where |
|---|---|---|
| iOS and Mac 1.1.1 | Live since Dec 6. That includes the Jot accessibility fix (gated twice) and the funnel: Open Set on every done page, Make a Set from Paste Notes and Read Screenshots, the plans after the first songs, and Booth always in a set page's bar on iPhone with Edit in the title menu | art-gaps.md, "For 1.1.1" (both sections) |
| iOS and Mac 1.1.2 | Waiting for Review, build 1878. It's the rating-prompt fix and the store listing fix | decisions.md, Dec 9 late |
| **The 1.1.2 listing** | **No Search Results asset and no App Previews,** so search shows the first three portrait frames. The frames:<br>• iPhone: Song page ("Know what to play next"), Booth ("Keep it open beside the decks", Pro), the route, the sky, then the rest.<br>• iPad: the sky with the inspector, then Booth, then the set.<br>• The Mac: led by Booth.<br>The Header is kept (the Keys wheel with "Friday at Kiln" lit, no text). The subtitle is "Remember every mix that works" | `build/storeshots/out-1.1.2/` (the main checkout), composed from `Tools/storeshots/ppo-1.2.json` |
| The search card lesson | Search shows the Search Results art, or an autoplaying App Preview, in place of the frames. Ours were dark skies and read as a stargazing app (1,290 impressions became 39 page views, Nov 8 to Dec 7). Every search slot must say "DJ" at thumbnail size, with a DJ word in each caption | `build/storeshots/out-1.1.2/search-card-now-and-proposed.jpg`. Memory: store-search-card |
| Famous-set skies | The app's own sky export at scale 3, the title in SF Pro, placed somewhere new each time, with no fork labels. Sky #2 (Swedish House Mafia, Ultra 2013) went on X on Dec 4 | `Tools/promo/sets/app_sky.sh`, `title.swift`; skies.md; `build/marketing/posts/shm-ultra/` |
| The icon | One hop, round 4 (Nick's pick). Unchanged | `docs/design/icon.md`; `Tools/icon/sand_icon.py` |
| The wordmark | Round 5b, the stardust comet off the r | wordmark.md |

## 3. Open for 1.2, in order

The dates (plans/1.2.md):
- Nick's go on building is still to come.
- The work happens in branches from Dec 12 to Jan 3, with the AD gating each piece.
- One TestFlight build reaches Nick around Jan 4.
- Submit Jan 11, live Jan 19. The hard stop is Feb 1.
- If time runs short, the doors and fixes ship as 1.2 and the two moments as 1.3.

### 3.1 The specs, and what the builder will ask

Each spec ends with its strings, its shots and its tests. The builder works from them, and its questions come to you through the lead.

| Spec | Plan items | What the builder will ask, likely |
|---|---|---|
| [booth-door.md](../design/booth-door.md) | A1, A4, A6 | iOS 26.0 has no accessory, so the capsule fallback takes the same three states. With a night and a preview at once, the night wins, with play/pause trailing. How the slot grows at AX sizes. The "New:" line shows after an update only (Nick said yes) |
| [doors.md](../design/doors.md) | A2, A3, A7 | Add a Song's typed fallback with no Apple Music access. Numbered selection on iPad and the Mac. Check a Pair's verdict, which is the Try Next row's line plus Jot It and Share. The glossary lines |
| [reveal.md](../design/reveal.md) | B10 | The 8-song threshold. Fact priority and the trivial-fact cutoffs. Reduce Motion. `-StarhopReveal YES` for shots |
| [share-tonight.md](../design/share-tonight.md) | B11 | Needs art-gaps 21 first (a long lit route stacks names). The place sheet. "+ n more" past 16 songs |
| [sample-visit.md](../design/sample-visit.md) | Decision 2 (b), planned | The sample night starts two songs in (Tidewater, then Glasshouse, with Low Orbit up next). "Back to your sky" stands where End is. Nothing is kept from the visit |

Also in 1.2, specced before this month:
- plans-screen.md "1.2";
- onboarding.md "1.2" (page 4's question; add Add a Song to its list);
- whole-names.md (the density pass);
- the import done sheet's template fix (art-gaps.md, "For 1.2");
- art-gaps 3, 5 and 21.

The lead writes the logic specs (5, 8, 12). Doors.md's audit table names the deep links and Check a Pair for item 12.

### 3.2 The gates

- **The same discipline as the 1.1.1 funnel:**
  - each piece's frames at Large and AX3, phone and iPad;
  - landscape where layout changes;
  - every frame beside its earlier twin;
  - a written record in art-gaps.md (verdict, what passes, numbered fixes, the re-shoot list);
  - then a re-gate.
  - Tools: `Tools/promo/review/gate-shots.sh`, `contact.swift` and `crop.swift`. A pixel diff is a ten-line Swift file (art-gaps' Jot gates used one).
- **The fresh-eyes walk runs again on the candidate** (the lead runs it). Gate its frames, as you did the first walk's in build/research/first-run-1.2/.
- **Watch for tips creeping in.** N28 now allows a tip when it's needed. "Needed" means the re-walk still fails after the door is visible.

### 3.3 C17, the store work for 1.2

- **Frames:**
  - Fold `ppo-1.2.json`'s order into `config.json`, which still holds 1.1.1's (song, sky, route). The 1.1.2 listing came from ppo-1.2.json.
  - Then shoot 1.2's frames on its candidate (`Tools/storeshots/run.sh`). The new things that earn a frame are Booth's spot above the tab bar, a screenshot becoming a set (10-screens already shows "Make a set from these songs" on, via `-StarhopMakeSet YES`), and possibly Share Tonight or the reveal.
  - Keep the first three as three DJ screens.
- **The search card:** no Search Results art, unless one wins at thumbnail size beside the three frames. Check `search-card-now-and-proposed.jpg` before adding any.
- **New App Previews** (iPhone 6.9", iPad 13"): they open on Booth and reach the Song page by 3 s, and only then the sky. Autoplay in search shows the opening seconds, so the poster doesn't save a sky opening.
  - It's a re-cut through the take director (`Tools/video/take.sh`, `preview.sh`, `preview_cuts.py`), with music v3.
  - It goes to Nick before upload, since it's a new cut.
- **The Mac set:** it leads with Booth. If 1.2 changes the Mac's Booth, re-shoot it. The Mac capture needs Nick's Mac awake, so ask the lead when.
- **What's New and the event text** are the lead's and marketing's. Check their words against the frames.
- **Apple Ads** (marketing's, docs/marketing/apple-ads-1.1.2.md) shows the listing's own frames. Any custom page made for ads gets the same three-DJ-slots rule.

### 3.4 The icon variant round (for a store test with 1.2)

- **Nick said yes to drawing it:** "Whatever you gotta do, go for it". He sees it before any test, and the shipped icon changes only on his word.
- **The first pass isn't good enough** (`Tools/icon/variants.py`, `docs/design/icon-variants/sheet.png`):
  - a bolder hop reads as paint;
  - a dark sounding plate in place of the nebula loses the intricacy;
  - neither says "DJ".
  - (A closer window can't work, since the hop already spans the tile.)
- **Next:** a wider round with `/tails-plus` (Nick offered it). Research and spread first, keeping the icon.md lessons:
  - intricacy;
  - a craft with a source;
  - no spikes or emblems;
  - the silhouette tested at 29 pt;
  - Tinted and Clear checked for meaning.

  Show Nick concept sketches before any final. The winner goes into the 1.2 binary as an alternate icon, with Product Page Optimization testing it against One hop.

### 3.5 Re-shoots after the 1.2 build

- The store sets (3.3).
- The press images (`docs/marketing/press/README.md`, "To refresh them"; the App Store image is the sky frame, out/iphone/02-sky.png under config.json today and 04-sky.png once 1.2's order is folded in; update the README when you fold it).
- The site's screens, if Booth's spot changes the phone frame the site uses (`Tools/storeshots` writes `out/site/`).
- The share card's mocks, if the set card changes for Share Tonight.

### 3.6 Nick's footage and marketing's video

- **The pair clips:** Nick mixing two named songs (marketing's plan). He planned session 1 for Dec 5 or 6, but `~/Desktop/Starhop Footage/Session 1/` was still empty on Dec 10. When it lands:
  - cut 4 clips for launch week, and bank 3;
  - each opens on the blend already playing;
  - "Song A > Song B" in plain type;
  - a small "Starhop DJ" label while the app is on screen;
  - each platform gets its own trim, under 10 MB.
- **The pipeline is ready:** `Tools/video/pairs/pair_clip.sh`, with `pair_text.swift` and `find_clap.sh`. It was tested on generated footage only, so tune the layout (card or band, CAP_Y, INSET_Y, LABEL_Y) on the first real clip. Marketing's session kit names the pairs and djay's keys.
- **Marketing's limits through Jan 10:** no new skies, carousels or brand cuts, at most one agent-made post a week, and from Dec 19 one stitch a week of a known pair clip.

## 4. Tools added this month

| Tool | What it does |
|---|---|
| `Tools/promo/sets/app_sky.sh <set folder> <out.png> [scale] [fit]` | A famous set's sky from the app's own export, on the phone simulator under the lock. Scale 3, never higher |
| `Tools/promo/sets/title.swift` | The sky's title block (act, venue, date) in SF Pro, with no plate |
| `Tools/storeshots/ppo-1.2.json` | The 1.1.2 listing's order for iPhone, iPad and the Mac. Run `compose --config Tools/storeshots/ppo-1.2.json --raw <raws> --out <dir> --mode sets` |
| compose.swift's `"file"` field | A composed frame's file name when it isn't the raw's, so the upload order (asc.py uses filename order) is separate from the raw names other tools read |
| `Tools/storeshots/search-art.swift` | The 1.1.1 Search Results art. It's retired with the asset, and kept for a winning redesign |
| `Tools/video/pairs/` | The pair-clip pipeline (3.6) |
| `Tools/icon/variants.py` | Icon variants on the One hop figure, with a review sheet |
| Debug flags | `-StarhopMakeSet YES` (the review's switch on, in 1.1.1). `-StarhopReveal YES` is specced, not built |

## 5. The gate, additions

- **The search-card check:** before any store art ships, compose the first three frames (and the Mac's first) at search-thumbnail size beside the icon. Each must read as a DJ screen with a DJ word in its caption.
- **A frame that comes out identical to its old twin is a finding.** 1.1.1's 10-screens came out unchanged, because its scroll hid the new switch.
- **Re-shot raws vary:** the route frame's zoom drifted between runs. Compare against the approved frame, and keep the better one when the screen is unchanged.
- **`sips --cropOffset 0 0` centres the crop.** Use `1 1` for the top-left.

## 6. Nick's taste, additions since Dec 1

The earlier list is in the Dec 1 handoff, section 6. Since then:
- **Social stills:** the app's own look. No credits, no end cards, varied layouts, occasional. Story sentences go in the post, not on the picture. Real names are fine in social.
- **His footage:** polish is fine (grade, stabilize, captions). It just can't look unsupervised.
- **The store:** he wants the leak fixed, with no attachment to the old frames. Search must say DJ at a glance.
- **Tips:** allowed when actually needed (N28).
- **Diversity of ideas:** "if you or the AD or marketing need a little diversity and spice in your ideas, feel free to hit a cheeky /tails-plus. No pressure." Use it where a first direction feels safe: the icon, the reveal, Share Tonight.

## 7. Where everything lives (new or moved)

| What | Where |
|---|---|
| 1.2 plan and specs | `docs/plans/1.2.md`; `docs/design/1.2-art-director.md`, `booth-door.md`, `doors.md`, `reveal.md`, `share-tonight.md`, `sample-visit.md` |
| Gate records | `docs/design/art-gaps.md`: the "For 1.1.1" sections, and the open table |
| The first-run walk | `build/research/first-run-1.2/` (63 frames, the main checkout) |
| 1.1.2's listing | `build/storeshots/out-1.1.2/` (iphone, iphone-69, ipad, mac, and the search card comparison) |
| 1.1.1's listing, the Header and the old search art | `build/storeshots/out-1.1.1/` |
| The store test treatment (not run; superseded by 1.1.2) | `build/storeshots/out-ppo-1.2/` |
| The Mac's Nov 29 serif set (never upload) | `build/storeshots/out/mac-nov29-serif/` |
| The 1.1 raws (the route frame kept from them) | `.claude/worktrees/rc-11/build/storeshots/raw/` |
| Famous sets | `build/marketing/sets/` (CSVs and folders), `build/marketing/posts/` |
| The 1.1.1 funnel frames | `.claude/worktrees/agent-a249270a476893579/build/gate/1.1.1-funnel/` (it may be cleaned up) |
| Icon variants | `build/icon/variants/`, `docs/design/icon-variants/sheet.png` |

## 8. Traps, new

- **Two orders:** `config.json` holds 1.1.1's iPhone order and `ppo-1.2.json` holds 1.1.2's, the live one. A `run.sh` today composes 1.1.1's. Fold them together at 1.2's store run.
- **App Previews are removed** from the iPhone 6.9" and iPad 13" slots. Uploading the old ones would put the sky back in search slot 1.
- **The main checkout's Debug build** is whatever the lead last verified. For a store run on a candidate, build in this worktree (`xcodegen` and `xcodebuild` into `build/DerivedData`, as capture.sh does) and run `run.sh --no-build`.
- **The lead's verify holds two simulators** for about 16 minutes. Wait for its word before taking the lock.
- **Scratchpad tools vanish** when the session's scratchpad changes. The repo's `Tools/promo/review/` has contact and crop tools, so keep anything else worth reusing in the repo.
