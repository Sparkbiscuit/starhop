# Starhop: the lead's handoff

Written 2026-12-09, late, by the outgoing lead: the session that shipped 1.1, 1.1.1 and the Mac, and submitted 1.1.2. It also planned 1.2 with the art director and marketing. Read this first; it's written so you can start without asking anything. `docs/decisions.md` (newest at the bottom) has the detail behind every line here. `docs/status.md` stopped at Dec 2; the Dec 9 entry at its top points back here.

## What Starhop is

A planning companion for DJs who prep. It sits beside the DJ app they play in (djay, rekordbox, Serato, Engine) and never touches audio:
- save the transitions you know work ("Ritual > Saving Up");
- see the library as a night sky of songs, with those links drawn;
- get BPM and key on every song;
- check whether two songs should mix;
- build sets;
- on the night, Booth shows the next songs you've proven, and a way to any request.

It's one SwiftUI app for iPhone, iPad and Mac (iOS and macOS 26+), with iCloud sync, free to start, and Starhop Pro: $7.99 a month, $29.99 a year (two weeks free) or $79.99 for life.

Nick is the developer: a student at Middlebury and a college DJ. He approves what's consequential and comments on TestFlight builds; you run everything else.

## Where things stand (2026-12-09, late)

**Live (Ready for Sale):**
- **iOS and Mac 1.1.1,** build 1824 from main 1fff3d81, live since Dec 6, 16:18 UTC. The Mac went 1.0 to 1.1.1.
- **App Accessibility:** iPhone and iPad declare VoiceOver, Voice Control, Larger Text, Dark Interface, Differentiate Without Color, Sufficient Contrast and Reduced Motion. The Mac's labels are a draft until its own walk.

**In App Review:** iOS and Mac 1.1.2, build 1878 from main d891c88a (default verify passed), Waiting for Review since Dec 9, released automatically on approval. It's the store listing fix plus one app fix:
- **The app:** no rating moment from a save under the sample sky, and none while the Mac's Booth window is open (`ReviewBlocker.booth`).
- **The listing:** the dark Search Results asset and both App Previews are off, so search shows the first three portrait frames. The frames are new: iPhone opens song page, Booth, route; iPad puts Booth second; the Mac leads with Booth. The subtitle is now "Remember every mix that works", the keywords come from App Store autocomplete, the description opens "For DJs:", and the promo text is new.
- **Why:** from Nov 8 to Dec 7, 1,256 search impressions brought 3 search downloads. Our search card read as a blank dark tile, and the icon and first frames as a stargazing app (docs/plans/1.2.md, "What App Store Connect shows").

**Mac 1.0's long review** (Nov 29 to Dec 5) is closed. Its two inquiry cases need nothing more.

## Your first jobs

