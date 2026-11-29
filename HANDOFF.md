# Starhop handoff

Read this first. It's written so a fresh session can start building without asking anything.

## What Starhop is

A DJ transition map and set planner for iPhone, iPad and Mac. Save the transitions you know work, see where they lead, check whether two songs will work, build sets and chains, and take them to djay, rekordbox or Serato. It's a planning companion, not a DJ app, and never mixes audio. It's paid: a free tier, then Starhop Pro ($4.99 a month, $29.99 a year with a 14-day trial, $79.99 lifetime).

Owner: Nick (Nicholas Christoforakis), a college sophomore who DJs house, pop and German party rap in djay Pro. He doesn't write code. His time goes to device testing, sign-ins, App Store Connect and decisions. Plan accordingly, and never hand him code to write.

## Status on 2026-11-25, morning

- **Build 0.1.0 (758)** is on internal TestFlight (iPhone, iPad, Mac), from cb9e732: build 735 (the overnight sprint) plus a morning pass (speed over big libraries, Paste Notes' Check this one, Booth Request's genre tiebreak, art director batch 9). docs/status.md has both entries: what's in them, what each check caught, the device-only checks and the leftovers.
- **Next:** Nick's device checks of 758; the art director's top three (docs/design/desk/2026-11-24-first-use-walk.md); the leftovers in docs/status.md (the swapped-halves limit, a pasted list's first line, the name cache past 8,000 songs, the Star Map's first draw at 2,000 songs); previews-300 and the key model's next step. Every cut goes through verify.sh, a Nick pass and a fresh-context code review (docs/release.md).

## Status on 2026-11-17, evening

