# Starhop: the lead's handoff

Written 2026-12-01, evening, by the outgoing lead: the Claude session that built M0 to M3, shipped 1.0 and started 1.0.1. Read this first; it's written so you can start without asking anything. `docs/status.md` (newest at the top) has the detail behind every line here.

## What Starhop is

A planning companion for DJs who prep. It sits beside the DJ app they play in (djay, rekordbox, Serato, Engine) and never touches audio:
- save the transitions you know work ("Ritual > Saving Up");
- see the library as a night sky of songs, with those links drawn;
- get BPM and key on every song;
- check whether two songs should mix;
- build sets;
- on the night, Booth shows the next songs you've proven, and a way to any request.

It's one SwiftUI app for iPhone, iPad and Mac (iOS and macOS 26+), with iCloud sync, free to start, and Starhop Pro as monthly, yearly or lifetime.

Nick is the developer: a student and a college DJ. He approves what's consequential and comments on TestFlight builds; you run everything else.

## Where things stand (2026-12-01, evening)

**Live:**
- **iOS 1.0** is live in 174 regions, released quietly on Nov 30. Store build 1171 from 0cd7091, tagged `v1.0`.
  - The page: https://apps.apple.com/us/app/starhop-dj-transition-map/id6835251078
  - The subtitle is "Know what to play next". It has no ratings yet.
- **Mac 1.0** is in App Review, set to release itself when approved. Until then the store offers Macs the iPad app.
- **The site,** https://christoforakis.com/starhop/, was redeployed today. It has the new hero sky with the live Star Map (the demo library's own layout, lit around the cursor) and Nick's name in "Made by a DJ". The commit is christoforakis-site eadaf59, from main dcaf0f2.

**On main for 1.0.1, not shipped:**
- The wordmark (round 5b) in About, under the app icon, and as the iPad sidebar's title.
- The three-star hop is retired everywhere: the icon tile on Plans and the Map's welcome, section symbols on the empty Library and set, and no mark in the inspector.
- `asc.py iap-image`. The three purchases' promotional images are uploaded (PREPARE_FOR_SUBMISSION), so they go to review with 1.0.1.

**On branch `release-1.0.1`** (worktree `.claude/worktrees/codex-101`, at ec0d040, not merged into main):
- **f676d41, the rating star:** one star lit a point at a time replaces the flames everywhere; the Mac's Rating menu says "%lld of 5".
- **6446f6a, Booth v3.1:** the map band, the cue sheet, the note in italics, unlabelled options, and Mixed In as a springy crossfader. Codex built it. Its strings are approved in `Tools/strings/approved.txt`.
- **50ff08a, a UI-test fix:** the star is its Form row's only accessibility element, so the element reports the whole row's frame, and the tap helper now aims from the row's leading edge. The star itself was fine.
- **d69fdce, the take director, merged:** `-StarhopTake` and its flags (`App/Debug/TakeDirector.swift`, `TakeTiming` in StarhopCore). Codex built it; I reviewed it.
- **The art director's gate on d69fdce** sent Booth back with three fixes, passed the star, and found that the sync flash didn't record. All of it is in:
  - **c2149a8:** the flash holds 50 ms, because `recordVideo` writes a frame only when the screen changes. The cap's spring starts 0.15 s before the drop.
  - **9e112de, `Tools/video/take.sh`:** records one take on the demo library and reports the flash, beat 0 and the longest gap.
  - **4556f7a, the Booth fixes (Codex):**
    1. iPhone landscape shows Up Next without scrolling: the band gives way, the fader is 72 pt and Back and Request 52 pt.
    2. Every title sits on the content column; an empty time cell had collapsed.
    3. Now's title shrinks to 85%, then wraps to two lines.
    4. Option titles shrink before they wrap.
  - **f6e5ba5, the takes on App Preview v3** at 126 BPM (jot-flames Saves on bar 9, song scrolls to Mixes Into, route runs from Velvet Static). video.md has the lines (58e67a6).
- **Checked on 58e67a6:**
  - `Tools/verify.sh --quick` passed. pkg-core's first try missed only `ImportMatchingScaleTests`, the timing test that misses under load.
  - Release builds compile for iOS and the Mac.
  - BoothTests, BoothLiveActivityTests and EditingTests pass on starhop-phone.
