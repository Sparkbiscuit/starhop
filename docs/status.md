# Status

Newest at the top.

## 2026-12-16, evening: 1.1.3 (1908) uploaded for iPhone and Mac

- **What:** 1.1.2 plus the whole-songs fix (below) and Read Screenshots on macOS 27.3's Vision (ee37877). Main 49c27d65 (merges 6d747bd and 49c27d6; 86703fd sets 1.1.3; be5b587 remakes the simulators).
- **Gate:** `Tools/verify.sh` default passed on 49c27d65, every stage on its first try (1230 s; record in starhop-verify). The first run missed MapLayout's 25 ms budget once (80 ms) at load 77 to 98, with StarhopCore unchanged since 1.1.2.
- **Simulators:** every starhop-* simulator was gone. starhop-phone (iPhone 17 Pro) and starhop-ipad (iPad Pro 11-inch M5) were made again on iOS 26.5, and run.sh, shoot.sh and HANDOFF name them. starhop-shots, -shots-max, -ipad13 and -duo are still missing.
- **App Store Connect:** 1.1.3 made on iOS and macOS, What's New set, build 1908 attached, release after approval. Submitted only on Nick's yes ("upload this as an update to app store connect asap", Dec 16).

## 2026-12-16: whole songs that never played (branch `claude/upbeat-franklin-9n6hf8`, merged as 6d747bd)

- **The bug:** on subscribers' phones a whole song sat at 0:00 (BC's email; Nick's and his mom's phones on 1.1.2). The cause, confirmed on Nick's iPhone: activating the audio session raises an interruption (reason 0) within a second of every whole-song start, and PreviewPlayer paused on it.
- **The fix:** 9d2c32e and 0d418a6 (written in a cloud session, never compiled), then 5798d3d: their retry cancelled a slow second ask, which stopped a song already playing, so it isn't cancelled now while the song is wanted. Logging under `com.christoforakis.starhop` / `playback`.
- **Checked:** the iOS build; PlaybackTests' six full-song tests on an iPhone 17 Pro Max simulator, iOS 26.5 (starhop-phone, D4680B39, no longer exists on this Mac); the new testLateSecondPlayKeepsPlaying fails on 0d418a6; strings, the UI test table and smoke-mac pass. On Nick's iPhone (a Debug build over 1.1.2): a whole song from its Song page ran 0:05 to 0:16 in 10 s, and again after a restart.
- **Not checked:** another song after it, pause and resume, a real call. `verify.sh --quick` fails at pkg-sources on three ScreenshotReaderTests that fail on main too (a session is fixing them); a FullTrack timing test missed once under load and passed serially.
- **Nick's iPhone** runs the Debug build (sync off for the real library) until he reinstalls from TestFlight.

## 2026-12-09, late: handoff to the 1.2 lead

This file paused at Dec 2; `docs/decisions.md` has Dec 2 to 9 in full, and `HANDOFF.md` (rewritten today) is the current picture. In short:
- **Live:** iOS and Mac 1.1.1 (build 1824) since Dec 6. Larger Text, VoiceOver and Voice Control are declared on iPhone and iPad.
- **In App Review:** iOS and Mac 1.1.2 (build 1878), the store listing fix plus the rating-prompt fix.
- **On the day it's live:** the Apple Ads test (`docs/marketing/apple-ads-1.1.2.md`, Nick's yes).
- **1.2:** planned and specced (`docs/plans/1.2.md`); building waits for Nick's go.

## 2026-12-02, afternoon: 1.0.1 pulled, 1.1 nearly through its gates

**For Nick:** one yes. The full-screen App Previews (iPhone and iPad), re-cut by the art director, are waiting on your look; they upload with 1.1 on your yes.

**1.0.1 was rejected, then pulled.** App Review rejected iOS 1.0.1 at 11:52 on Guideline 2.3.4: the App Preview framed the screen capture. Nick had just asked to pull 1.0.1 and ship it all as 1.1; the submission is cancelled. 1.1 takes the same version record (renamed 1.0.1 → 1.1, the 1.1 build), the purchases' images and the retention message go in again, and the previews are replaced by full-bleed cuts from the same takes (art director, made today). Mac 1.0 is still In Review.

**Passed the art director's gate today:** Booth (Mixed In swaps in sequence, the band's names clear of its lines, a pick after a mix, the sky fading above Now's title); whole names on Paste Notes, the Song page, the transition header and Jot; Go to Song on iPad with the on-screen keyboard; the pair card's long names. The set page's bar (Edit in the title's menu above the default size, so Booth always holds the bar on iOS 26) passes on 26.5 and closes after one run on 27.2.

**Also on main:** the fresh review's fixes (Read Screenshots keeps collaborations one song and mashups mashups, an artist line stays its title's artist, a shared set's places); Try Next's reason line can no longer hit the async-render crash Jot hit; the custom product pages' drafts with their frames and keywords (and the right `ppid`s in the docs; the old ones were version IDs); iPhone frame 10 becomes Read Screenshots in Thursday's reshoot (Nick left it to the lead).

**In flight:** the art director's three card-name changes (the path card's own type never cuts, the nameplate's key and BPM in its artwork row at AX sizes, the week card names its best mix on the sky only on one line); Booth's reason line made crash-safe like Try Next's; the sample sky's "Sample sky" title on the 11-inch iPad upright (iOS 26 drops the title before any button; the 13-inch fix leaned on an iOS 27 API).

**Tests:** the full verify's phone half passed bar one test since fixed; its iPad half found the 11-inch sample-sky bug, and its other four failures pass on rerun (load). The UI simulators run iOS 26.5 and the shots one iOS 27.2: both lessons are in lessons.md.

**Thursday:** the art director reruns run.sh and pages.sh on final code; the lead runs `verify --full`, a fresh review and a Nick pass on the candidate, uploads the store build, the main set (frame 10 swapped), the custom pages' frames and the previews (on Nick's yes), sets What's New, and submits with automatic release, the custom pages with it.

## 2026-12-02, morning: 1.1 is nearly whole

**For Nick:** two calls, both in docs/plans/1.1.md under "Needs Nick". First, the three custom product pages: the art director sent you the review sheets, and each set uploads to its page on your yes. Second, iPhone frame 10: swap the Library sorted by BPM for Read Screenshots in Thursday's reshoot, or keep the set as it is. Everything else is moving. iOS 1.0.1 is still Waiting for Review (it releases itself) and Mac 1.0 is still In Review.

**Passed the art director's gate and merged overnight:**
- the pair card;
- Larger Text on the Star Map, the Wheel, the nameplate and Booth at AX3;
- the week card;
- the sample sky (the iPad 13" title, the inspector, the flags, Sets' "+" back to the toolbar tint, no source captions on a sample song);
- Read Screenshots: transitions pass through whole, a title over its artist joins as "Title - Artist", and a row whose number Vision missed still reads;
- Try Next's reasons in whole clauses within their two lines, never "...";
- the pair card's question on a third line.

**Also fixed and merged:**
- **The onboarding regression (5a8b05d8).** At accessibility sizes onboarding swapped in a second set of views, and Apple's audit read the old ones. It now keeps the same views and drops only the sky behind them. 36 before-and-after shots are pixel-identical. The rule is in lessons.md.
- **The VoiceOver and Voice Control walk** on iPhone and iPad, including what iOS 27's own VoiceOver found. VoiceOver, Voice Control and Larger Text can be published in App Accessibility once 1.1 is live. The Mac needs its own walk.
- **What's New for 1.1** is final (docs/design/whats-new-1.1.md).

**Tests:** `verify --full` on main (500d7e6a) passed the package tests, the builds, the Mac smoke and seven of seven phone UI batches but one test. That test, the set page's Edit at AX5, looked for Edit in the bar, but at that size iOS puts Booth and Edit in the bar's More. The test now goes through More, as a person would. The iPad half is next.

**In flight:**
- **Whole names (docs/design/whole-names.md):** no "..." in a name on Paste Notes' review and Link Them in Order, the Song page's Try Next rows, the transition header and Jot. The builder is in its UI tests on branch `whole-names`; the art director's gate follows.
- **A last polish lane:** the art director is choosing from art gaps 2, 3, 7 and 13.

**Left before the Thursday submission (cut 18:00):** the full verify on the final candidate, a Nick pass and a fresh review of v1.0.1..candidate, the main store set reshot on final code, the custom product pages on your yes, the store build, What's New, then submit with automatic release (your yes for 1.1 was "ship 1.1 within three days").

## 2026-12-02, early morning: 1.1's gates, round two

**For Nick:** nothing waits on you. iOS 1.0.1 and Mac 1.0 are still in review (1.0.1 releases itself on approval).

**Passed the art director's gate tonight:** Read Screenshots, Continue Free, the pair card (re-gate at 46bd376: far pairs fit, names never under 1x, no "…"), Larger Text on the Star Map, the Wheel and the nameplate (re-gate at 328f8ad), and the set card back at the size the art director gated for 1.0.1 (a change four minutes after that gate had shrunk it, so 1.0.1 shipped it smaller).

**Merged to main:** pair-card-fixes (46bd376), larger-text-fixes (328f8ad), the art director's spec updates (3b08af2), and a fix to UI tests that didn't compile (1b2e8a3).

**In flight, each on its own branch and worktree:**
- `week-card-fixes` (week-fix): the sky behind the band, names in two lines or none, the best mix's names at 1x, 24 pt above the footer, the demo flag. Verifying.
- `sample-sky-fixes` (sample-fix): the iPad 13" toolbar title, the inspector row's UI test, the Link Them in Order flag.
- `larger-text-fixes` again: Booth at AX3 ("8 bars" never split, Up Next gives up a whole line rather than half-fading one).
- `small-11b` (codex-small, Codex then the lead): the pair card's question takes a third line; Try Next's reasons are built from whole clauses within their two lines (never "…", app-wide; the beginners page's first frame needs it); Read Screenshots keeps "1. Overpass > Firelight" as a transition (the notes page's frame 2) and joins a title over its artist as "Title - Artist"; a row whose number Vision missed still reads. Quick verify passed; UI tests running.
- `onboarding-dt` (onb-dt): the onboarding Dynamic Type regression. Pinned tonight: the sixth way in (Read Screenshots) breaks page 1's audit; without it, page 1 passes. Likely the empty Star Map under the onboarding cover no longer fits the iPhone and re-lays out when the text size changes. An agent is fixing the cause.
- `voiceover-11` (vo-walk): a VoiceOver and Voice Control walk of the common tasks on iPhone and iPad, so the store's App Accessibility labels for VoiceOver, Voice Control and Larger Text can be published with 1.1.

**The store:** the art director has the requests custom product page composed (iPhone 6.3", 6.9", iPad); notes and beginners each wait on one frame from small-11b. Then the three pages go to Nick for his yes.

## 2026-12-01 to 02, overnight: 1.1, the night's state (for Nick's morning and the next context)

**For Nick:** nothing waits on you. iOS 1.0.1 is Waiting for Review (automatic release). Mac 1.0 is still In Review, so Mac 1.0.1 waits.

**1.1 on main (all building on iOS and the Mac):** share links (v1 codec, universal links, the shared sheet, the live page at christoforakis.com/starhop/s), the pair card, the sample sky, Read Screenshots, the gift share (DJFRIEND), the week card, Star Map names at Larger Text, the landscape welcome, Booth polish, Voice Control names, the iPad row label, perf-scale's timing tests, the plan line "Free plan, 53 transitions (Free holds 20)." No in-app What's New sheet (whats-new-1.1.md has the App Store text). Version 1.1 in project.yml.

**The art director's gates (shots in ad-m3/build/gate-11/n/):**
- PASS: the gift share, Booth polish, the share page (two CSS fixes, deployed), art-gaps 19 (landscape welcome), the shared sheet, the sample sky (one nit, in flight).
- NOT YET: the pair card (far pairs overflow the band; the reason ends in "…"): a builder on `pair-card-fixes` (worktree pair-fix). Read Screenshots: the junk rule landed at 9798052 (About and chat screenshots read zero rows); re-gate from main.
- TO GATE: the week card (a43b0a8), map-larger-text (a53e960), the Continue Free rulings and `-StarhopOpenShareAdd` (d91a339).

**In flight:** `pair-card-fixes` (pair-fix), `sample-sky-fixes` (sample-fix: Sets' "+" in ink1 in the sample, Song and Find a Path tests in the sample, `-StarhopPasteNotesScroll transitions`). Keep worktrees until their gate passes (a builder can't be resumed without its worktree).

**Tests:** the 1.1 UI classes pass on the phone except two since fixed in the tests (36e4bec, 1f72431). One real regression found: OnboardingTests.testContinueThroughToTheMap fails the Dynamic Type audit on onboarding pages 1 and 3 (Skip, Continue, the title and line "can't change font size") on phone and iPad at abe3b87, and passes on 1.0.1 (bb3d460) under the same load. Onboarding's own diff is trivial; a run at ed7b6e4 (before the sample sky) and 85d6c90 (after) is pinning it (logs: test-101's build/onb-*.log). The iPad UI batch hit run.sh's 14-minute cap, so ShareLinkTests and SmokeTests didn't run there yet.

