# Starhop handoff

Read this first. It's written so a fresh session can start building without asking anything.

## What Starhop is

A DJ transition map and set planner for iPhone, iPad and Mac. Save the transitions you know work, see where they lead, check whether two songs will work, build sets and chains, and take them to djay, rekordbox or Serato. It's a planning companion, not a DJ app, and never mixes audio. It's paid: a free tier, then Starhop Pro ($4.99 a month, $29.99 a year with a 14-day trial, $79.99 lifetime).

Owner: Nick (Nicholas Christoforakis), a college sophomore who DJs house, pop and German party rap in djay Pro. He doesn't write code. His time goes to device testing, sign-ins, App Store Connect and decisions. Plan accordingly, and never hand him code to write.

## Status on 2026-11-15

- **Planning is done.** Everything below is decided, except the open items at the end.
- **No native code yet.** The first build session creates it.
- **The web prototype** (`web/`) works and is live at https://christoforakis.com/segue (still named Segue there). It is the reference for logic and feel; port its tested logic rather than re-deriving it. Nick is testing it now and may send fixes.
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
- Nick does every sign-in and every App Store Connect and developer-portal action himself: the App ID and capabilities, the iCloud container, the app record, subscription products, metadata and submissions. Never type his passwords, keys or payment details.
- Claude may archive and upload **internal** TestFlight builds of Starhop ("I allow you to upload internal TestFlight builds for this app", 2026-11-15). External TestFlight, App Review and anything public need his yes first.
- Claude buys nothing: domains, handles, memberships and trademark filings are his.
- Never put a tester's email address in the repo, a commit message, a brief or chat.

**Words**
- Every word a user sees goes in `Localizable.xcstrings`, marked DRAFT until Nick approves it.
- Copy follows Nick's writing style (the `my-writing-style` skill): no em or en dashes, short, contractions, point first. Use the plain register: names and facts, no explaining voice on the screen.
- For a copy pass, show every string in one table (current, proposed or CUT, and why), then wait for his approval before editing.

**Quality**
- The bar is Nick's: "really high quality, not look like slop", "magical and beautiful and ultra-functional".
- Use Fable 5.2 as an advisor for planning or design concerns (Agent with `model: "fable"`); Nick asked for this.
- Test the step that matters, on the real thing, and report exact results: which suites ran, how many cases, what didn't run. Say what only a device or a person can check. Don't oversell.

**This Mac is shared with Lagoon Air's agents**
- At most two Starhop simulators booted. The machine-wide cap is four (two with the lid closed); if four are already booted, wait.
- They don't exist yet. Create each once, on the iOS 26 runtime: `starhop-phone` (iPhone 17 Pro, or the nearest installed type) and `starhop-ipad` (iPad Pro 11-inch). Then reuse them; no create-and-delete, because Nick cares about SSD wear.
- Lagoon Air's foreman shuts down any booted simulator not named for one of its lanes unless a running process names its UDID. So always build and run with `-destination id=<UDID>`, and shut them down when done.
- Never touch Lagoon Air's, Meds' or Filuma's simulators, worktrees or the `/Users/nichris/Desktop/Lagoon Air` folder (read it, never edit it).
- Stop only processes you started, by PID. Never `pkill -f`.
- There's no `timeout` binary: wrap xcrun calls in `perl -e 'alarm 60; exec @ARGV' <cmd>`.
- Don't keep work in `/private/tmp`; macOS deletes files there after about three days.
- System settings are Nick's to change. Tell him; don't touch them.

## Environment

- macOS with Xcode 27.2, XcodeGen 2.46, Node 26 (for `web/`) and Google Chrome (for web screenshots via `web/tools/shoot.mjs`).
- **Account:** team ID 8G2SF9YU87 (Nick's individual membership).
- **Identifiers:**
  - bundle ID `com.christoforakis.starhop`
  - iCloud container `iCloud.com.christoforakis.starhop`
  - App Store name "Starhop: DJ Transition Map"
- **The App Store Connect key** has the App Manager role. Exports sign through the Apple Account Xcode is signed in to, as in Lagoon Air (docs/release.md).
- **djay Pro is installed,** with its library at `~/Music/djay/djay Media Library.djayMediaLibrary/` (spec/sources.md). Never open the live database; copy it first.
- **Test data:** `DJ notes.segue.json` here is Nick's real starter library: 32 songs, 14 transitions, 7 ideas, from his four DJ notes. It's gitignored and personal; don't publish it.

## Your first job: M0

Follow docs/milestones.md, M0.
1. Scaffold, and port StarhopCore with the web's tests.
2. Build StarhopStore and the backup importer.
3. Build the first screens.
4. Enrich the seed with web-analyzer estimates.
5. Upload to internal TestFlight.

### Signing before the App ID exists

Until Nick confirms both steps below:
- never pass `-allowProvisioningUpdates`, and never archive. A signed build with automatic provisioning would register the App ID itself.
- build simulators with `CODE_SIGNING_ALLOWED=NO`, and the Mac with `CODE_SIGN_IDENTITY=-` (sign to run locally).

Once the release scripts are adapted, `Tools/release/asc.py` gets a read-only `check` command that looks the app up by bundle ID; no record means stop and tell Nick.

**If the App ID and app record don't exist yet,** do everything except the upload. Build and run on simulators and on this Mac, and tell Nick the upload is waiting on his two steps:
1. Register the App ID `com.christoforakis.starhop` with iCloud (container `iCloud.com.christoforakis.starhop`), MusicKit and ShazamKit.
2. Create the app record "Starhop: DJ Transition Map" for iOS and macOS with that bundle ID.

**Don't register the bundle ID yourself;** Nick said he'd do it once the name was settled.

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
1. The App ID and app record (above).
2. Pick the subtitle: "Plan sets from mixes that work" or "Song-to-song mix planner".
3. The student offer: the recommended "two weeks free, then $14.99 for the first year", or a one-month trial for everyone.
4. Domains and handles if he wants them: starhopapp.com, getstarhop.com, @starhopapp. Claude buys nothing.
5. About ten DJs for external TestFlight.
6. Before 1.1: whether the opt-in community BPM/key base is worth changing the privacy label to "Data Linked to You".

**Agents, before App Store submission:**
1. Calibrate djay's key mapping.
2. Read Algoriddim's EULA.
3. Email GetSongBPM, or leave it out.
4. Spike Apple Music playlist creation on Mac.
5. Check whether rekordbox XML exports include histories.