- **Tonight's sprint** (docs/plans/sprint-2026-11-17.md) answers Nick's notes on build 143: Jot a Transition everywhere (the compose button, ⌘N, the Home Screen quick action, a Siri and Action button shortcut, Apple Music's now playing), Paste Notes, Apple Music search and playlists, the Star Map opening on the sky (Wheel and Constellations, nebulae on the way), Find a Path, energy v2 with corrections on the Song page, the new navigation, and the app dark everywhere. docs/status.md has the details and the test counts; docs/decisions.md has the calls.
- **The art director is a standing session** in Nick's session list ("Starhop art director (standing session)"), and Nick talks to it directly. It owns docs/design/** (desk notes in docs/design/desk/), the AppIcon set and Tools/icon/**, and the design canvas artifact. It shares the main checkout: never `git pull --rebase` over its files; fetch and fast-forward, and add only your own paths. Send it screenshots by path for a gate; its verdict comes first in its reply.
- **How the lead works** (Nick asked, 2026-11-17, with the article on folding subagents in): one lead loop does the integration and the UI; builders run in worktrees only for pieces with a clean interface (tonight: the analyzer, Apple Music, the Star Map, the tree, routes), and no separate planner or advisor agents.
- **Next:** Nick's device checks of the next build; the nebula Wheel if it isn't in; the open items in docs/status.md.
- **The web prototype** (`web/`) works and is live at https://christoforakis.com/segue (still named Segue there). It is the reference for logic and feel; port its tested logic rather than re-deriving it.
- **The repo** is https://github.com/Sparkbiscuit/starhop (private), branch main. Commit often, with messages ending in a Co-Authored-By line naming your model, and push to main.

## Read in this order

1. [docs/decisions.md](docs/decisions.md): what's settled, with Nick's words.
2. [docs/milestones.md](docs/milestones.md): M0 to M4 and 1.1. **M0 is your first job.**
3. [docs/spec/product.md](docs/spec/product.md): features, free versus Pro, flows.
4. [docs/spec/architecture.md](docs/spec/architecture.md): stack, repo layout, porting table, testing, release.
5. [docs/spec/data-model.md](docs/spec/data-model.md): songs, transitions, sets, IDs, sync rules, backups.
6. [docs/spec/design.md](docs/spec/design.md): brand, layouts per device, key screens, copy rules.
7. When you reach them:
   - [spec/bpm-key.md](docs/spec/bpm-key.md)
   - [spec/mix-check.md](docs/spec/mix-check.md)
   - [spec/sources.md](docs/spec/sources.md)
   - [spec/monetization.md](docs/spec/monetization.md)
   - [spec/legal.md](docs/spec/legal.md)
   - [docs/release.md](docs/release.md)
8. Only if you need the reasoning: [docs/research/](docs/research/), nine reports from 2026-11-15.

## Nick's rules

These come from Nick, and from his standing rules on Lagoon Air, which apply here too.

**Keys and accounts**
- Never read, print or commit `~/.appstoreconnect` or `~/.anthropic`. Only the release scripts touch the App Store Connect key.
- `AuthKey_3X68H7UJ89.p8` in this folder is a temporary MusicKit key for the web version. It's gitignored; never print or commit it. Its only use is minting the web's developer token.
- Nick does every sign-in himself. Since 2026-11-18, configuring App Store Connect and the developer portal (capabilities, App Groups, iCloud containers, App Services, CloudKit schema steps the plan calls for) is Claude's to do in the browser pane without asking, then report what changed in chat and in docs/status.md ("go for it, don't let me limit that... just keep me informed afterwards"). Never type his passwords, keys or payment details.
- Claude may archive and upload **internal** TestFlight builds of Starhop ("I allow you to upload internal TestFlight builds for this app", 2026-11-15). External TestFlight, App Review and anything public need his yes first.
- Claude buys nothing: domains, handles, memberships and trademark filings are his.
- Never put a tester's email address in the repo, a commit message, a brief or chat.

**Words**
- Every word a user sees goes in `Localizable.xcstrings`. New strings no longer wait for Nick's approval (Nick, 2026-11-17: "in the future, you needn't even ask for approval on that"): add the key to `Tools/strings/approved.txt` when you add the string, with no DRAFT step, and list new words in the status note so he sees them.
- Copy follows Nick's writing style (the `my-writing-style` skill): no em or en dashes, short, contractions, point first. Use the plain register: names and facts, no explaining voice on the screen.
- Wording, copy rewords and design calls don't wait for him (2026-11-18: "Don't let asking me for approval slow you down, especially not for something as trivial as words"). Decide with the art director, ship, and note notable changes in What to Test or the status note. He approves only the consequential things and what truly needs a human eye; otherwise he comments on the TestFlight build.

**Quality**
- The bar is Nick's: "really high quality, not look like slop", "magical and beautiful and ultra-functional".
- The design bar in four words, Nick's: "beautiful, magical, intentional, functional". When two layouts both work, pick the one that looks intentional (one line over a wrap, a clean edge over a squeeze).

**Models and review** (Nick, 2026-11-16; docs/decisions.md)
- **Sonnet 5.5 at extra-high** for average or low-priority coding subagents (Agent `model: "sonnet"`, `effort: "xhigh"`; a workflow's `agent()` the same).
- **Haiku 5.5 at max** for rote work: release runs, shot captures, string catalog updates, doc sweeps, counts, lookups, and reviews against a fixed checklist (it builds, the counts match, every shot rendered). Not for judging code or shots: a review that has to find a bug goes to Sonnet, or Opus on important code.
- **Opus 5.5** for important code (the map and its motion, concurrency, the store and its migrations, sync, anything hard to undo) and for creative and design calls.
- **Fable 5.2** only for long-horizon planning, really tough plan or code decisions, and once right before each major TestFlight cut. Also when the same gate fails twice.
- **Workflows** stay small (two to four agents) and on Sonnet or Haiku unless the job is important. Lagoon Air found that wide fan-outs cost more than they found.
- **The art director**, from M1: a standing Opus 5.5 extra-high session, set up the way Lagoon Air's is (read `/Users/nichris/Desktop/Lagoon Air/build/coord/roles/art-director.md`, read only). It owns a design bar (`docs/design/art-bar.md`, to write: Nick's words, the departures he kept, the shots that passed), keeps a ranked design backlog, writes the look into every brief for something a user sees, passes each visual change from its shots, and walks every screen on all three devices before each TestFlight cut. Taste calls go in docs/decisions.md as "art director's call; Nick may overrule".
- Test the step that matters, on the real thing, and report exact results: which suites ran, how many cases, what didn't run. Say what only a device or a person can check. Don't oversell.

**This Mac is shared with Lagoon Air's agents**
- At most two Starhop simulators booted. The machine-wide cap is four (two with the lid closed); if four are already booted, wait.
- They exist (created 2026-11-15 on iOS 26.5); reuse them, never create-and-delete, because Nick cares about SSD wear:
  - `starhop-phone`, iPhone 17 Pro, `D4680B39-4477-4588-97E9-897D1DBEFB1C`
  - `starhop-ipad`, iPad Pro 11-inch (M5), `E241C8FC-F418-4CBD-A082-ACCAB379564B`
- Lagoon Air's foreman shuts down any booted simulator not named for one of its lanes unless a running process names its UDID. So always build and run with `-destination id=<UDID>`, and shut them down when done.
- Never touch Lagoon Air's, Meds' or Filuma's simulators, worktrees or the `/Users/nichris/Desktop/Lagoon Air` folder (read it, never edit it).
- Stop only processes you started, by PID. Never `pkill -f`.
- There's no `timeout` binary. Put a time limit on a command with `Tools/time-limit.sh <seconds> <cmd>`, which stops the command and everything it started. Never use `perl -e 'alarm N; exec @ARGV'` around swiftc, xcodebuild or swift test: it stops only the driver, and on 2026-11-18 the compilers it left behind took 245 GB and froze the Mac until a forced restart (docs/lessons.md).
- `Tools/compiler-guard.py` stops any Starhop Swift compiler that passes 8 GB or loses its parent, and logs it to `build/compiler-guard.log`. The hook in `.claude/settings.json` starts it before every shell command, in every session and agent here. If a build hangs on one file, stop the build, read that log, and find the line by compiling variants of the file, each under `Tools/time-limit.sh`.
- Don't keep work in `/private/tmp`; macOS deletes files there after about three days.
- System settings are Nick's to change. Tell him; don't touch them.

## Environment

- macOS with Xcode 27.2, XcodeGen 2.46, Node 26 (for `web/`) and Google Chrome (for web screenshots via `web/tools/shoot.mjs`).
- **Account:** team ID 8G2SF9YU87 (Nick's individual membership).
- **Identifiers:**
  - bundle ID `com.christoforakis.starhop`
  - iCloud container `iCloud.com.christoforakis.starhop`
  - App Store name "Starhop: DJ Transition Map", subtitle "Know what to play next" (was "Plan sets from mixes that work" until 2026-11-29)
  - App Store Connect Apple ID 6835251078 (SKU `starhop`)
- **The App Store Connect key** has the App Manager role. Exports sign through the Apple Account Xcode is signed in to, as in Lagoon Air (docs/release.md).
- **djay Pro is installed,** with its library at `~/Music/djay/djay Media Library.djayMediaLibrary/` (spec/sources.md). Never open the live database; copy it first.
- **Test data:** `DJ notes.segue.json` here is Nick's real starter library: 32 songs, 14 transitions, 7 ideas, from his four DJ notes. It's gitignored and personal; don't publish it.

## M0 (done 2026-11-16)

docs/milestones.md, M0: scaffold, StarhopCore, StarhopStore and the importer, the first screens, the enriched seed, and internal TestFlight. What's left is Nick's: his device checks and the Mac gate (docs/status.md).

Working tools from M0:
- `Tools/shots/shoot.sh`: screenshots per route and device, behind a shared lock (`build/shots.lock`). Usage is in its header.
- `Tools/uitests/run.sh phone|ipad`: the UI tests and accessibility audits (UITests/README.md). The iPad must be in landscape.
- `Tools/release/`: version, archive, upload and App Store Connect checks (its README).
- `Tools/strings/check.py`: every string listed in approved.txt (or a DRAFT), no dashes.

### Signing

The App ID and the app record exist (2026-11-15, Apple ID 6835251078), registered by the build session at Nick's go.
- Day to day, build simulators with `CODE_SIGNING_ALLOWED=NO` and the Mac with `CODE_SIGN_IDENTITY=-` (sign to run locally).
- Only the release scripts archive, and only they pass `-allowProvisioningUpdates`.
- `Tools/release/asc.py check` looks the app up by bundle ID (read-only); no record means stop and tell Nick.
- Never pass `--all-users` to the release scripts unless Nick asks. His App Store Connect team has people who aren't Starhop testers.

## Reporting back

End each session with a short note in `docs/status.md` (newest at the top) and the same in chat:
1. First lines: what only Nick can do or decide.
2. What runs now, and the commit hash.
3. Exact test counts per package.
4. What only a device or a person can check.

Keep it plain: names and facts, a recommendation rather than a survey.

## The web prototype

- **Run it:** `cd web && npm install && npm run dev`, then open `http://127.0.0.1:5190/segue/?seed` in a fresh browser profile. That loads Nick's notes, using the gitignored `web/src/dev-seed.json`, regenerated with `node tools/make-seed.mjs`.
- **Tests:** `npm test` (46 cases).
- **Deploy:** `tools/deploy.sh "message"`. It runs the type-check, tests and build, rsyncs dist into the christoforakis-site repo's `segue/` folder, keeps its `config.json`, and pushes main; Cloudflare Pages then publishes it in about 30 seconds. Only deploy fixes Nick asks for.
- **Apple Music on the web.** It uses a developer token minted from the temporary key, locked to christoforakis.com and valid until about 2027-05-14. It lives in the site repo's `segue/config.json`, written from the gitignored `web/deploy.config.json`. When Nick revokes the temporary key, the web's Apple Music stops until he makes a permanent one.

## Open items

**Nick:**
1. Turn on Push Notifications for the App ID before M2.
2. Domains and handles if he wants them: starhopapp.com, getstarhop.com, @starhopapp. Claude buys nothing.
3. About ten DJs for external TestFlight.
4. Before 1.1: whether the opt-in community BPM/key base is worth changing the privacy label to "Data Linked to You".

Settled 2026-11-15 (docs/decisions.md): the App ID and app record, the subtitle, the student offer. Settled 2026-11-16: testers, the departures from the spec, the importer rules, the copy pass, the Network view in M1, one-line artists, the model routing and the art director.

**Agents, before App Store submission:**
Done 2026-11-28 (branch m3-presubmit; findings in docs/research/2026-11-28-presubmission.md):
1. Calibrate djay's key mapping: checked against every offline source; stays provisional until a person reads djay's display for about ten indexes.
2. Read Algoriddim's EULA: read; reading the user's own library copy, with consent, conflicts with nothing.
3. GetSongBPM: left out of 1.0 (nothing uses it).
4. Apple Music playlist creation on Mac: the macOS 27.2 SDK marks it unavailable; the Mac hides the action. The web API route is a 1.1 spike.
5. rekordbox XML histories: the format has none and nothing says the export carries them; one real export would tell.
6. The enriched-seed exception: gone since 789b250; `importData` no longer takes a file name.