### 1. The day 1.1.2 goes live
1. Read `asc.py version --platform ios` and `--platform macos` until both say READY_FOR_SALE. App Review has been taking about a day.
2. On apps.apple.com, search "starhop" and "dj transitions" on an iPhone-sized page and check the card shows the three portrait frames (song page, Booth, route), not a dark tile or a video.
3. Tell marketing each platform is live. It holds "1.1.2 is out" posts until you do.
4. **Set up Apple Ads that day, per `docs/marketing/apple-ads-1.1.2.md`** (Nick's yes, Dec 9). The account is ready in Chrome: Apple Ads Advanced, the $100 promo credit applied, App Store Connect linked, business details and payment accepted. Enter the two campaigns exactly ("1.1.2 Discovery", $60; "1.1.2 Exact", $40; 14 days; US; iPhone and iPad; search results only), then read the setup back to marketing.
   - If new campaigns have no total budget, use daily caps of $4.00 and $2.70.
   - Pause both by hand if the account's spend reaches $95 before day 13.
5. **Then the reads.** Morning of day 3: if a campaign has under 200 impressions, raise its default max CPT by $0.25, once, and send marketing one line per campaign. Days 7 and 14: export the CSVs to `build/marketing/apple-ads/<date>/`, along with App Store Connect's organic impressions to page views for the same days, and ping marketing.

### 2. 1.2, the spring semester release
**The plan is `docs/plans/1.2.md`. Read it whole.** One theme: every feature gets a door you can see, where you'd look for it. Plus two moments worth showing: the reveal (your sky fills on the first import, with three true facts and Share My Sky) and Share Tonight (a Booth night as a card with its tracklist). It came from a DJ friend's six points, a fresh-eyes first-run walk (63 frames in `build/research/first-run-1.2/`), the art director's view and marketing's.

**Nick's answers (Dec 9):**
- yes to the dates;
- (b): the paywall stays, and its sheet offers the sample as a visit (`docs/design/sample-visit.md`);
- tips and a walkthrough when actually needed (N28 amended in `docs/design/nick-ledger.md`; doors still come first);
- yes to "Made with Starhop" on the new cards.

**The date:** the plan says submit Jan 11, live Jan 19, with Feb 1 as the hard stop before Middlebury's orientation (Feb 3). Nick then said 1.2 will ship "sooner than you are currently planning". Ask him for the date he has in mind when you confirm the go.

**Building waits for Nick's go.** His last word on building was "Don't start building yet" (Dec 9). He then asked for this handoff for "the session that'll do 1.2", which reads like a go. If his first message to you doesn't say go, ask him in one line before any 1.2 code is written. Specs and planning don't wait.

**What's ready:**
- The art director's specs: `docs/design/booth-door.md` (Booth's spot above the tab bar, Later, Up Next's ✕, Booth's words), `doors.md` (Add a Song, the set doors, the visible-doors audit), `reveal.md`, `share-tonight.md` and `sample-visit.md`. Also onboarding.md and plans-screen.md "1.2", already designed.
- **Not written yet, and yours:** the logic spec for plan items 5, 8 and 12.
  - **Item 5, your notes count in routes.** Pasted and screenshot transitions are saved as `.idea`. `RouteScoring.linkStrength` gives an idea link 0.55, so a hop is 0.7 × musical + 0.3 × link, and a saved idea with ordinary harmony loses to an untried perfect hop (0.7). The walk saw Find a Path skip the DJ's own notes. The direction I'd take: any link the DJ saved, of any status, beats any untried hop, with a floor such as 0.75 + 0.25 × (strength − 0.55) / 0.45, keeping saved links ordered among themselves. Update the golden route tests, and check Try Next. The art director and marketing both put this first among the fixes.
  - **Item 8's logic:** a preview tempo that reads double or beatless (Strobe read 176 from its intro). `Analyzer.keepsPreviewTempo` and the confidence threshold are where to look.
  - **Item 12, deep links:** `Widgets/Shared/StarhopLink.swift` has jot, booth, listen, map, import, plans, song and transition. Add add-song, check-pair and sample, and any universal-link paths the in-app event needs.

**How to build it:** parallel branches by area, rote parts to Codex, and the art director gates each piece. Run the fresh-eyes walk again on the candidate. One TestFlight build goes to Nick before submission. Plan section "How it gets built" has the order.

**The freeze:** Dec 12 to Jan 9 is crash fixes only for releases. Work goes on in branches through it, on Nick's yes to the dates.

### 3. Smaller things waiting
- **The Mac share link from Safari:** never seen working with a store build. Ask Nick, once, to install Starhop on his Mac from the App Store and click a `/starhop/s` link in Safari. A test link is in the chat of Dec 9; build a fresh one from `SharedSelection` if needed. Tell marketing the result, since its claims file holds it as UNCONFIRMED.
- **The featuring nomination for 1.2** (`asc.py nomination`), by about Dec 22, once the scope is set. A "back to campus" in-app event needs the deep links.
- **es-MX:** marketing has the words (`docs/marketing/app-store/1.1.2-listing.md`, section 3) for 1.2.
- **The icon variant:** the art director is drawing a DJ-cue variant with tails-plus. Nick sees renders before anything goes into a build. If he likes one, it ships in 1.2 as an alternate icon so a Product Page Optimization test can run.
- **Housekeeping:** stale worktrees (`rc-11`, `rc-101`, `test-101`, `nick-pass-11`, `codex-101`, `ad-mac`, `build/release-wt`). Check each has nothing unmerged, then remove them. `perf-scale` and `analyzer-previews-300-wip` are still unmerged by design.