- **The recheck's fixes, merged at 82612a9** (and ec0d040, a SidebarTests fix for 27.2):
  - **c2bd794, Booth's option titles:** in two columns the leading column is "set" plus 8 pt, and titles shrink before they wrap or cut and never break inside a word. On iPhone portrait they try 85% before the cut. Where a word doesn't fit at 85%, the whole title scales (to 70%), not just that line.
  - **504d574, one Show Sidebar on the iPad's roots:** iPadOS 27.2 draws its own, so ours shows only before 27.2. SidebarTests now requires exactly one. `Tools/uitests/run.sh ipad13` runs on starhop-ipad13 (27.2).
  - **Checked on 82612a9:**
    - verify --quick passed (pkg-core and pkg-analysis on the serial retry, the timing tests).
    - BoothTests and BoothLiveActivityTests pass on the phone.
    - SidebarTests passes on starhop-ipad (26.5), and its per-root check passes on ipad13 (27.2).
  - **Open, on ipad13 only:** `testTheInspectorUprightPutsTheSidebarAway` doesn't hold on 27.2. Launched into the Library with `-StarhopSearch Wasted`, the inspector already shows the song, so the sidebar starts away. It's the test's setup, not the sidebar button. Also on 27.2: a Library row's VoiceOver label starts "Play Preview, …", because the preview button is folded into the row. Add it to the accessibility list below.
- **The art director finished its round** (Dec 1, night). Its branch is merged into main at 5637444, and its handoff is `docs/handoff/art-director-2026-12-01.md` (section 3 is 1.0.1).
  - **Done:** the share card's spec and mocks; the App Preview edit (`Tools/video/preview.sh`; phone and iPad drafts, 29.5 s, held until Nick has looked); every take on the phone; the Booth recheck in `docs/design/booth.md`.
  - **The recheck, round 2, on ec0d040** (booth.md, merged at 00c46fc): one Show Sidebar on every root of both iPads, and the phone's long titles follow the rule.
  - **Owed by the next art director:**
    - the Duo flat (open it with `set_posture` first; the tests leave it closed, and the shot came out black);
    - "Lemonade Lido" on the 17 Pro in portrait;
    - six of the seven iPad takes and the One Song still (sky-arrive is retaken), with `song` at `-StarhopTakeLead 5`;
    - the store screenshots and Frame B. They don't wait for the share card and can be shot on ec0d040.
  - **A tools bug to look at:** the first launch after a fresh install sometimes has no demo store yet. The 17 Pro's shot came up as the empty library's welcome, and the next launch was fine. It's probably also why One Song's take is empty. Check that `take.sh` and the shots tools make a throwaway launch and wait for the demo library before the real one.
  - **Open:** through `take.sh`, `-StarhopMapMode onesong -StarhopFocus Glasshouse` draws no tree on shots-max; frames stop about 5 s after launch. A plain launch draws it by 12 s, and the iPad 13 draws it. The art director uses a still for that bar; the throwaway first launch's state is the likely cause.

**Decided today, for 1.0.1:**
- Nick approved Booth v3.1 and the rating star.
- The art director's seven art pieces: the purchase art, the retention image, store screenshots in Starhop Semibold, the Header and Search Results art, Frame B, the site, and storyboards v3.
- A Product Page Optimization test of Frame B.
- The art director ruled both glass-audit calls as no glass.

**Marketing** has gone to a new, separate Claude session that started from the brief (now `docs/marketing/archive/brief-for-the-marketing-lead.md`); since Dec 3 it works from `docs/marketing/plan.md`, the one plan. You support it: App Store Connect changes, offer codes and site deploys go through you. Nick's accounts are TikTok, Instagram, YouTube and X. He won't use Threads or Bluesky.

## Your first job: ship 1.0.1, with the share card, as soon as it's ready

Nick, Dec 1 at night: "I'd like to fold it into 1.0.1, and ship it ASAP." So 1.0.1 carries the share card too, and there's no date to wait for: submit when everything below has passed. Earlier that day he said "once all that is finished, deploy it, put it on the App Store". Take the two together as his yes for 1.0.1's store build and submission once the art director has passed everything. Ask him one line before you submit: manual or automatic release. 1.0 used manual.