**Fresh code review of 1.1** (Fable, read-only): all findings fixed (link caps for m, links and text bytes; the pair card hidden in the sample; the transition page's Share renders on tap; Continue Free only by its own control). The live share page applies the same caps.

**Left before the Dec 4 submission:** the gates above; the onboarding regression; a `verify.sh --full` on the candidate; a Nick pass and a fresh review on v1.0.1..candidate; the 1.1 store frames and the three custom product pages' frames (the art director); the store build; What's New from whats-new-1.1.md; submit (Nick's yes for 1.1 is his "ship 1.1 within three days"; ask him manual or automatic, as for 1.0.1, or reuse automatic).

**Usage:** the 5-hour window was 72% at 23:46 (resets 03:10). Codex is back from 00:28: hand it rote work then.

## 2026-12-01, 22:37: iOS 1.0.1 is submitted

- **iOS 1.0.1 (1345) is Waiting for Review** (read back): five items in one submission, the version, Pro Yearly, Pro Monthly, Pro Lifetime (their new promotional images) and the retention message "Cancel: everything stays". Release: automatically after approval. Tag `v1.0.1` marks bb3d460.
- Build 1345 is VALID on iOS and macOS and in Internal TestFlight with What to Test.
- **The site is live** (christoforakis-site 2098de3, from main 3a47b18): the share page at /starhop/s/, the privacy sentence, STUDENT on the landing page. A test link drew the shared path on the live page.
- **1.1 landed on main tonight:** screenshot import (5880860; 113 of 114 fixture rows exact, 1 near), the gift share (4268a11), the iPad row label with the button trait (128e487). Done on branches, merging next: share links (share-links), the pair card (pair-card), the sample sky (sample-sky). The Claude limit cleared after a short block; every agent finished.
- **The Mac:** macOS 1.0 is still In Review, so its 1.0.1 waits (steps below).

## 2026-12-01, night: 1.0.1's store build is uploading; 1.1 is under way for Dec 4

**For Nick:** nothing waits on you. Your yeses tonight (all recorded in decisions.md): automatic release, the store frames, the share-link deploy, the sample sky's Pro call, and the DJFRIEND gift code.

**1.0.1 (submit tonight):**
- **Final verify passed** on bb3d460 (default gate, 1974 s, phone and iPad UI smoke; record written). Version bumped to 1.0.1 there (lessons.md: bump the marketing version when a version's work starts).
- **Store build 1.0.1 (1345)** is uploading from `build/release-wt` (detached at bb3d460): `upload-testflight.sh --store`, log `build/release-101/upload-1345.log`.
- **App Store Connect, done:** iOS 1.0.1 created; description says "your ratings"; What's New in; release type AFTER_APPROVAL; App Previews uploaded (iPhone 6.9 and iPad 13, poster at 16.9 s); screenshots uploaded (iPhone 6.9 and 6.3, iPad 13); Header and Search Results art; the retention message "Cancel: everything stays" with its image, on Monthly and Yearly; campaign token pt=129157358 in the app; offer codes STUDENT and DJFRIEND live (monetization.md); three custom product pages made (docs/plans/1.1.md has their IDs).
- **Left to submit** (by hand in App Store Connect if the lead can't): `asc.py release --platform ios --build 1345` (attach); then in App Store Connect add for review: the iOS 1.0.1 version, Pro Yearly, Pro Monthly, Pro Lifetime (their new promotional images ride with them), and the retention message; open the draft and check it lists all of them; Submit for Review.
- **The Mac:** macOS 1.0 is still In Review, so its 1.0.1 version can't be made yet. When it's approved: create it, copy the iOS text (Mac's own What's New ends "Fixes for the Mac."), upload the Mac's six frames (`.claude/worktrees/ad-m3/build/storeshots/out/mac/`, numbered files only), attach 1345, release AFTER_APPROVAL, submit.

**1.1 (submit Thursday Dec 4; docs/plans/1.1.md):**
- **On main:** Booth polish (options beside the fader in iPhone landscape, the cap 8 pt short of the key code), Made with Starhop on the set sheet, Voice Control names, the iPad row's label (plus the button trait, 128e487), the import timing test, the gift share (4268a11), the 1.1 version.
- **Specs, all done** by the art director: share-links.md, pair-card.md, screenshot-import.md, sample-sky.md, gift-pro.md.
- **In progress, uncommitted unless noted,** each in its own worktree with its brief in `build/codex/`:
  - share links: `.claude/worktrees/codex-links` (branch share-links; Codex's partial work, then a Claude subagent finishing it to share-links.md);
  - pair card: `.claude/worktrees/codex-pair` (pair-card; iOS builds);
  - sample sky: `.claude/worktrees/codex-sample` (sample-sky);
  - screenshot import: `.claude/worktrees/agent-a6c6f294675b4f39c` (engine, fixtures, then the UI to its spec);
  - the share page, privacy sentence and STUDENT on the site: `.claude/worktrees/agent-a83c5be7d376769b3` (site/s/, starmap.js's draw).
- **Limits hit tonight:** Codex's plan until Dec 2, 12:28 AM; Claude subagents reported the weekly limit ("resets Dec 4 at 9am") around 22:10 while the usage card read 0%. Whatever stops resumes from these worktrees and briefs.
- **The association file is live** at https://christoforakis.com/.well-known/apple-app-site-association (christoforakis-site a64bab9), claiming /starhop/s.

## 2026-12-01, late evening: the new lead's first stretch on 1.0.1

**For Nick:** two things. (1) Manual or automatic release once 1.0.1 is approved (the lead recommends automatic). (2) Sign in to App Store Connect in the built-in browser pane when convenient: the campaign link's provider token, the retention message, the Header and Search Results art, and adding the three purchases to the submission all need it.

- **The docs audit** (c7d5b19, and memory): one `--store` build per candidate instead of internal-only builds first (a store build lands in Internal TestFlight too); share-card goes straight into main; uploads run from a detached `build/release-wt`, so main stays open during them; the usage-pacing and cheaper-model rules are off this sprint; release.md's "who does what" matches the App Store Connect delegation; stale memory fixed (plain A wordmark, Blender, the sync rule retired).
- **The share card** is committed on `share-card` (c16ce2a, Codex's build, reviewed; two fixes by the lead). The quick gate passed on it (pkg-core on its serial retry, the known ImportMatchingScaleTests timing miss). Codex is on its second pass: the art director's spec revision (lane x3, no ink3 type, the chart scales with the card's zoom) and three fixes from the review (no churn while the library writes, retry a failed render, a long set zooms out as far as its band needs).
- **A fresh-context review** (Fable) of v1.0..share-card and v1.0..main found a likely Booth crash: the band's Canvas symbols gave a requested Now star's label and request mark the same Int ID (lessons.md, 2026-11-17). Fixed with ⌘Return for Mixed In on iPad (v3.1 had dropped it) and the rating star's centre activation, which set 2 (d532254). The crash wasn't reproduced; the fix is structural.
- **Booth v3.1 passes** the art director's recheck, round 3. ad/m3-design merged at 7c48907 (the card spec's revision and mocks, its docs audit, `Tools/promo/review/gate-shots.sh`, which waits for the demo library: the empty first launch was the shooter, not the app).
- **App Store Connect:** iOS 1.0.1 created (release type MANUAL until Nick answers). Its description says "your ratings"; What's New is in (listing.md, b31e594), each read back. The Mac's 1.0.1 waits until Mac 1.0 leaves review (In Review now).
- **asc.py** gained `version`, `version-text`, `previews` and `release` (Codex, reviewed; bf11686); 115 release tests pass; the read commands checked live.
- **Merged:** marketing/social-v3 (0d36bb7, docs only).

## 2026-12-01, night: the share card is being built, and the handoff is ready

- **The art director finished its round.** Its branch is merged into main at 5637444: the share card's spec and mocks (`docs/design/share-card.md`), the App Preview edit (phone and iPad drafts, held for Nick), the Booth recheck, and its refreshed handoff (`docs/handoff/art-director-2026-12-01.md`).
- **The share card's path keeps its keys' colours,** not gold (the art director's ruling; milestones.md points at the spec, 8bbaef6).
- **Codex is building the share card** on branch `share-card` (worktree codex-share, from release-1.0.1 at ec0d040). Its brief is `build/codex/share-card-prompt.md`. The next lead reviews, verifies and merges it into release-1.0.1, and the art director gates it (HANDOFF.md, step 1b).
- **The campaign link's provider token** isn't in the repo yet; the card's message uses the plain store link until it's filled from App Store Connect.
- **Ready for the new lead and art director:** docs/handoff/lead-prompt.md and docs/handoff/art-director-prompt.md.

## 2026-12-01, evening: the round's close

**For Nick:** nothing waits on you but the social cut's render on your PC, and your App Store Connect sign-in when 1.0.1 is submitted (the retention message needs it). The lead's handoff is HANDOFF.md, with docs/handoff/lead-prompt.md to start the next lead; the marketing brief is docs/marketing/archive/brief-for-the-marketing-lead.md.

- **The site is live with the new hero** (christoforakis-site eadaf59, from dcaf0f2): the quieter sky with small stars, the live Star Map of the demo library (44 stars, 53 links, titles only) lit around the cursor, and Nick's name in Made by a DJ. The art director gated it at seven widths and made five fixes (2ca3954); Nick said yes to deploy.
- **1.0.1 in progress on `release-1.0.1`** (worktree codex-101, at d69fdce):
  - Committed: the rating star (f676d41), Booth v3.1 (6446f6a), and the take director (Codex, reviewed, merged).
  - Checks: verify --quick passed on d69fdce; Release builds compile for iOS and the Mac; BoothTests, BoothLiveActivityTests and EditingTests pass on starhop-phone.
  - EditingTests had failed twice on the star. The star was fine: as its Form row's only accessibility element it reports the row's frame, so the helper's tap missed the star's circle. The helper now aims from the row's leading edge (50ff08a).
  - The art director's gate sent Booth back with three fixes, passed the star, and found that the sync flash didn't record (a 120 Hz refresh, and `recordVideo` writes only on change). Both are fixed: the flash holds 50 ms (c2149a8, checked with the new `Tools/video/take.sh`) and the Booth fixes went through Codex (4556f7a). The takes moved to App Preview v3 at 126 BPM (f6e5ba5).
  - Checks on 58e67a6: verify --quick passed, Release builds compile for iOS and the Mac, and the Booth and editing UI tests pass. The art director is reshooting and cutting the previews.
- **The share card is in 1.0.1** (Nick, Dec 1 at night: "fold it into 1.0.1, and ship it ASAP"; docs/milestones.md). 1.0.1 ships as soon as it and everything else has passed, with no date to wait for. The next art director designs the card first, while Codex starts its plumbing (HANDOFF.md, step 1b).
- **Nick is starting a new lead and a new art director** for the next sprint, from docs/handoff/lead-prompt.md and art-director-prompt.md. Weekly usage isn't a constraint (he has a limit reset).
- **The marketing playbook is merged** (8fbcff3): `docs/marketing/playbook/` and `docs/marketing/social/`.
- **Cleanup:** 129 merged branches and five old worktrees deleted, old gate shots, logs and pre-1.0 archives removed from build/ (about 5.8 GB). Kept: build/music, build/storeshots, build/verify, the 1.0 store archive (1.0-1171), the build caches, shots/ (the art bar's references). The two unmerged branches stay: `perf-scale` and `analyzer-previews-300-wip` (was worktree-agent-ac0ac45cd79391d8f).

## 2026-11-29, evening: store admin while the sync soak finishes

**App Store Connect, checked or changed by the lead** (Nick's delegation; each field read back after a reload):
- **App Privacy:** published by Nick (Data Not Collected), so that item is closed.
- **Subscriptions:**
  - The billing grace period is on (16 days, all renewals, production and sandbox) and streamlined purchasing is on.
  - Each product's review screenshot and review notes are in (see After the sync soak passed).
  - Retention messaging and the 12-month-commitment pricing are unused.
- **TestFlight Test Information:**
  - Entered the beta app description (in docs/marketing/app-store/listing.md's voice), the feedback email support@christoforakis.com, the marketing URL and the privacy policy URL.
  - The beta review contact fields are Nick's to type. The beta review notes wait for the sync result.
- **App Compliance (new page):**
  - China's Security Assessment and AI-content items show "Missing Info", but the app isn't sold in China mainland, so nothing is owed.
  - Regulated Medical Devices doesn't apply.
- **App Accessibility:** drafts saved after the agent's check (see After the sync soak passed).
- **Nominations:** submitted after Nick's yes (see After the sync soak passed).
- **New on the version page:** a product-page Header asset (5244 x 2950 or 3840 x 1646) and Search Results art, plus App Previews and screenshots for iPhone Duo. The header art is for the AD with the store frames.

**After the sync soak passed (all 13 lines, 17:44):**
- **Featuring nomination submitted:** "Starhop 1.0 launch", App Launch, Dec 8 to 15. Nick said yes and asked to mention he's a student developer.
- **Sync lines entered**, each read back after a reload:
  - the iOS and Mac descriptions;
  - both versions' App Review notes;
  - the review notes on Pro Monthly, Yearly and Lifetime.
- **TestFlight beta review notes won't save** until the contact fields are filled (Nick's), the same as App Review's did.
- **Sync is on in Release** (Nick: "go ahead and enable sync"). The Development schema was missing the Alias type and 15 fields the soak never saved with a value; the lead added them, deployed the schema to Production and read Production back against the library (six types, 87 fields, all matching). `SyncLaunch.isOnInRelease` is `true` with its pin, and the next internal TestFlight build is the first that syncs (docs/plans/sync.md, step 7).
- **Build 1142 is on internal TestFlight** (iOS and macOS, verify record for 7f06cfa): the first build that syncs. Its What to Test is about sync (Tools/release/whats-to-test.txt). Nick reinstalls from TestFlight over the Debug app on his iPhone.
- **The site shows its sync lines:** redeployed without `STARHOP_SYNC=off` (christoforakis-site 54057c3); all four pages answer 200 and name iCloud sync.
- **Review screenshots:** the plans screen with Monthly, Yearly and Lifetime showing, one per product, replaced through `asc.py iap-review-screenshot` (all three COMPLETE).
- **App Accessibility:** iPhone, iPad and Mac drafts saved with Dark Interface, Differentiate Without Color Alone, Sufficient Contrast and Reduced Motion. They publish only once a version is out (Apple's rule), so the Publish button waits for release. Held back: VoiceOver (the audit passes, but nobody has walked the common tasks with VoiceOver on), Voice Control (Jot's key button says "Into plays in" but shows the key; the Mac's Play buttons are all "Play"), and Larger Text (the Star Map's names stop at 1.25x). listing.md has the table.
- **Nomination:** resubmitted with an accessibility line in the helpful details (433 of 500 characters).
- **Build 1153 is on internal TestFlight** (iOS and macOS, verify record for a5ee5f8): the One hop icon, wired from the approved Icon Composer document (byte-identical), with sync as in 1142. Nick's sync test on his iPhone and Mac with real libraries is next; then his call on App Review (manual release).
- **Nick's sync test passed** (iPhone and Mac, real libraries: "it works. Good to go on that front").
- **Version 1.0:** `MARKETING_VERSION` is 1.0 (950d0ae). ASC's 1.0 versions take only builds whose version is 1.0, so 1153 and earlier (0.1.0) can't be attached; the release candidate is the first that can.
- **The release candidate's fixes** (Nick's test, 2026-11-29 evening): the Mac's Star Map fills an enlarged window (the sky was sized by its own last measurement and a burst of resizes left it a step behind; the split view's 100x52 probe no longer refits the camera), and Keys · Links · One Song is one glass capsule on iPad and Mac. New: Delete Song in the Library (a red trailing swipe, the song menu, ⌫ on the iPad and Mac table), which asks with the transition count and undoes in one step. The Sets list's Delete Set swipe is red, not gold. A resize audit found no hardcoded sizes on full-screen content; it flagged the iPad Library table's header measurement for a check during a Split View drag.
- **Build 1.0 (1165) is on internal TestFlight** (iOS and macOS, verify record for 6d790f7): the release candidate with the fixes above. **It can't go to App Review:** every export from Tools/release is internal-testing-only by design, so ASC's Add Build greys it out on the 1.0 versions. Nick chose a store export (2026-11-29): `upload-testflight.sh --store` exports with the option false and reads the export back for that; it refuses --skip-verify, --allow-dirty and --allow-branch. **The store build 1.0 (1171)** (verify record for 0cd7091, the first `--store` run: every package read back as a store build) is VALID on iOS and macOS, in Internal with its What to Test, and attached to both 1.0 versions in ASC (saved, manual release; the internal-only 1165 and 1169 are greyed out there, as expected). **Both 1.0 versions went to App Review on Nick's yes** (2026-11-29, about 10:32 PM, manual release; the Mac's six 2880x1800 screenshots were shot and uploaded first). **The first iOS submission left out the in-app products,** so on Nick's yes it was cancelled and resubmitted at 10:40 PM with five items: iOS 1.0 (1171), Pro Yearly, Pro Monthly, the Starhop Pro subscription group (Apple requires the group with the first subscription) and Pro Lifetime. All five were approved. **iOS 1.0 is released** (2026-11-30, in 174 countries or regions; Ready for Distribution, so it can take up to 24 hours to show on the store). Nick left the call to the lead: release iOS now, quietly, so search indexing and real purchases and sync get a few days before launch week (Dec 7 to 13). **The Mac was still Waiting for Review,** so its release option is now Automatically release this version: it goes live by itself when approved. The git tag `v1.0` marks the build's commit (0cd7091). **App Accessibility:** the iPhone and iPad labels are published (Dark Interface, Differentiate Without Color Alone, Sufficient Contrast, Reduced Motion; publishing can't be undone). The Mac's draft publishes once the Mac version is out. 1.0's screenshots, subtitle and keywords are locked now, so the App Preview, the new header art, the subtitle and keyword swap and the hop-line star go in 1.0.1. **The rating mark also changes in 1.0.1:** one star, lit a point at a time, replaces the flames everywhere a rating shows or is set (Nick's go, 2026-12-01; the tally is retired; spec docs/design/rating-mark.md at 3c6d380 on ad/m3-design). 🔥 stays the plain-text format for Paste Notes and exports; Nick approved the Mac Rating menu's "%lld of 5" (replacing command.rating.flames; rating-mark.md at 42b90e6). The Mac submission can stay: the products are shared across platforms.
- **Build 1.0 (1169) is on internal TestFlight** (iOS and macOS, verify record for 5791610): release candidate 2, the Liquid Glass audit's fixes. The plans screen has glass buttons on the Mac, and its words' cut never slices a block (StoreKit's own glass was tried and dropped; plans-screen.md says why). Import, Paste Notes, Find a Path, Tap Tempo and onboarding use glass buttons, gold for the main action; NightSegmented is a capsule; the iPhone's view control is one glass surface. The iPad import sheet stays solid surface1 (the system glass turned olive over the map). The Mac plans screen was shot after its last fix: nothing sliced, Lifetime whole on scroll.
- **Held for Nick tomorrow:** Frame B, the Header and Search Results art (nothing in ASC). Storyboards v3 (captions straight on the picture) wait on his look; the trailer's end-card mark is a stand-in. **Wordmark: round 5b, permanent everywhere** (Nick, 2026-12-01; plain A is retired; the kit is docs/design/wordmark/final on ad/m3-design): the word in Starhop's face, the r's arm fading to gold behind the h and a comet leaving it, which Nick wants everywhere it can go. **In the app (0c74d96, on main for 1.0.1):** About's header is the icon tile over the wordmark, which replaces the three-star hop there (Nick: "a relic"), and the iPad sidebar's title is the wordmark. **The hop is retired (831e0b9):** Plans and the lifetime card wear the icon tile at 64, the Map before there's a library at 80; the empty Library and an empty set take their section's symbol; the inspector's empty state has no mark. StarhopMark is deleted. The shots wait on the AD's gate (build/wordmark-check/hop/). The Mac's About panel stays Apple's. The glass audit's two judgment calls (Find a Path's Songs Between, the Library's filter bar) wait for 1.0.1. **Purchase art in App Store Connect** (Nick's yes, 2026-12-01): Pro Yearly, Lifetime and Monthly carry their promotional images (`asc.py iap-image`), PREPARE_FOR_SUBMISSION, so they go to App Review with 1.0.1; promote Yearly and Lifetime on the product page once approved (store-features.md). **Booth v3.1 approved** (Nick, 2026-12-01: "I approve booth v3.1"), for 1.0.1: the cue sheet with its time column, the note as typed, the options unlabelled, and Mixed In as a springy two-state crossfader, with the rating star in place of the tally (docs/design/booth.md, "v3.1, the second pass", and rating-mark.md, on ad/m3-design). The App Previews are shot on it.

**Downloads:** Nick gave a blanket yes (memory). Apple's official badges are in docs/marketing/store/badges/ with Apple's rules.

## 2026-11-28, midday: the sprint to a marketable build (in progress)

Plan: docs/plans/sprint-2026-11-28.md. Nick's answers: Xcode's agent skills exported to ~/.claude/skills; public pages at christoforakis.com/starhop, publishable; the sync soak later today with his phone; support address support@christoforakis.com everywhere (he's setting it up), also on Filuma, Meds Ahead, Aloft and Lagoon Air's pages; EU trader status to match Filuma's.

**App Store Connect, changed by the session today** (Nick's delegation, each field read back):
- Agreements (looked only): Paid Apps active to 2027-07-11; Free Apps, bank, W-9 and DSA registration active.
- App Information: primary category Music (already set), no secondary; Content Rights yes, with rights; age rating questionnaire all None, giving 4+; Privacy Policy URL https://christoforakis.com/starhop/privacy/.
- App Privacy: Data Not Collected, saved as a draft. **Publishing it is Nick's click** (it asks him to attest the answers).
- Pricing: the app is free; available in all regions (China mainland to come out: no ICP filing).
- Products, Family Sharing on for all three (permanent): group "Starhop Pro", ID **22635809** (for `SubscriptionStoreView(groupID:)`); `com.christoforakis.starhop.pro.monthly` $4.99 (€5.99, £4.99); `.yearly` $29.99 (€34.99, £29.99) with two weeks free for new subscribers; `.lifetime` $79.99 (€89.99, £79.99). Yearly ranks above monthly. Each still needs its review screenshot (the plans screen isn't built yet).
- Version pages: the Mac has its own listing text and screenshots (no Header assets). iPhone Duo screenshots are 2853x2007 or 2034x1398 (either orientation).
- **The site is live** at https://christoforakis.com/starhop/ (landing, support, privacy, terms; site/, deployed with `STARHOP_SYNC=off site/deploy.sh`, christoforakis-site fd69bef). No outside requests, no Cloudflare beacon, no sync lines. Its pictures are stand-ins until the store frames land; redeploy then. Pending Nick's OK: his name in a founder line (the page says "made by a DJ, for DJs who prep" for now); the footer says "© 2026 Nicholas Christoforakis", the App Store seller name.
- Follow-ups: China mainland off the app and all three products (174 of 175 regions); iOS and macOS 1.0 set to **manual release** with "Sign-in required" off; the Vision Pro listing off (it was already incompatible); the iPhone app on Apple silicon Macs left on, since App Store Connect says the native Mac app replaces it once approved. EU trader status stays **non-trader**, matching Filuma's, to re-evaluate before release (Nick).
- **Afternoon, App Store Connect:** iOS and macOS 1.0 listing text entered and read back (promotional text, description, keywords, support and marketing URLs, copyright "2026 Nicholas Christoforakis"), without the `[if sync ships]` lines. App Store Connect refuses emoji in a description, so Paste Notes' line says "flame ratings". Keywords swap "camelot" for "wheel". The Mac description drops "save any set as an Apple Music playlist" (the Mac can't) and says "click Listen". The subscription group's app name is now the custom "Starhop"; the three products' descriptions read "Every Pro feature, billed monthly.", "...billed yearly." and "...paid once." The review notes aren't saved: App Store Connect needs the contact fields first, which are Nick's. The billing grace period is off: its last step is an agreement for Nick.

## 2026-11-25, late morning: build 758 on TestFlight, a morning pass on top of 735

- **Build 0.1.0 (758)** is on internal TestFlight for iPhone, iPad and Mac, from cb9e732 (default gate passed in 1,907 s, record written). It replaces 735.
- **New since 735:**
  - **Speed over a big library** (measured at 5,000 songs): Library search per keystroke from 100 to 150 ms down to about 1 ms (the order is worked out once per library change and names are folded once); typing in Jot from 135 to 200 ms down to 30 to 45 ms; adding a song from 35 to 12 ms. Results are identical; tests compare the new code with the old.
  - **Paste Notes, Check this one:** a line written "Artist - Title" now matches as surely as "Title - Artist" (the cause of 5 of 7 rows flagged in the art director's walk), and "feat." or a leading "The" no longer counts against an artist. A line is read the other way round only when both halves fit, and only a typed line, never file tags, CSV rows, the backfill or Listen. Live, cover, karaoke and tribute matches always flag. Core carries the reason for a doubt, for the art director's words next sprint.
  - **Booth Request:** the kind of music on Now breaks ties between near-equal matches (within 0.02); the text match still comes first, and a tribute or karaoke never rises above the original.
  - **Art director batch 9:** the Song page says when a song has nothing to read BPM and key from ("Click" on the Mac); Booth's first screen says what it does with the song picked; the Import review's history header lines up.
- **What the loop caught this round:**
  - **Code review:** HIGH, Booth's Apple Music fallback ranked genre over the text, so a tribute in Now's genre outranked the original. MED, the first Check this one fix let a band's self-titled song pass as a confident match, and file import could have attached a file to it and written its BPM and key there. Both were fixed and tested before the gate.
  - **Nick pass:** nothing blocking; two wording items (Booth's hint repeated its title, and the Mac said Tap).
- **Only a device or Nick can check:** typing speed on a phone with a big library; Paste Notes with artist-first lines against the real catalog; typing in Booth Request; the Mac's new lines (no Mac shots this round).
- **Known leftovers, for the next sprint:**
  - A typed line whose two halves swap into another real song comes out confident when Apple Music lists only that song: from the text alone it has the same shape as an artist-first line.
  - A pasted list's first line with no link mark is read as the list's title and skipped.
  - The "no preview or music file" line would be wrong for a synced song whose file is on another device (sync is off in builds).
  - file.noTempo still says Tap on the Mac.
  - MatchText's name cache clears at 20,000 entries, so the speed-up fades past about 8,000 songs. A big import still freezes the screen once (202 ms at 5,000 songs). The Star Map took 10 to 25 s to draw with 2,032 songs.
  - The art director's top three, in docs/design/desk/2026-11-24-first-use-walk.md: a night teaching the map (walk it again first), Booth's first screen offering songs before asking, and words for Check this one.
  - Still open from 735: the drumless arpeggio tempo, the octave model, previews-300. Request's genre ranking and the HitTarget test fix are done.

## 2026-11-25, morning: build 735 on TestFlight, after the overnight sprint

- **Build 0.1.0 (735)** is on internal TestFlight for iPhone, iPad and Mac, from 2c5aa7e (default gate passed in 971 s, record written). Build 556 (35ddb81) went up first, at about 22:26 on 11-24, and 735 replaces it.
- **What's in 735, in plain words:**
  - **Keys:** a trained key model ranks the keys read from music files: 69% exactly right on held-out test songs, up from 54%. Each imported file is re-read once, quietly, so a few keys may change in the first minutes.
  - **Tempo:** a preview with no steady beat gets no BPM (confidence under 0.40), and the Song page says so, with Tap Tempo. A Tempo Range setting (Library More menu on iPhone and iPad, Settings on the Mac) refolds stored tempos in one write; the default range never moves a tempo already stored.
  - **Import:** never waits on matching; "Reading N of M"; Cancel; several files and folders at once; a 150-song folder works; a song Apple Music lacks is asked about once; Undo Import follows re-keyed songs; a closed scene stops its matching.
  - **Paste Notes:** version credits need their casing, lowercase parentheticals are notes, a lowercase "mashup" at a line's end marks a mashup.
  - **Into search** ranks by the From song's genre.
  - **Booth:** Recent Nights ("Today" or "Tonight" by when it started, first and last song), Your Night, transitions gone through become Played at night end, and re-keyed songs stay in the night.
  - **iPad and Mac:** drag songs onto a set; the Library inspector has an empty state; a Mac crash when the inspector emptied is fixed.
  - **Star Map:** stable belt slots, names clear of the dial, Links on a first open with no keys.
  - Also: VoiceOver on the core flows, set undo on iPad, Edit mode on the iPhone set page, the privacy manifest, FLAC tags, more CSV encodings.
- **The new verification loop** (Tools/verify.sh and the upload gate, the Nick pass reviewer, and a fresh-context code review before each cut), and what each caught tonight:
  - **The gate** (upload refuses a commit with no record): unapproved strings (three of the art director's keys, first 504 run); four new UI classes with no batch estimate (verify --quick now has a ui-table stage).
  - **The Nick pass** (reviews the delta the way Nick would): a 150-file folder stuck on "Matching 0 of 150" with Import grey; the missing cleanup note; every Recent Nights card saying "Tonight"; a blank BPM with no reason.
  - **Fresh-context code reviews** (two, read-only): the tempo refold halving 156 to 190 BPM at launch; Booth dropping re-keyed songs (also the Song page); the import sheet flicker leaving a task set; parser regressions (lowercase "(smooth mix)" kept in the title, a note before a separator, an artist hint with a version, "The Mashup"); the backfill re-asking unmatched songs every launch.
- **Only a device or Nick can check:**
  - Folder import on the Mac with real rips; folder bookmarks after a relaunch; Finder folder drops; two-window routing; mixed CSV drops; Cancel mid-read.
  - Keys may change quietly after launch (the one-time re-read); real Low Power and thermal pauses.
  - FLAC tags on iOS; Excel for Mac CSV; Apple Music allow in Settings, then return; backfill retry after airplane mode; the widget's "Still reading" state; link fixes on iPad and Mac; rekordbox HISTORY.
  - Tap Tempo's Return and Escape on a keyboard; Jot and Listen from the Action button and Control Center mid-night; the replace question on the Mac; Back Up Library's share on the Mac and a device; Recent Nights by eye.
  - Relaunch after importing songs Apple Music lacks (no re-count, "Check this one"); Undo after a re-key.
  - Drag and drop by hand; Tempo Range placement (art director's call, Nick's eye).
- **Known leftovers:**
  - A drumless arpeggio preview still gets a strong-pulse tempo; it needs a no-drums measure.
  - The octave model stays out: it loses to the rule on the numbers.
  - previews-300 is not started (analyzer step 10 needs it).
  - Booth's Request search is not ranked by genre (only Into's is).
  - SprintTests/testFindAPath is a load flake (passes alone; 16 Dynamic Type issues once under load).
  - The HitTarget test fix 0005ab0 (branch ad/ipad-keyboard-target) is not merged: testGoToSong flags the iPadOS floating keyboard button (system, 43x40). The app is identical, so 735 ships; merge it into main.
  - iCloud sync stays off in TestFlight.

## 2026-11-24, evening: the feature-screen audit fixes, on branch fix-features

- **Only a person can check:**
  - Tap Tempo's Return (uses the tempo) and Escape (closes) on an iPad or Mac keyboard. XCUITest's Return and Escape never reached the app on the iPad, even on Booth's end sheet where Escape worked before, so only the other keys are tested.
  - Booth's question before a new night replaces an open one, in a Mac window (the host answers in the window that asked; untested there).
  - Back Up Library's share sheet on the Mac (the Sort menu and the File menu), and on a device.
  - Recent Nights and the backup's place, by eye (art director).
- **What the audit found, each real:**
  1. A swiped set row stayed hidden after undo: the page forgot a slot only when `library.revision` moved, which set writes never do. It now forgets it once the set's slots no longer hold it (f74216e). `-StarhopNoBackground` stops the analyzer and the rest, so `testUndoPutsARemovedSongBackInTheSet` sees no other write; it passes on the iPad.
  2. Booth's ended nights are now read (196cf87): Recent Nights in the empty state (Save as a Set, Resume) and in the end sheet (Save as a Set). A set page's Booth or Start Booth Here with another night open asks first (Start New Night, Go to Open Night, Cancel). docs/design/booth.md says only that ending keeps a night seven days; the question is new.
  3. A key pressed in Booth on an iPad keyboard went to the page behind the night: N opened the Song Picker over Booth (`testPlainKeysDoNothingBehindBooth` failed on the old code). The song, set, transition, section and map commands, and Delete, now stand aside while Booth's cover is up, and Booth's search sets `isEditingText` like every other field (19d3fe5). A focused field already got its keys on the iPad simulator, so `testBoothSearchTakesPlainKeysAsTyping` passes before and after; the flag is for the Mac's menu.
  4. Jot and Listen in Booth: not reproduced as the audit has it. On the old code Jot from ⌘N (iPad) and from `starhop://jot` (iPhone) both came up over Booth, even over its Request sheet, and not after End Night (the two tests pass before and after). The sheet now presents from inside the cover and closes Booth's own sheets first, so it no longer depends on UIKit stacking a root sheet over a cover (f5e6645); a device check is the real test. The picker and Find a Path ignore a request under the cover.
  5. A drag in a set is one write for each dragged song (714ab11): `Setlist.slotMoves`, and 30 writes became 1 for slot 0 to 30.
  6. Back Up Library is a section of its own in the Sort menu and shares (9ade2e7).
  7. Paste Notes stops matching when its sheet closes (1ef0f6a).
  8. Tap Tempo lets Escape and Return through (d7e417e, 1dca5bb).
  9. A deleted song: the Song page closes (iPhone page, iPad and Mac inspector), the set page already hid the slot, and Booth takes the song out of the night (ee25ca4). `-StarhopVanish` deletes a song after a delay for the tests.
- **Also:** ending a night (End Night, a new night replacing it, or another resuming) marks every saved transition it went through Played, never lowering one (bcca3fd). The set page on iPhone keeps Done in the bar in Edit mode by letting Booth step out: with Booth beside it Done fell into More (4cecdbb; GateShotsFinal's testSetPageInEditMode was right).
- **New strings:** Recent Nights, Resume, "A night is open", "A new night puts it in Recent Nights.", Start New Night, Go to Open Night (all in approved.txt).
- **Against the old code** (main at 5b8108e plus the new FeatureAuditTests, on the iPad): the Back Up Library, the replace question and the keys-behind-Booth tests fail; the Jot tests and Request-search typing pass. The set-undo test fails there too (the lead's run).
- **Tests:** StarhopCore 797, StarhopStore 296, StarhopAnalysis 45, StarhopSources 118; the strings check; the iOS build; `smoke-mac.sh` twice (it launched and stayed up). UI, starhop-ipad: FeatureAuditTests 10 of 10 and the set-undo test pass, BoothTests 2 (1 skipped), JotAnywhereTests 9 (1 skipped), KeyboardTests 12 (the ⌘O-from-search test failed once and passed alone), EditingTests 8 (1 skipped). Not mine: `testRateInTheInspectorWhileAPreviewPlays` failed on the iPad because Wasted's preview never played (it needs the network). Starhop-phone: FeatureAuditTests 7 of 7 that run, BoothTests 3, JotAnywhereTests 10, EditingTests 7 (3 skipped), SidebarTests' set bar, GateShotsFinal's set page in Edit mode (it failed before the Edit-mode fix) and ShowOnMapTests' row menu from a scrolled Library (passes alone: it was load).

## 2026-11-18, 5pm: on main for tomorrow's build

- **Analyzer step 3:** after Import, each music file is read from start to end while its scope is held, and BPM, key and energy go to the song it landed on (`FullTrackQueue`, `SongRepository.applyEstimates(_:toFile:...)`).
  - It's one file at a time on iPhone and iPad and two on the Mac. It pauses in Low Power Mode and when hot, and cancels on going to the background.
  - The Library says "reading files, 3 of 12", and the Song page says "Read from the whole file".
  - Analyzer version 3; `wantsPreviewAnalysis` fixed.
  - Tests: StarhopStore 232, StarhopCore 774, StarhopAnalysis 45, and WholeFileTests on both simulators.
  - Not yet: failure states (step 9), bookmarks (quit mid-read and the rest stay unread), and any real-device check.
- **Polish:**
  - Jot's chips wrap at accessibility sizes (art director: pass, cb56624).
  - The audit counts a Dynamic Type finding only if it finds it again, which ends the iPhone Listen flake (ListenTests 8/8 three times).
  - The iPad last-rows contrast is the dimmed Library behind the sheet, so it stays a narrow known issue.
- **Checked on the merge:** iOS build, smoke-mac.sh, strings check. The full UI suites haven't run on the merged main yet; that's first thing tomorrow, before the morning build.
- **Hand checks:** Jot at AX5 on a phone (art director).

## 2026-11-18, 3:45pm: build 478 on TestFlight

- **Build 0.1.0 (478)** is on internal TestFlight for iPhone, iPad and Mac (VALID on both, in Internal, What to Test set), from ec59530. New since 442, each passed by the art director:
  - **Shazam capture:** Listen in Jot's empty slots; a pair from two Listens saves as Heard, and Jot stays open for the next. Also the "Listen" quick action and `starhop://listen`.
  - **Booth's Dynamic Island:** Mixed In and Back in the expanded island.
  - **Controls:** Listen and Booth controls beside Jot's.
  - **Try Next:** the widget, small and medium, through the App Group `group.com.christoforakis.starhop`.
  - **Sync:** wired, but off in Release behind `SyncLaunch.isOnInRelease`, so TestFlight says "iCloud sync is coming soon".
  - **Polish:** whole BPMs in mix check's reasons; the Lock Screen's "In 0:32 · Echo Out".
- **Signing:** two trial archives validated first. The exported app carries the App Group, production iCloud and push. The widget carries the App Group.
- **Tests:**
  - iPad: Jot, Listen, links, Spotlight and Smoke clean.
  - iPhone: Live Activity, Jot, links and Spotlight clean. Earlier runs on both devices covered Booth, GhostCard, VoiceOver and Sidebar. smoke-mac.sh passed.
  - **Open:** on the iPhone, under heavy load, one Listen audit each run flags "partially unsupported" text sizes on every plain Jot label while the keyboard is up (testNoMatch, then testHeardPairSavesAndListensOn). It passed in the agent's own runs, and an agent is making it robust for tomorrow.
- **Only a real iPhone can check:**
  - Control Center lists Jot, Listen, Booth, with only Jot gold, and each opens what it says.
  - A real Shazam match from a speaker, and the microphone prompt.
  - Mixed In from the island with the app closed.
  - The Try Next widget's 6am rollover and refresh.
  - The Mac's microphone under the sandbox.
- **Portal:** Tools/release/archive.sh now passes `-allowProvisioningDeviceRegistration`, which can register this Mac as a development device for the Mac's iCloud profile. The archive log doesn't say whether it did. The portal was signed out, so it's unchecked.
- **Also on main for tomorrow:** the analyzer's whole-file reader (step 1, StarhopAnalysis.FullTrackAnalyzer, 44 package tests) and its scoring tool (step 2, Tools/analysis-eval, 23 tests). The app doesn't call the reader yet. The scoring tool's first record: BPM matches RESULTS.md, and key exact is 27/46 through the app's decoder against 28/46 through ffmpeg (three songs flip key).

## 2026-11-18, 1:30pm: build 442 on TestFlight

- **Build 0.1.0 (442)** is on internal TestFlight for iPhone, iPad and Mac (VALID on both, in Internal, What to Test set), from a5bf0d7. New since 395:
  - Booth's Live Activity on the iPhone Lock Screen and in the Dynamic Island (art director's gate passed, 47e1197).
  - The quick-action Home Screen widgets (gate passed, bed0500).
  - The art director's two Booth fixes: the time estimate stops at the song's length; the reason line's BPMs are whole.
  - Usability pass 2.
- **Tests:** the targeted UI suites on starhop-phone and starhop-ipad, 0 failures. That's Booth, BoothLiveActivity, StarhopLink, JotAnywhere, GhostCard, VoiceOver, Sidebar and Smoke. smoke-mac.sh passed.
- **Only Nick's iPhone can check:** the Live Activity on a real Lock Screen, Always-On, the minimal island, VoiceOver and StandBy. The first time, iOS asks to allow Live Activities. Also the widgets on the Mac desktop.
- **Next, by 5pm:**
  - the sync wiring, off in Release behind `SyncLaunch.isOnInRelease`;
  - Shazam capture;
  - the Listen and Booth controls;
  - the Try Next widget;
  - Mixed In and Back in the Dynamic Island.

## 2026-11-18, 12:30pm: the freeze, and the guard that stops it

- **What happened:** at 09:16 three Swift compilers from the Live Activity agent's test compiles grew to 245 GB between them in six minutes, filled memory and the disk's free space with swap, and froze the Mac until Nick forced a restart at 12:16 (JetsamEvent-2026-11-18-092212). A Swift bug hung on one function in Widgets/BoothLiveActivity.swift (since rewritten), and each `perl alarm` time limit stopped only the driver and left its compiler running. It wasn't a leak in the Claude app, and it wasn't the number of agents.
- **The fix:** `Tools/compiler-guard.py` stops a Starhop compiler over 8 GB or without a parent, started by a hook in `.claude/settings.json` before every shell command. `Tools/time-limit.sh` replaces `perl alarm` in HANDOFF.md. Both tested with a stand-in compiler: an orphan and one over the cap were stopped, a normal one and another project's were left alone.
- **System Data (373 GB):** mostly not Starhop. Lagoon Air's 27 agent worktrees hold 160 GB; 53 simulators hold 70 GB (Starhop's two, 8 GB); simulator runtimes about 54 GB. Swap is 0 since the restart. Starhop is 21 GB. 58 GB free.
- **The 1pm build** didn't happen. The Live Activity is committed on its branch (5309b25); the widgets have one commit and seven files unsaved; the sync wiring is unsaved in its worktree. None merged.

## 2026-11-18, 5am: build 395 on TestFlight

- **Build 0.1.0 (395)** is on internal TestFlight for iPhone, iPad and Mac (VALID on both, What to Test set), from 15a9d54. It's usability pass 1: the Star Map's one control (Keys, Links, One Song), every song in the sky with a "No key yet" cluster, Show in Star Map landing on the star, Add Songs as its own place in the sidebar and the iPhone Library, Jot alone behind the pencil, no question marks for unknowns, offline words when Apple Music can't be reached, and Mix check's Fits and confidence calls.
- **Tests:** the full UI suites on both simulators. All 15 failures from the 3am run are fixed (5 tests updated for intended changes, 4 regressions fixed in the tests or the app, audit findings fixed or recorded as known with a reason in `UITests/Audit.swift`). Three tests flaked once each and then passed: two Show in Star Map landings on iPhone and the iPad sky's live line under Dynamic Type. smoke-mac.sh passed.
- **For Nick:** after updating, open the 240-song playlist's songs. The backfill should fill in artwork, previews, BPM and key within a few minutes, with progress in the Library and the Star Map.

## 2026-11-18, early morning: build 339 on TestFlight

- **Build 0.1.0 (339)** is on internal TestFlight for iPhone, iPad and Mac (VALID on both, What to Test set), from 5d2ffc0. It's an interim build for the Apple Music fix: on the Mac, MusicKit gives library songs no catalog ID, and their device-local IDs had been taken for catalog ones, so a playlist import came in bare. A backfill now repairs those songs on launch, with progress in the Library.
- Also new since 251: Booth, Mix check (with the tempo gate), full songs for subscribers, Add Songs as a place, Jot from Control Center, the Lock Screen and Spotlight, imports (rekordbox XML, CSV, music files), the design pass, the sync engine (unwired).
- **Not in 339:** usability pass 1's view control and navigation (merged after), Mix check's Fits and confidence calls, and the sky showing every song (in progress). Those come at 1pm.
- **Not run for 339:** the full UI test suites; smoke-mac.sh passed.

## 2026-11-17, evening: build 245 on TestFlight

- **Build 0.1.0 (245)** is on internal TestFlight for iPhone, iPad and Mac (VALID on both, in Internal, What to Test set), from 361a4c9. New since 215: the nebula Wheel, playing a song in another key for a transition, Tap Tempo and corrections on the Song page, Share a set (text, CSV, M3U8, rekordbox XML), Back Up Library, the iPad sidebar and sheet fixes, and the new icon.
- **Not in 245, coming in the morning build:** the art director's round 3 fixes (eaa938c): the morph's clouds on one curve, the Wheel route keeping the dial, the played-key badge only for a route step.

## 2026-11-17, evening: build 215 on TestFlight

- **Build 0.1.0 (215)** is on internal TestFlight for iPhone, iPad and Mac (VALID on both, in Internal), from cb50e9e. It has the sprint's first wave: Jot a Transition (compose button, ⌘N, the Home Screen quick action, the Siri and Action button shortcut, Apple Music's now playing), Paste Notes, Apple Music search and playlists, the Star Map opening on the sky (Wheel and Constellations, drag, select, fly in), Find a Path, energy v2 with corrections on the Song page, the new navigation and sidebar, and the app dark everywhere.
- **Not in 215, coming in the morning build:** playing a song in another key for a transition (aaea793), the nebula Wheel, and the art director's Star Map fixes.

## 2026-11-17, late morning: the Mac check, strings approved

### Only Nick can do these

1. **Import from djay into your real library when you're ready.** It works end to end on the Mac (tried on a scratch library: 252 new songs, 25 matched, all 277 with BPM and key). Two things to know first: djay's key replaces the preview estimate, which changed 7 of 28 shared songs (4 only between relative major and minor, like Wayside 6A to 6B; djay reads the whole song, so it's probably right), and the 252 djay-only songs have no artwork, preview or energy until Apple Music lands.
2. Still open: Push Notifications before M2, domains and handles, about ten DJs, the privacy label before 1.1.

### What happened

- **Strings:** Nick approved all 113 new strings, and new strings no longer wait for approval (HANDOFF.md, Words; docs/decisions.md).
- **The Mac check** (the Debug build of 143's code, with the app in front): the set page's inspector, typing n, 3 and space in the notes and the picker, 3 to rate, ⌘Z and ⇧⌘Z, Space in the Library, the tree and Network, N for Add Next, ⌫ on a set's song and on an idea with ⌘Z back, ⌥⌘2 and Return on a star. All pass.
- **Fixed after it** (not in build 143; in the next build): the tree's arrow keys now work after Network without a click, and the inspector no longer stands open and empty beside Import and Ideas.
- **Found and left for next** (docs/plans/m1-followups.md, "From the Mac check"): one ⌘Z undid a note and a rating together; the transition editor's status control is the Mac's blue accent.

### Tests

- iPad, Smoke, Editing, Show on Map and keyboard, on the fixes: 40 run, 26 pass, 12 skipped (iPhone-only), 2 fail (the known set page and Network audits).
- Builds: iOS Simulator and Mac Debug, 0 warnings in our code. Packages unchanged since build 143 (459, 132, 65, 1).

## 2026-11-17, morning: M1 step 1, the Network view and a first djay import, build 143

### Only Nick can do these

1. **Approve the copy:** 104 new words in one table, [docs/copy/m1-step1-copy.md](copy/m1-step1-copy.md), plus 9 for the djay row (`importHome.djay.*`). Approve all, or name the ones to change. They ship as drafts until then.
2. **Keep or overrule the art director's calls** (docs/decisions.md, "2026-11-16, night"). The ones you'll notice: tapping a transition on a Song page now opens the transition; the map always shows four steps; iPhone has three tabs (Ideas is a row at the top of the Library); in the Network, songs are key-coloured stars, not covers.
3. **Try djay on the Mac:** Import, then Import from djay. It reads a copy of your djay library (never the live one): 277 songs from your Mac, 25 matching your notes and 252 new. Nobody could run it in the app tonight, so tell me if it errors. Also check the key table: `python3 -I Tools/djay/key-check.py` lists songs per djay key index next to the key Starhop reads; it's provisional (11 of 17 matched).
4. **The Mac hand check** (its screen was locked all night, so nothing new was seen on the Mac): on a set page, click a song and the line between two songs (the inspector should open; the fix for iPad was applied to the Mac unseen); type n, N, 0 to 5, Space and ⌫ in every text field (notes, cue points, set name, New Idea, searches) and confirm they type; ⌘Z and ⇧⌘Z after a rating and a delete; Space in Tree, Network and Library; Return on a star in Network, then the arrow keys in the tree.
5. **iPhone:** shake to undo after a rating. It isn't verified, and may not work (iPad's ⌘Z didn't until a fix tonight).
6. Still open: Push Notifications before M2, domains and handles, about ten DJs for external TestFlight, the privacy label before 1.1.

### What's in build 143

- **Editing:** a transition's flames, status, technique, cue points, notes and star, saved as you go; add a transition from a Song page, the map's empty side or a context menu, through the song picker (best key and tempo matches first).
- **Sets and chains:** the list, the set page with its key rail, the line between each pair (saved, or Save Transition), reorder, remove, rename, duplicate, delete, Add Songs, "After the last song", and the flow chart.
- **Ideas** (a sidebar row on iPad and Mac, a Library row on iPhone) and the **Import page** (iPad and Mac).
- **Undo and redo** for every edit, named in the Edit menu (⌘Z on iPad and Mac).
- **The map at four steps:** far steps fainter, single best next card, "N more" at every step, the edges fading only where the tree runs on, Add Before and Add Next slots on an empty side.
- **The Network view:** a Tree/Network switch on the Map; the whole library as a star chart, coloured by key, with labels that fit; tap a star to go to it in the tree.
- **Mac:** Space plays from the Library again, the focus card's artists on one line, and Import from djay (first try).
- **Not yet:** tapping a line on the map, the focus card's Add buttons, the export screens (the engine is in), Apple Music.

### How it was checked

- **Design gate:** the art director (a standing Opus role from tonight) passed the map, the Network view and every new screen on iPhone and iPad, dark, light and at large text, after three rounds of fixes. The Mac couldn't be shot.
- **Fable's look before the cut: GO**, with two patches it asked for (haptics off `.sensoryFeedback`, the focus card's energy bars), both in.
- **Crashes found and fixed tonight:** a haptic reading a removed view after an import, and the flames' row trapping on SwiftUI's background renderer at the largest text size.
- **Found by the new UI tests and fixed:** the iPad set page opened no inspector; ⌘Z did nothing on iPad; a new set's name appended to "Untitled Set"; no Rename in the set's title menu.

### Tests

- StarhopCore: 459 tests in 59 suites, pass. StarhopStore: 132 in 19, pass. StarhopSources: 65 in 8, pass. StarhopAnalysis: 1, pass.
- Strings: 261, every one approved or a draft, no dashes (`Tools/strings/check.py`).
- Builds: iOS Simulator and Mac Debug, 0 warnings in our code.
- UI tests at the release commit (69bb98f), in three goes per device (UITests/README.md):
  - **iPhone 17 Pro:** 85 run, 65 pass, 17 skipped (iPad-only), 3 fail.
  - **iPad Pro 11-inch, landscape:** 85 run, 62 pass, 21 skipped (iPhone-only), 2 fail.
  - **Pass on both:** all of M0's suites (audit, Dynamic Type, hit targets, keyboard, VoiceOver), every Show on Map test, every gate shot, and the editing tests behind tonight's fixes (the iPad between-line tap, ⌘Z, a new set's name, Rename).
  - **Fail on both:** `SmokeTests/testOpenSet` and `testNetwork`, accessibility audits. The set page's decorative key rails need hiding from VoiceOver, some hit regions are under 44pt, and some text doesn't scale. The Network's star labels are fixed-size and some read under 4.5:1 on iPhone. Nothing crashes; they're next.
  - **Fails on iPhone:** `EditingTests/testTypingInNotesTypesSpacesAndDigits` can't find the flames after typing in the notes. Space and digits did type there in an earlier run; this is next too.

### Only a device or a person can check

- A far hop at four steps at 120Hz; drag to reorder on a set page; the keyboard over the notes field; shake to undo.
- Everything new on the Mac (item 4), and djay end to end.
- rekordbox opening the exported XML, once the export screens land.

### Next

1. The three failing UI tests above.
2. The export screens (set page share menu, File > Export Backup), from the engine already in StarhopCore/Exports; the art director writes their look first.
3. djay: the suggested-transitions review screen (472 plays became 267 suggestions, none saved yet), and calibrating the key table with Nick.
4. Fable's should-fix list ([docs/plans/m1-followups.md](plans/m1-followups.md)): undo after delete and re-add, notes undo while the field has focus, `isEditingText` with one owner, Mac arrow keys after Network, the map jumping when a transition is added on a fitted map.
5. The art gaps (docs/design/art-gaps.md): tappable map lines and the focus card's Add buttons first.
6. Usage: the weekly limit went from about 70% to 84% overnight. The 5-hour limit paused every agent from 01:05 to 03:20, and a stale simulator lock cost the final UI run two hours (fixed: the lock now notices a dead holder).

## 2026-11-16, evening: the Mac hand check, and build 65 on Nick's phone

### Only Nick can do these

1. **Before M2:** turn on Push Notifications for the App ID (CKSyncEngine needs it). Still open from planning: domains and handles, and about ten DJs for external TestFlight.

### What Nick checked

- Build 65 on his iPhone: Show on Map on Wayside while it plays works in both cases. The freeze is fixed on a real device.
- The iPad focus card's artists stay on one line: "It's cleaner." The Mac should match (below).

### The Mac hand check

Debug build of `b8fd5e7` with the app in front (computer use) and Nick's seed imported. The TestFlight Mac app shares the same data folder, so it ran without `-StarhopReset`.

1. **Arrow keys in the Library: pass.** Click Cops & Robbers, Down twice, Up once: the blue row moved one row per press.
2. **Space on a Library row: fails.** With the table focused, Space neither plays the selected song nor pauses the one playing, though Song > Play Preview is enabled and shows Space. On the Map, Space pauses and plays. This morning (43b7728), before the table took keyboard focus, Space played from the Library, so the arrow-key fix most likely broke it. **Return on a row: pass** (shows it on the map).
3. **⌘K, "spring", Down, Up, Return: pass.** Spring is first, the highlight moves down and back, and Return lands on Spring.
4. **VoiceOver labels**, read from the accessibility tree rather than with VoiceOver on:
   - The Show picker's label is "Show" and its value "Before and After": pass.
   - A Library row's art button has the song's title as its value ("Wayside") but no label. "Play Preview" is only its help text, so VoiceOver most likely says "Wayside, button" and gives the action only as a hint: **half**.
5. **The same backup twice: pass.** "Already in your library" shows one gold Done, and Return closes it.

Also seen: the Mac map made room for the player bar without freezing, and Spring's artists take two lines on the Mac focus card.

### Next session, before M1

1. Space in the Mac Library: make it play and pause again, and keep the arrow keys.
2. Give the Mac art button its label ("Play Preview", value the title), as on iPhone and iPad.
3. Artists on one line on the Mac focus card too, scaled down to fit (Nick's call). Today the Mac card wraps where the iPad fits at 95% (`App/Features/Map/SongCard.swift`, `names`).
4. Set up the art director (HANDOFF.md, Models and review).

## 2026-11-16, afternoon: the Show on Map freeze is fixed, build 65

### Only Nick can do these

1. **Install build 65 and try Show on Map while a preview plays.** Play Wayside, then Show on Map from its Song page, from the Library, and again after scrolling the Library until the tab bar shrinks. Build 40 froze on these. If anything freezes, send TestFlight feedback; a screenshot is enough.
2. **A five-minute hand check on the Mac** (or leave it unlocked and a session will do it):
   1. Library: click a row, press Down twice, then Up once. The blue row moves one row per press.
   2. On that row, Space plays and pauses; Return shows the song on the map.
   3. Map: ⌘K, type "spring", press Down then Up, then Return. It lands on the highlighted song.
   4. VoiceOver (⌘F5): the Show picker says "Show, Before and After"; a Library row's art says "Play Preview" and the song's title.
   5. Open the same backup twice and press Return on "Already in your library". The gold Done closes it.
3. **The iPad focus card's artists now fit on one line, about 5% smaller,** on a song like Spring. The iPad gate passed them on two lines. Say if you want two lines back.
4. **Before M2:** turn on Push Notifications for the App ID (CKSyncEngine needs it). Still open from planning: domains and handles, and about ten DJs for external TestFlight.

### What was wrong

When the map moved to a song, a preview's player bar (or the iPhone tab bar shrinking) changed how much of the map shows. If the map hadn't finished moving yet, it asked to move again, and SwiftUI's scroll view answered the two requests in turn, forever, at full CPU. The same path sometimes left the map blank after a jump. Now the map keeps one list of where it still has to go: it never asks twice for the same place, ignores the scroll view's echoes of its own moves, and waits while it's off screen.

### What runs

- Built from the commit that adds this note (the freeze merge c7632e3 plus docs and one comment), pushed to main. Starhop 0.1.0 build 65 is on internal TestFlight for iPhone, iPad and the Mac.
- New since build 40: the freeze fix, your approved copy, Length crediting Apple Music only for songs with an Apple Music ID, and the Mac gate's fixes (arrow keys in the Library, Go to Song ranking titles first, two-line titles on the focus card, the toolbar band, the import sheet's Done buttons, the Show picker's VoiceOver label).
- Design gate (Fable 5.2): **iPhone pass, iPad pass, Mac pass** in a real window (`shots/m0-mac2/CONFIRM.md`, gitignored). The Mac hand check above covers what a screenshot can't show.
- Fable checked the freeze fix twice and said ship. Against build 40's map code, the new tests catch its freeze (one test) and its blank map (three).

### Tests

- StarhopCore: 288 tests in 41 suites, pass.
- StarhopStore: 54 tests in 7 suites, pass.
- StarhopSources and StarhopAnalysis: 1 test each, pass (stubs until M1).
- Strings: 148, all approved, no dashes (`Tools/strings/check.py`). Nick approved the last two ("2 of 32 songs" and "Length unknown") after build 65 went up; the words in build 65 are the same.
- Release scripts: 64 tests, pass.
- UI tests, iPhone 17 Pro simulator: 48 run, 34 pass, 13 skipped (iPad-only), 1 known issue (the import sheet's fitted detent), 0 unexpected failures. All 12 Show on Map tests that run on the phone pass.
- UI tests, iPad Pro 11-inch simulator, landscape: 48 run, 28 pass, 11 skipped (iPhone-only), 9 known issues (the sidebar's "Map" and "Library" predicted clipped at AX5, and the Library table's partial Dynamic Type), 0 unexpected failures.
- Debug builds for the iOS Simulator and the Mac: 0 warnings in our code.

### Only a device or a person can check

- **Show on Map while playing** on a real iPhone and iPad (item 1).
- **Mac:** the hand check above, dragging a backup onto the window, and a far jump.
- **iPhone and iPad:** the largest text size on import and on a song's Mixes Into, hopping with the phone sideways, and VoiceOver across the map.
- The far jump holds one ~100ms frame on the simulator's Debug build. A phone at 120Hz will say whether that reads as a pause.

### Notes for the next session

- iPad Go to Song with the on-screen keyboard: the search field scrolls out of view. It predates this work and wants its own fix.
- Fable's notes on the freeze fix, none blocking: the keyboard ring's scroll expiry never ran on a device, and the two off-screen tests depend on an 8-second timer (if the runner is slow they stop testing; they can't fail falsely).
- Six recorded known issues in the UI tests no longer show and could be pruned.
- `Tools/shots/shoot.sh` can't pass multi-word arguments or turn the iPad to landscape. A working copy is `build/merge-mac2/shoot-copy.sh` (gitignored); fold it in.
- Next: M1 (docs/milestones.md), starting with editing everywhere.

## 2026-11-16, morning: M0 built, on internal TestFlight

### Only Nick can do these

1. **Add yourself as a tester.** App Store Connect, Starhop, TestFlight, Internal Testing, Internal, then the + next to Testers. The API refused it (409), so it has to be by hand, once. Every later build reaches you on its own.
2. **Install and try it.** TestFlight on iPhone, iPad and the Mac, then AirDrop `DJ notes.enriched.segue.json` to the phone (or put it in iCloud Drive) and open it. That's M0's done-condition: 32 songs with BPM and key, 14 transitions on the map, previews play.
3. **Unlock the Mac for about 15 minutes** when you can. It was locked all night, so the Mac has no real-window shots and hasn't passed its design check. A session can shoot and check it as soon as it's unlocked.
4. **Say if you want any of these back to the spec.** I'd keep all of them; each was a gate reviewer's call against the shots.
   - The whole window goes dark while the Map shows. The spec has the sidebar follow the system, but a light sidebar beside the night map looked like a grey slab.
   - The iPad map's step gap is 64pt, not 80, so all four cards fit.
   - The map never zooms out past 80%, so text stays readable. On a busy song the outer cards run off the edge.
   - "N more" sits in its own row under the cards.
   - The artwork tint behind the map is 24% on iPad and Mac (spec 18%), with a brightness cap so a white cover doesn't grey the night. iPhone stays at 18%.
   - Dropping a file dims the window to 70% night behind a panel (spec 30%), so the drop target reads over a busy map.
   - The iPhone import sheet fits its content instead of half the screen.
   - The iPad Library table caps Title at 400pt and gives Energy the rest.
   - Far jumps and Reduce Motion use the same crossfade; a far jump first dims the old map.
   - The iPad focus card shows the artist on two lines.
5. **Three importer rules to confirm.** Re-importing a backup fills gaps on songs you already have and never overwrites them. Re-importing a set ignores the file's version number. Values in a file named `.enriched.` count as preview estimates.
6. **Copy.** All 146 strings are DRAFT. Three need your call before the copy pass:
   - The Song page credits "Apple Music" as the source of Length. The spec only names "Estimate" and "From your backup".
   - Go to Song is headed "Library" on a fresh launch, before there's anything Recent.
   - "1 transition skipped. Its songs weren't in the file." is a new singular line.
7. **Before M2:** turn on Push Notifications for the App ID (CKSyncEngine needs it). Still open from planning: domains and handles, and about ten DJs for external TestFlight.

### What runs

- The app is built from `6e74147` (pushed to main). Starhop 0.1.0 builds 25, 35 and 40 are processed and valid on internal TestFlight for iPhone, iPad and the Mac. Build 40 has everything below.
- Library with artwork and BPM and key badges, Song page with Mixes into and Comes from, the map (before and after, two steps, hops and far jumps), previews with an Apple Music link, and import by ⌘O, toolbar, drag and drop and Open In.
- iPhone has Map and Library tabs. iPad and the Mac use a sidebar with an inspector.
- Keyboard on iPad and the Mac: ⌘O, ⌘F, ⌘K, ⌘0, ⌘1, ⌘2, Space to play, arrows. UI tests cover the iPad; the Mac's are unchecked. On iPad, Open Backup and Find always look enabled in the menu bar (UIKit asks SwiftUI's own delegate); pressing them when there's nothing to do does nothing.
- Design gate (Fable 5.2, four rounds plus a last check): **iPhone pass, iPad pass, Mac not passed** for lack of real-window shots. Verdicts and shots are in `shots/m0-last/` (gitignored).

### Tests

- StarhopCore: 249 tests in 38 suites, pass.
- StarhopStore: 47 tests in 6 suites, pass.
- StarhopSources: 1 test, pass (a stub until M1).
- StarhopAnalysis: 1 test, pass (a stub until M1).
- Strings: 146, all DRAFT, no dashes (`Tools/strings/check.py`).
- Release scripts: 59 tests, pass. After build 40, a run decides its folder once and stops if HEAD or a file changes mid-run (an edit during build 40's archive made the first try upload nothing).
- UI tests, iPhone 17 Pro simulator: 29 run, 21 pass, 8 skipped (iPad-only keyboard tests), 0 unexpected failures, 1 known issue (the import sheet's fitted detent, 4 accessibility audit items).
- UI tests, iPad Pro 11-inch simulator, landscape: 29 run, 0 unexpected failures, 8 known issues (the sidebar's "Map" and "Library" predicted clipped at AX5, and the Library table's partial Dynamic Type). Six recorded known issues no longer show and could be pruned.
- Debug builds for the iOS Simulator and the Mac: 0 warnings in our code.

### Only a device or a person can check

- **Mac:** glass, sidebar, inspector, the Go to Song popover; the player's song title in dark mode; rows under the column header; ⌘O, ⌘F, ⌘K, ⌘0, Space and arrows, with one Open and one Find in the menus; dragging a backup onto the Map and the Library; a far jump.
- **iPhone:** hops from the first frame, a two-step hop, a far jump (the start and the sky colour at the swap), Reduce Motion, the player over the Library (refracted row text behind it), the largest text size on import and on a song's "Mixes into", and hopping with the phone sideways.
- **iPad:** ⌘O and ⌘F on a real keyboard, the largest text size in the inspector, hops and jumps.
- **Both:** VoiceOver across the map (play order, key names), and Open In from Files, then Show Map.
- The far jump holds one ~100ms frame on the simulator's Debug build while it builds the new map. A phone at 120Hz will say whether that reads as a pause.

### Notes for the next session

- `Tools/shots/shoot.sh` can't turn the iPad to landscape. This round turned it with one UI test inside the shared lock and shot without rebooting; fold that into the script.
- Check `CGSSessionScreenIsLocked` before any Mac shoot (docs/lessons.md).