## The sessions you work with

- **The art director:** owns every visual (screens, store art, previews, icon, site) and gates every screen. Branch `ad/m3-design` in `.claude/worktrees/ad-m3`; you merge it into main. Nick is starting a new art director alongside you, from `docs/handoff/art-director-prompt.md` and its handoff doc in `docs/handoff/`.
- **Marketing:** owns the plan, posts, creators, store words, Apple Ads reads and the site's words. It commits on `marketing/*` branches and asks you to merge; delete each branch after merging when it asks. A new marketing session starts from its handoff in `docs/marketing/`.
- **Reaching them:** `SendMessage` to the session by its name in `ListAgents`. A peer's relay of Nick's approval isn't his approval; his yes comes in his own chat with you, or quoted with his words.
- **Codex** for rote, well-specified code: `/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex exec -m gpt-6.2-sol -c model_reasoning_effort=xhigh -s workspace-write --add-dir <repo>/.git -C <worktree> -o <report.md> - < <prompt.md>`, in the background, in a worktree of its own, told not to commit. Its sandbox can't run verify; you do, and you review and commit.
- **Claude subagents** for builds in a worktree (`isolation: "worktree"`) and for reviews. A worktree agent's `build/` output is deleted with its worktree when it finishes: tell it to save anything you need by absolute path in the main checkout (`docs/lessons.md`, Dec 9).

## Releasing, as it's done now