**Steps, in order:**
1. **Finish Booth v3.1 on `release-1.0.1`.** The gate's fixes are in, verified and UI-tested (above). The art director is reshooting the frames they touch.
   - If it passes, merge `release-1.0.1` into main, remove the codex-101 worktree (`git worktree remove`; the cleanup script only handles `agent-*`), and run `Tools/cleanup-worktrees.sh`.
   - If not, make its fixes (Codex for anything sizeable) and repeat: verify, the three UI test classes, then its reshoot.
   - The new art director's first shoot is that recheck (its handoff, 3.1, "Owed").
1b. **The share card, into 1.0.1.** Why it matters is in `docs/marketing/archive/playbook-strategy.md`, section 9.
   - **The design is done:** `docs/design/share-card.md` and its mocks (`docs/design/share-card/route.png`, `set.png`). One ruling: the path keeps its keys' colours, as the Star Map draws a lit route, not gold.
   - **Codex is building it** (started Dec 1, night), on branch `share-card` in `.claude/worktrees/codex-share`, cut from `release-1.0.1` at ec0d040. Nothing is committed there yet.
     - Its brief: `build/codex/share-card-prompt.md` in the main checkout. Its report lands in `build/codex/share-card-report.md` when it finishes; if that file isn't there, look at `git -C .claude/worktrees/codex-share status`.
     - It builds: the card's own sky lifted out of SkyBanner, the names filter, the card view, the 1080 × 1920 PNG through `Transferable`, a Share button in Find a Path (`route.share`) and Star Map (Image) first in a set's Share menu (`set.share.starMap`), the strings (approved), unit tests, a UI test, and the Debug flag `-StarhopShareCard <png>` with `-StarhopShareCardRoute` or `-StarhopShareCardSet`.
   - **Codex finished** (Dec 1, night). Its work is uncommitted in the worktree; the report is `build/codex/share-card-report.md`, and its cards are in the worktree's `build/share-card/`.
     - It couldn't run xcodebuild in its sandbox (SwiftPM's nested sandbox), so it compiled the sources directly. The Mac app aborted before the Debug flag there, and it rendered through a headless harness instead. Nothing is verified yet.
     - It measured 18 ms for the render and about 0.6 s cold, from loading to PNG. Time tap-to-sheet on a real phone.
     - First look, mock beside build (`build/codex/cmp-route.png`, `cmp-set.png`): the type matches closely. The path draws smaller than the mock, with two names under their stars. The set's lit path is much dimmer than the mock's rainbow, so the lane or the route's glow may not be drawing at full strength. That's for the art director's gate.
   - **Your part:** review the diff against the spec, then verify, Release builds for iOS and the Mac, and the UI tests (the new share test, plus SetTests or wherever the set menu is driven). Commit on `share-card`, merge it into `release-1.0.1`, and hand the art director its gate (its handoff, 3.2).
   - **Simplified (new lead, Dec 1):** nothing ships without all three pieces, so once the card's diff is verified, `share-card` goes straight into main (release-1.0.1 is its ancestor) and the gate and the shoot run on main. Gate fixes land on main. One branch, not three.
   - **The campaign link's provider token isn't known yet.** It's one constant, `ShareCard.providerToken` (or what Codex named it). While it's empty the card's message carries the plain store link, so a build without it still works. Fill it from App Store Connect: App Analytics, Campaigns, the link generator's `pt=`. That needs Nick signed in to App Store Connect in the browser.
   - It doesn't have to appear in the previews or screenshots. The art director decides whether a screenshot earns it.
2. **One store build, not three.** A `--store` build also lands in the Internal TestFlight group (1171 did), so it's both Nick's TestFlight build and the one App Review gets. Skip the interim internal-only uploads: once the code is final, run `upload-testflight.sh --store` from a detached `build/release-wt`, with What to Test in `Tools/release/whats-to-test.txt`. A fix after that is another `--store` build with a higher number. Screenshots and previews are metadata, so the binary doesn't wait for the shoot.
3. **The take director is built** and on release-1.0.1, on App Preview v3's beat map at 126 BPM (`docs/marketing/store/video.md`, "The take director", has the launch lines and v3's bars). It's a DEBUG-only `-StarhopTake` that makes the app perform each preview take on the beat, with a 50 ms white flash two beats before beat 0 for the edit to sync on. `Tools/video/take.sh` records one take.
   - If the art director wants the booth-mix cap timed differently, it's `faderTravel` in `BoothCrossfader`'s `.takeDirector` call (0.15 s now).

   Then **the art director shoots on that build:**
   - the App Previews (storyboard v3, music v3), and the Jot Saved capture they still need;
   - the store screenshots for iPhone, iPad and Mac, recaptured with the star;
   - Frame B;
   - the social still and cover.
4. **App Store Connect, for 1.0.1** (`docs/marketing/app-store/listing.md` has every field):
   - **The version.** Create 1.0.1 for iOS and macOS. The description's Paste Notes line says "your ratings" (listing.md's "Description update for 1.0.1"). Write What's New in Nick's style.
   - **Screenshots:** `asc.py screenshots`.
   - **App Previews:** asc.py has no preview upload. Add one, modelled on `screenshots`, or use the browser.
   - **The Header and Search Results art:** `docs/marketing/store/promo/header-3840.png` and `search-results-1920.png`, on the version page.
   - **The retention message:** "Cancel: everything stays", with `promo/retention-3840.png`; the words are in `docs/marketing/store/store-features.md`. It needs Nick signed in to App Store Connect. The built-in browser can't pick a file, so ask him to drop the image in, or use Claude in Chrome with his OK.
   - **Add the three purchases to the submission by hand.** Their new images ride with them. This was 1.0's lesson in `docs/release.md`: a version's products and their changes don't join the submission by themselves.
   - **After approval:**
     - promote Pro Yearly and Pro Lifetime on the product page;
     - start the PPO test, today's first frame against Frame B, for 30 days;
     - publish the Mac's accessibility labels (the draft is saved) once the Mac version is out.
5. **Store build and submit:** `upload-testflight.sh --store`, attach it to both 1.0.1 versions, check the draft, submit. Nick does any sign-in.

## The sessions you work with

- **The art director:** a standing Claude session that owns every visual: frames, video, store art, the site's look, and the gate on every screen a user sees. It works on branch `ad/m3-design` in `.claude/worktrees/ad-m3`, and you merge that branch into main. Nick is starting a new art director with you. It starts from its own handoff, `docs/handoff/art-director-2026-12-01.md` (if the path differs, look in `docs/handoff/`).
- **The marketing lead:** a standing Claude session ("Starhop marketing strategy"), running from the brief above. Its playbook is merged on main (`docs/marketing/playbook/`, `docs/marketing/social/`), and it commits on branch `marketing/playbook` in `.claude/worktrees/marketing`. You merge that branch when it asks, never during an upload, archive or verify. Its social profile art hasn't been through the art director's gate.
- **Codex** (OpenAI's coding agent) for rote and well-specified code. Nick is happy to spend that plan freely.
  - The CLI is `/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex`. Run it as `codex exec -m gpt-6.2-sol -c model_reasoning_effort=xhigh -s workspace-write --add-dir <repo>/.git -C <worktree> -o <report.md> - < <prompt.md>` in the background.
  - Give it a worktree of its own, a spec file, exact files and house rules, and tell it not to commit.
  - **Its sandbox can't run `Tools/verify.sh`** (the lock is in the main checkout's build/) and can't build with the default module caches. So it type-checks, and you run verify, review the diff and commit.
  - Today it built the rating star, Booth v3.1 and the site's map, each in one pass from a spec. Keep taste and review with Claude.
- **Claude budget:** not a constraint for this sprint. Nick has a limit reset to use (Dec 1). Still give rote code to Codex: it runs in parallel and keeps your context for review and taste. The Nov 16 model routing (Sonnet and Haiku subagents to save usage) and the usage-pacing memory are off for this sprint; pick the model that fits the job, Opus or Fable for reviews and taste.

## Branches and worktrees