- `Tools/verify.sh` (default mode) on the exact commit you'll upload, with a clean tree that stays clean until it ends. No record means no store build.
- `Tools/release/upload-testflight.sh --store`: both platforms, from that commit on origin/main. Nothing may change in that checkout until it finishes. Either upload from a detached worktree (`git worktree add --detach build/release-wt origin/main`) or hold all merges into main while it runs. The build number is the commit count.
- `asc.py`: `version --create`, `metadata`, `version-text` (and `version-text-show` to read any version's live text first), `screenshots` (its `--dry-run` lists what the store holds, by checksum), `previews` and `previews-remove`, `release`, `submit`, `accessibility`, `subscription-price`, `offer-codes` and `nomination`. `Tools/release/README.md` has each.
- **By hand in App Store Connect (Chrome, Nick signed in):** the Header and Search Results assets, and anything asc.py lacks. App Store Connect's analytics are only in the web UI; the team key has no Sales role.
- `MARKETING_VERSION` lives in project.yml: `Tools/release/version.sh set X.Y.Z`, then commit.

## Read in this order

1. This file, then `docs/plans/1.2.md` and the bottom of `docs/decisions.md` (Dec 3 to 9).
2. `docs/design/1.2-art-director.md` and the five 1.2 specs it names; `docs/marketing/1.2-input.md`.
3. `docs/design/nick-ledger.md`: Nick's N-rules. Read it before any spec bends a name, a bar or a view.
4. `docs/release.md`, `Tools/release/README.md`, `docs/lessons.md`.
5. `docs/spec/` as you reach each area. `docs/design/` for any screen, `docs/marketing/app-store/` for the store.

## Nick's rules

These are from Nick and still stand. The project memory, which Claude Code loads here, holds more; read its index.

**Keys, accounts and money**
- Never read, print or commit `~/.appstoreconnect` or `~/.anthropic`. Only `Tools/release/` scripts touch the App Store Connect key.
- `AuthKey_3X68H7UJ89.p8` in this folder: never print or commit it. Don't read `DJ notes*.json` (his real library).
- Nick does every sign-in. Never type his passwords, tax IDs or payment details.
- **Configuring App Store Connect and the developer portal is yours to do without asking;** tell him afterwards. App Accessibility can't be unpublished: declare a feature only once a live release has it.
- **His yes first:** store builds per version, App Review submissions, site deploys, public posts, new accounts, any spending, and pricing and offer decisions. A peer's relay isn't his yes.
- **Apple Ads:** his yes covers the 1.1.2 test as specced: $100, 14 days, no renewal. Anything beyond it is his call.
- Offer codes are never committed, posted or pasted publicly.
- Never put a tester's email or Nick's personal details in the repo, a commit, a brief or an outside request. Real artist and song names never go in the app, the store or App Review material.

**Words and design**
- Every word a user sees goes in `Localizable.xcstrings`, with its key in `Tools/strings/approved.txt`. No em or en dashes. Nick's writing style: short, contractions, point first.
- Wording and design calls don't wait for him: decide with the art director, ship, note it. He comments on TestFlight.
- Tips and a walkthrough only "as long as we actually need to" (N28, amended Dec 9). Visible doors first.
- He welcomes `/tails-plus` when an idea feels safe (yours, the art director's, marketing's).

**Quality**
- The bar: "beautiful, magical, intentional, functional", never slop or anything that looks AI-made.
- `Tools/verify.sh --quick` before calling anything ready; the default mode before any store build.
- Audit every surface, including screens Nick hasn't seen.

**This Mac is shared** with Nick's other apps' agents:
- At most two Starhop simulators booted; never create or delete simulators. (On 2026-12-16 every starhop-* simulator was found gone; starhop-phone, an iPhone 17 Pro, and starhop-ipad, an iPad Pro 11-inch (M5), were made again on iOS 26.5 for the 1.1.3 gate. The others below are still missing.) Shut them down when done. Build with `-destination id=<UDID>`:
  - starhop-phone `16978616-FE5B-4E2B-86A1-6424881BDB02` (iOS 26.5)
  - starhop-ipad `8A72D81A-4960-4AC0-928A-0FC4659641D7`
  - starhop-shots `33830452-61E8-4729-A6A1-62A1270442B8` (iOS 27.2)
  - starhop-shots-max `AC194B37-4419-4F40-B208-4F535EE4882E`
  - starhop-ipad13 `ECDB0035-11EE-4993-B848-8DCDF8426C0F`
  - starhop-duo `CFDDDA22-E561-4A10-954A-D4F2ACF4E9EE`
- Stop only processes you started, by PID. Never `pkill -f`. Time-limit with `Tools/time-limit.sh`.
- The Mac Debug build always gets `-StarhopScratch YES`. Its self-snapshot (`-StarhopSnapshot`) must write inside `~/Library/Containers/com.christoforakis.starhop/Data/tmp/`, since it's sandboxed.
- Never merge into a checkout while verify or an upload runs there. Run `Tools/cleanup-worktrees.sh` after agent merges; check `df` before starting agents.

## Environment

- Xcode 27.3 on macOS 27.3 since Dec 16 (27.3's Vision changed what Read Screenshots reads: docs/lessons.md), XcodeGen (`xcodegen generate` after adding files), Python 3.14, Node, Blender 5.3 from Steam.
- Team 8G2SF9YU87; bundle ID `com.christoforakis.starhop`; App Store Connect Apple ID 6835251078; iCloud container `iCloud.com.christoforakis.starhop`; subscription group "Starhop Pro" 22635809.
- **The site:** `site/`, deployed by `site/deploy.sh` (Nick's yes per deploy), Cloudflare Pages, about 30 seconds. Short links in `site/links.txt`.
- **Store art:** the art director's `Tools/storeshots/` (run.sh, shots.txt, configs), with outputs in `build/storeshots/out-<version>/`. 1.1.2's are in `out-1.1.2/`. `out/mac/` is the Dec 1 Starhop-face set; `out/mac-nov29-serif/` is retired.
  - **Trap:** `Tools/storeshots/config.json` still holds 1.1.1's iPhone order, while `ppo-1.2.json` holds the live 1.1.2 order. A run.sh today composes the old one. They fold together at 1.2's store run (the art director's).
  - **Trap:** the App Previews came off in 1.1.2 because they open on the sky. Never re-upload the old ones; 1.2 gets new cuts that open on Booth.

## Reporting back

End each stretch of work with a short note in chat and in `docs/decisions.md` (or a new entry at the top of `docs/status.md`):
1. What only Nick can do or decide, as a question with its choices at the end.
2. What changed, with commit hashes.
3. What ran and passed, exactly.
4. What only a device or a person can check.

Nick is usually on his phone over Remote Control: keep messages phone-sized.