| Branch | What it is |
|---|---|
| `main` | Everything shipped and merged. Tag `v1.0` is 1.0's store build. |
| `ad/m3-design` | The art director's working branch (worktree `.claude/worktrees/ad-m3`). Merge it often; it's docs, site and Tools only. Last merged at 5637444. |
| `release-1.0.1` | The star and Booth v3.1 (worktree `.claude/worktrees/codex-101`). |
| `share-card` | The share card, being built by Codex (worktree `.claude/worktrees/codex-share`), cut from release-1.0.1. Merge it into release-1.0.1 once it passes. |
| `perf-scale` | Two unmerged commits from Nov 28: big-library timing tests (Star Map first draw, Jot and Library search per keystroke). Merge it when you next look at performance. |
| `analyzer-previews-300-wip` | Unmerged analyzer step 4b: the previews-300 tooling and labelling so far (Nov 18). The analyzer work resumes from it. |

Everything else was merged and deleted on Dec 1, along with old worktrees, old gate shots and pre-1.0 archives (about 5.8 GB). `build/release/1.0-1171` is 1.0's store archive; keep it, since crash reports need its symbols. `shots/` holds the art director's gate shots; the art bar points at them.

## After 1.0.1

- **1.1** (`docs/milestones.md`): Shazam capture, the community knowledge base, screenshot import, sharing, back-to-back listening, learned mix-check weights, and the CNN key model.
  - **My recommendation: lead with sharing,** a shareable route or set card. Every share is marketing, and the marketing lead will want it for January's campus-club wave.
  - **Nick moved the share card into 1.0.1 (2026-12-01, night).** Universal links and "Made with Starhop" in the CSV and set-sheet exports stay in 1.1.
- **Accessibility, held back from the labels:**
  - a VoiceOver walk of the common tasks;
  - Voice Control: Jot's key button speaks "Into plays in" but shows the key, and the Mac's Play buttons are all "Play";
  - Larger Text: the Star Map's names stop at 1.25x.

  Fix these, then claim the labels.
- **Analyzer leftovers:**
  - a drumless arpeggio preview gets a strong-pulse tempo;
  - the octave model loses to the rule;
  - previews-300 isn't finished.
- **Flaky tests:**
  - `ImportMatchingScaleTests` (around line 100) failed on a clean HEAD for Codex;
  - `SprintTests/testFindAPath` is flaky under load.

## Read in this order

1. This file, then the top of `docs/status.md`.
2. `docs/release.md`: archives, uploads, the store export, App Review, and the lessons from 1.0.
3. `docs/lessons.md` and `docs/decisions.md`.
4. `docs/spec/`: product, architecture, data model, design and monetization. Read the others when you reach them.
5. For any screen: `docs/design/` (the art director's specs). For the store: `docs/marketing/app-store/` and `docs/marketing/store/`.

## Nick's rules

These are from Nick and are still standing. The project memory, which Claude Code loads here, holds more of his preferences; read it.

**Keys, accounts and money**
- Never read, print or commit `~/.appstoreconnect` or `~/.anthropic`. Only the release scripts (`Tools/release/`) touch the App Store Connect key.
- `AuthKey_3X68H7UJ89.p8` in this folder is a temporary MusicKit key for the web prototype. Never print or commit it.
- Nick does every sign-in. Never type his passwords, keys or payment details. App Store Connect agreements, attestations and contact fields are his to click and type.
- **Configuring App Store Connect and the developer portal is yours to do without asking.** Tell him afterwards, in chat and in `docs/status.md`.
- **Internal TestFlight builds:** archive and upload them freely.
- **Store builds (`--store`)** need his yes per version. He gave it for 1.0, and for 1.0.1 on Dec 1.
- **His yes first:** external TestFlight, App Review submissions, site deploys, public posts, new accounts and any spending.
- Claude buys nothing.
- **Downloads:** a blanket yes, from trusted sources only. Say afterwards what you downloaded and from where.
- **Never put** a tester's email or Nick's personal details in the repo, a commit, a brief, chat, or a request to any outside service, Codex prompts included.
- **Don't publish** `DJ notes.segue.json` or `DJ notes.enriched.segue.json`: they're Nick's real library.

**Words**
- Every word a user sees goes in `Localizable.xcstrings`. New strings don't wait for Nick: add the key to `Tools/strings/approved.txt` and list the new words in the status note.
- Nick's writing style (the `my-writing-style` skill): no em or en dashes, short, contractions, point first, plain register.
- Wording and design calls don't wait for him. Decide with the art director, ship, and note it. He approves the consequential things and comments on TestFlight.

**Quality**
- The bar: "beautiful, magical, intentional, functional", and never slop or anything that looks AI-made.
- Run `Tools/verify.sh --quick` before calling anything ready.
- Audit every surface, including screens Nick hasn't seen.
- Promo waits for Nick's look before release.
- Apple's SF and New York fonts: no derived outlines.

**This Mac is shared** with Nick's other apps' agents (Lagoon Air, Meds Ahead, Filuma):
- **Simulators:** at most two Starhop simulators booted. Reuse them; never create or delete them:
  - starhop-phone `D4680B39-4477-4588-97E9-897D1DBEFB1C`
  - starhop-ipad `E241C8FC-F418-4CBD-A082-ACCAB379564B`
  - starhop-shots `33830452-61E8-4729-A6A1-62A1270442B8`
  - starhop-shots-max `AC194B37-4419-4F40-B208-4F535EE4882E`
  - starhop-ipad13 `ECDB0035-11EE-4993-B848-8DCDF8426C0F`
  - starhop-duo `CFDDDA22-E561-4A10-954A-D4F2ACF4E9EE`

  Build with `-destination id=<UDID>` and shut them down when done.
- **Other apps:** never touch their simulators or worktrees. `/Users/nichris/Desktop/Lagoon Air` is read only.
- **Processes:** stop only processes you started, by PID. Never `pkill -f`. Time-limit commands with `Tools/time-limit.sh <seconds> <cmd>`, never a perl alarm (`docs/lessons.md`).
- **`Tools/compiler-guard.py`** runs as a watcher, started by the hook in `.claude/settings.json`. Leave it and `build/compiler-guard.pid` alone.
- **The Mac Debug build shares a container with Nick's TestFlight app:** always pass `-StarhopScratch YES`. `-StarhopDemoStore YES` is also scratch.
- **Shots of Nick's real library** may be used for a gate in build/. Anything that ships or leaves the machine uses the demo library.
- **Merges:** never merge into a checkout while verify runs there. Uploads run from a detached worktree (`git worktree add --detach build/release-wt origin/main`, then `upload-testflight.sh` there), so commits to main in the main checkout don't touch a running upload; only that worktree must stay still. Run `Tools/cleanup-worktrees.sh` after every merge, and check `df` before starting agents.
- Don't keep work in `/private/tmp`.

## Environment

- **Tools:** Xcode 27.2, XcodeGen (run `xcodegen generate` after adding files; the project isn't in git), Node (for `web/`), Python 3.14, and Blender 5.3 from Steam (for the video's sky; `blender-steam` in memory).
- **Team** 8G2SF9YU87.
- **IDs:**
  - bundle ID `com.christoforakis.starhop`;
  - iCloud container `iCloud.com.christoforakis.starhop`;
  - App Store Connect Apple ID 6835251078;
  - the subscription group "Starhop Pro" is 22635809;
  - products `com.christoforakis.starhop.pro.monthly`, `.yearly` and `.lifetime`.
- **The site:** `site/`, deployed by `site/deploy.sh` into the christoforakis-site repo's `starhop/` folder; Cloudflare Pages publishes it in about 30 seconds. Its map data is rebuilt by Tools/site's `export-starmap`; the command is in the file's comment.
- **New debug flags this round:** `-StarhopInspector YES` opens the inspector. `-StarhopDemoEmptySet YES` adds an empty set, "Friday warm-up".
- **The video:** `Tools/video/` (the film, Blender sky, music in `build/music`, a Windows render kit for Nick's PC). The art director runs it.

## Reporting back

End each stretch of work with a short note at the top of `docs/status.md`, and the same in chat:
1. What only Nick can do or decide.
2. What changed, with commit hashes.
3. What ran and passed, exactly.
4. What only a device or a person can check.
