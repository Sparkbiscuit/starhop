# Decisions

Newest last. Nick's own words in quotes where they set the rule. If a spec disagrees with a decision here, this file wins until it's updated.

## 2026-11-15

- **The web prototype first.** Nick asked for a "clone" of mixtree.studio that's better and more functional. Built as Segue, a React web app, live at christoforakis.com/segue. Its logic and design are the reference for the native app.
- **Web test songs** (Nick): Say My Name is ODESZA, I Follow Rivers is the Magician remix, 3am is Łaszewo, Batman is the 1966 theme, January is Disclosure. Lucky Chops' "Danza 2016" isn't on Apple Music, so Danza 2014 is used and flagged.
- **Native app.** Paid, for iPhone, iPad and Mac, with iCloud sync, onboarding, then a subscription. Spotify and SoundCloud were wanted, and so was Mac local-file import like djay Pro.
- **No mixing.** "We're not trying to make a DJ app... this is a companion to any other DJ app." No decks, beatmatching, crossfades or audio export.
- **A smarter mix check.** "Some kind of algorithm that decides if two songs are mixable past just their Camelot number." Spec: spec/mix-check.md.
- **BPM and key are non-negotiable on every song.** "No matter how one gets their music... it needs to be incredibly good." Spec: spec/bpm-key.md. The honest ceiling (key is about 70-85% exact even for DJ software) was reported to Nick with the plan.
- **Name: Starhop.** "Starhop is literally stellar." App Store name "Starhop: DJ Transition Map", bundle ID `com.christoforakis.starhop`. Final clearance is in research/naming-final.md. Plain "Segue" was out (an existing app, and the SEGUE EDITOR trademark).
- **Prices:**

  | Plan | Price |
  |---|---|
  | Monthly | $7.99 from Dec 5, 2026 ($4.99 before; see 2026-12-03, Monthly to $7.99) |
  | Yearly | $29.99, with a 14-day free trial |
  | Lifetime | $79.99 |

  The 6-month plan was dropped on both advisors' advice; Nick: "Absolutely".
- **Free tier:** one set (or chain) and 20 transitions. "Enough to experiment with, not enough to actually use for free." Everything Apple Music stays free regardless (App Review 4.5.2).
- **Family Sharing: on.** Apple says this can't be undone.
- **Booth mode is Pro.** Shazam capture and booth mode: "so fantastic".
- **Student offer:** Nick asked to weigh "1 month free plus 50% off the first year"; the outcome is in spec/monetization.md.
- **Agreements:** the Paid Apps Agreement, tax and banking are done, and Nick is enrolled in the Small Business Program.
- **TestFlight:** "I allow you to upload internal TestFlight builds for this app." External testing still needs his yes.
- **Nick's by-hand steps,** once the name is settled: create the App Store Connect app record and the App ID with the real name (iCloud, MusicKit, ShazamKit). Then the native work can sign builds.
- **Spotify and SoundCloud.** No sign-in for Spotify, because of the five-user cap for individual developers; playlists come in as CSV exports. SoundCloud gets links only until SoundCloud confirms that storing metadata is fine.
- **Previews.** One preview at a time is fine. Preview BPM/key estimates are the last-resort fallback: free, switchable, never cached.
- **Stack** (recommended, accepted by the plan):
  - SwiftUI multiplatform, minimum OS 26
  - GRDB and CKSyncEngine
  - XcodeGen
  - Lagoon Air's release scripts adapted
- **Planning only.** "We're still just planning, so don't necessarily build anything yet." This package is the handoff; a new session starts the build from HANDOFF.md.

## 2026-11-15, build start

- **Build.** "Go nuts. Let's get this thing built." The first build session started M0.
- **Claude did the account setup.** Nick asked the build session to do the App Store Connect steps, then confirmed the specifics: "Yes, do all three." Done the same day and checked after a reload:
  - iCloud container `iCloud.com.christoforakis.starhop` (description "Starhop")
  - App ID `com.christoforakis.starhop` (description "Starhop", explicit): iCloud with CloudKit and that container, MusicKit, ShazamKit. In-App Purchase is on by default
  - App Store Connect record "Starhop: DJ Transition Map" for iOS and macOS, English (U.S.), SKU `starhop`, Full Access, Apple ID 6835251078
  - Primary category Music
- **Subtitle:** "Plan sets from mixes that work". Nick: "Your call, and you can feel free to write a different one if it'd work better." It says the payoff, and the keyword field can carry the search terms (harmonic, Camelot, BPM, key, set planner). Saved in App Information.
- **Subtitle, 2026-11-29:** "Know what to play next" replaces it. The rebuilt strategy (docs/marketing/archive/strategy-2026-11-29.md) found DJs don't say "proven" or "mixes that work"; what to play next is the pain they write about most. Nick: "Sure, app store subtitle can change". Keywords: "set" in for "tap" (iOS) and "cue" (macOS), so "dj set planner" still matches.
- **Student offer:** two weeks free, then $14.99 for the first year, then $29.99 (Nick picked the recommended option). Everyone else keeps the 14-day trial.
- **Push Notifications** isn't on the App ID yet. CKSyncEngine needs it in M2; turn it on then.

## 2026-11-16, M0 review

- **The ten changes from the spec stay.** The design gates made them against the shots, and Nick kept all of them: "Whatever you'd like, go for it." docs/design/m0-screens.md now describes them:
  - While the Map shows, the whole window is night, sidebar and inspector too. Library and Song still follow the system.
  - The iPad map's step gap is 64pt, not 80, so all four cards fit.
  - Fit never zooms out past 0.8, so text stays readable; a busy song's outer cards run off the edge.
  - "N more" sits in its own lane under its row.
  - The artwork wash is 24% on iPad and Mac (18% on iPhone), with its brightness capped so a white cover doesn't grey the night.
  - Dropping a file dims the window to the night at 70%, with the arrow and words on a small panel.
  - The iPhone import sheet fits its content instead of the `.medium` detent.
  - The iPad Library table caps Title at 400pt (scaled) and gives Energy the rest.
  - Far jumps and Reduce Motion share one crossfade (old tree out, new one in); a far jump first dims the old map so the tap shows at once.
  - The iPad and Mac focus card shows the artists on up to two lines.
- **Importer rules kept,** under the same answer: re-importing a backup fills gaps on songs already in the library and never overwrites them; re-importing a set ignores the file's version number; values in a file named `.enriched.` count as preview estimates (M0 only, removed before external TestFlight).
- **Testers.** Nick added himself to the Internal TestFlight group by hand.
- **Copy.** Nick approved the whole M0 copy pass ("I approve all"), except that Length keeps its Apple Music credit when that's provable: "if we can reasonably identify Apple Music as the source then we shouldn't just remove it." The web only ever got lengths from Apple's catalog, so the importer records that as the length's source. Later the same day he approved the two strings the Mac gate added, "2 of 32 songs" while a search is on and "Length unknown" for VoiceOver: "Yeah I approve both strings." Every string in the catalog is now approved.
- **The Network view moves into M1,** as a Tree/Network switch on the Map. Nick: "I liked that view." Planning had parked it as Later. The Wheel view stays Later.
- **M1 is reordered** so every build adds something to touch: editing and sets, Apple Music, the Network view, djay, more imports, BPM/key, mix check, paths, Booth, exports. Nick: "Yes, both are good."

## 2026-11-16, evening

- **The freeze is fixed on a device.** Nick, on build 65: "wayside works in both scenarios, so the bug is luckily fixed."
- **Artists on one line.** Nick kept the iPad focus card's one-line artists, which replace the two-line departure above: "I like the one line look. It's cleaner. It feels a lot nicer and more intentional than the multi-line thing, which is what we should strive for in our designs: beautiful, magical, intentional, functional." The Mac card follows next session. Those four words are now the design bar.
- **Models** (Nick: "use sonnet 5.5 xhigh for average/low-priority coding subagents, and haiku 5.5 max for low-priority/rote review subagents ... Opus subagents can be used for important code, as well as creative decisions ... The Fable advisor calls should probably only happen for eagle-eye/mid-long horizon planning, really tough plan/code decisions, and once right before each major testflight build gets cut"). HANDOFF.md, Models and review, has the routing. Two refinements, which Nick invited ("challenge me on any of that"): Haiku reviews only against a checklist, never judges code or shots; and workflows stay small.
- **An art director, from M1.** Nick suggested one like Lagoon Air's. It starts with M1, when most new screens land: a standing Opus 5.5 session that owns the design bar, gates every visual change and walks the app before each TestFlight cut. It takes over the per-change design gates Fable ran during M0, so Fable is left for the last look before a cut.

## 2026-11-16, night: M1 step 1

Nick: "Let's resume, and see what we can do in a 12-hour sprint ... By 11am tomorrow, we'll have done a ton of good work and cut a new testflight build. I anticipate we will start m1 somewhere in there. Do what you want and must."

- **The art director started tonight,** not at M1's first screen, since M1 step 1 starts tonight. Its role file is docs/design/art-director.md, its bar docs/design/art-bar.md, its backlog docs/design/art-gaps.md, and tonight's look docs/design/m1-screens.md.
- **Art director's calls; Nick may overrule** (m1-screens.md, Calls):
  1. A transition on a Song page opens the transition, to rate and edit it. The other song is now the row's art (preview), the transition's header and the row's context menu.
  2. The map always shows four steps, with no Steps control. Steps 3 and 4 show each card's single best next card, the rest behind "N more"; cards fade with distance and the map's edges fade into the night.
  3. iPhone has three tabs: Map, Library, Sets. Ideas is a row at the top of the Library.
  4. On iPad and Mac, Sets is one sidebar row; each set in the sidebar is Follow.
  5. Edits save as you go, no Save button. Deleting with a button asks once.
  6. Rating an idea makes it Tested.
  7. The flow chart is a shape, not a spreadsheet: energy as a gold area, BPM as a dashed grey line, keys along the bottom, no axis numbers.
  8. The focus card's new buttons aren't gold; on the map gold means proven, playing and the path.
- **Lead's calls for tonight's build** (Fable's plan, docs/plans/m1-step1.md, weighed against the look): lines you can tap and the focus card's action row wait for the next build, because both change hit-testing or card heights next to the Show on Map freeze fix. Add Next is reachable tonight from the Song page, the empty side's slot and the context menus. No Network view tonight; it's M1 step 3 and follows once this build is on Nick's phone.
- **More art director's calls; Nick may overrule:**
  - The four-step map's new layout: each step placed on its own, children centred on their parent, groups pushed apart so lines never cross. Step 1 sits where it did at two steps. Busy maps read cleaner than M0's.
  - The Network view (docs/design/m1-network.md): songs are key-coloured stars, not album covers (covers stay in the tree, where they play in one tap); stars get a soft, static halo; a tap on a star goes straight to it in the tree on iPhone and iPad, while on the Mac a click selects and a double click or Return goes; the iPhone switch shows the view you'd switch to, like Maps' 2D and 3D; stars never move (no live simulation, no dragging).
- **Fit keeps the edge fade clear** (the map gate): 48pt on iPad and the Mac, 32pt on iPhone, so nothing you can tap sits in the fade.

## 2026-11-17, morning

- **Every new string is approved.** Nick, on build 143: "I approve all the new strings." That's the 104 in docs/copy/m1-step1-copy.md and the 9 for the djay row.
- **New strings no longer wait for approval.** Nick: "In fact, in the future, you needn't even ask for approval on that." New words go straight into Tools/strings/approved.txt, still in his style and with no dashes, and the status note lists them. A copy pass that rewords existing strings still goes to him first.
- **Sessions may test on the Mac with full control when the screen is on.** Nick: "If you need to do any testing on the Mac, the screen is on now. And you can take screenshots or try DJ and just generally take control of my computer if you need."


## 2026-11-17, evening: Nick's notes on build 143

Nick played with 143 on iPhone and Mac and wrote a long list (docs/plans/sprint-2026-11-17.md maps every point). "Magic, gorgeousity, beauty, intentionality, but also remember functionality."

- **Jotting comes first.** "I started this project with the aim of replacing my tons of notes app notes." Jot a Transition is the + (Notes' compose glyph) in every toolbar, ⌘N, and a Home Screen quick action. Typing his notes shorthand ("Ritual > Saving Up") fills both songs.
- **The app is dark,** everywhere. Nick: "I actually prefer having the app by default dark." One appearance, the Star Map's night.
- **Network is Star Map, and the Map place opens on it.** "Map for me implies the network view." The tree is a song's close-up: select a star, then fly in (nameplate, double tap, Return), and fly out with the star button. The iPad and Mac Tree | Network segmented control is gone; the star button is on every device ("that's a cooler touch than the tree network text slider").
- **The Wheel** is a Star Map arrangement beside Constellations, the default the first time: songs where they'd sit on the Camelot wheel, coloured by key ("we would get to display the chromatic wheel, but at the same time add our own artistic touch").
- **Nebulae, not a diagram.** Nick, mid-sprint: "rather than overlay the appearance of the camelot wheel, why not stylize it as vague colored nebulae?" The Wheel's cells become soft nebulae in each key's colour; the codes stay faint at the rim.
- **Import is an action, not a place.** Add's menu holds Jot a Transition, Paste Notes, Add from Apple Music and a Starhop backup (and djay on the Mac). The Import sidebar row is gone, and the sidebar lists sets like Music's playlists.
- **Segue backups** aren't offered in release builds. "It's not going to be a released thing, so we can just remove that."
- **Apple Music:** search the catalog from the Library and from Jot, and bring in library playlists (optionally as a set). The iTunes Search API stands in when MusicKit isn't allowed.
- **Energy:** set it yourself on the Song page (Key, BPM and Energy are menus; Use the Estimate clears it). Energy v2 reads the loudest stretch, low end, brightness and felt tempo: Friends Now goes from 8 to 5 and Spring from 8 to 10, as Nick heard them.
- **Find a Path:** any two songs, a little random each time, with Songs Between set or Any. "Don't overweight that." It ships as a sheet with Save as Chain, Jot the Links and Show in the Sky.
- **No toasts** (art-bar rule 13): saves confirm inside their sheet.
- **A standing art director session** Nick can talk to directly, in his session list. Building stays in one lead loop with parallel builders on separable pieces (the article Nick shared: split by context, not by problem type).

## 2026-11-18, night

- **Approvals are for the consequential only.** Nick: "I don't need to approve wordings etc. There's very little that I need to approve really, only the very consequential stuff and the things that truly need a human eye. But typically I can just look at a TestFlight build and give comments if anything is wrong. Don't let asking me for approval slow you down, especially not for something as trivial as words." This replaces 2026-11-16's rule that a copy pass rewording existing strings goes to him first. What stays his: external TestFlight, App Review and anything public, purchases, his sign-ins and portal steps.
- **Usability pass 1's names are settled:** Keys, Links and One Song for the map's three views; Show in Star Map; Add Songs as a place.

## 2026-11-18, morning: no external TestFlight yet; sync and the analyzer next, and more native features before M3

Nick, after build 395 ("The app makes significantly more sense"; the 240-song playlist filled in): hold the first external TestFlight (M1 step 11). Switch on sync and the analysis (M2) first, and add more native features before M3, among them Live Activities, ShazamKit, widgets and Control Center ("and more that I haven't thought of yet"). The 1pm build takes what fits: a Booth Live Activity and quick-action Home Screen widgets, designed by the art director. ShazamKit needs its App Service turned on for the App ID in the portal, and widgets with library data need an App Group: both next sprint.

## 2026-11-28, night: before the submission (track H, branch m3-presubmit)

Engineering calls, the lead's brief and docs/research/2026-11-28-presubmission.md; Nick may overrule any.

- **The enriched-seed exception is gone.** It came out on 2026-11-18 (789b250): a file's name changes nothing about what the importer reads, and every web bundle's analysis imports as a version 1 preview estimate. Tonight `importData` stopped taking a name at all, and the test writes files under several names (`.enriched.` included) and compares the libraries.
- **GetSongBPM is left out of 1.0.** Nothing calls it; its value source stays on the ladder so a stored value would read. No email went to them.
- **Algoriddim's EULA was read.** Reading a copy of the user's own djay library, with their consent, conflicts with nothing in it. The Import from djay naming and its non-affiliation line stay.
- **The djay key table stays provisional.** It fits Starhop's own key estimates for 75 songs (47 exactly) better than any of 479 tables of its shape; only djay's screen can settle a major against its relative minor. A person reads about ten indexes there before it's called calibrated.
- **The Mac doesn't offer Apple Music playlists.** The macOS 27.2 SDK marks `MusicLibrary.createPlaylist`, `add` and `edit` unavailable; the Share menu leaves the action out, which it already did. The web API route is a 1.1 spike.
- **About Starhop is on every device:** the Library's More menu (iPhone, iPad), the sidebar's foot (iPad), the app menu's About panel and a Settings tab (Mac). Version and build, Support, Privacy Policy and Terms of Use (christoforakis.com/starhop), the non-affiliation line for djay, rekordbox, Shazam and Apple Music, and acknowledgements: GRDB.swift's MIT notice and the 294 Creative Commons songs the key model learned from, each credited as CC BY asks (generated from the training data by `Tools/analysis-train/credits.py`).
- **The rating prompt** (`requestReview`) comes after something worked: a Booth night ended with at least three transitions played, or a transition saved while the library holds ten or more. Never in a first session (two sessions, and a day since the first open), never with onboarding or a purchase screen up (`holdsReviewPrompt`), and once for each marketing version. It waits two and a half seconds and drops a moment that goes stale after two minutes. Debug builds never ask unless launched with `-StarhopReviewPrompt on|seeded`.
- **A pasted list's first line that reads as a song is a song.** A list marker, or "Title - Artist" in a note with no chains, keeps its first line; a plain first line above a list is still its title.

## 2026-12-01, night: the new lead's audit of the docs

- **Usage isn't a constraint this sprint** (Nick, starting the new lead). The Nov 16 model routing above (Sonnet and Haiku subagents, Fable only before cuts) was a usage rule, and its pointer to "HANDOFF.md, Models and review" is stale. For this sprint: rote code to Codex, and Claude subagents on the model that fits the job, Opus or Fable for reviews and taste. A Fable fresh-context review still runs on the delta before each store cut.
- **One `--store` build per release candidate.** A store build lands in Internal TestFlight too, so the interim internal-only uploads are dropped (HANDOFF.md, step 2).
- **share-card goes straight into main** once verified; release-1.0.1 is its ancestor, so there's one branch to gate and shoot from.
- **Uploads run from a detached `build/release-wt`,** so main stays open for commits and merges during an upload.

## 2026-12-01, late evening: the art director's calls on 1.0.1's store page (Nick may overrule)

- **No Mac App Preview for 1.0.1.** The iPhone and iPad previews carry the store; the Mac listing keeps screenshots only.
- **The share card stays out of the store screenshots and the App Previews** for 1.0.1. It ships in the app and in What's New.
- **App Previews:** both pass the art director's gate (iPhone and iPad, 29.5 s, storyboard v3, music v3) and wait for Nick's yes before they go to docs/marketing/store/video/ and App Store Connect.

## 2026-12-01, late night: Nick's yeses for 1.0.1 and 1.1

Nick: "Yeah, you have my okay on all of that. Go for it."
- **1.0.1 releases automatically** on approval.
- **The store frames** for 1.0.1 (iPhone 6.9 and 6.3, iPad 13; the Mac's wait for its 1.0.1 version), Frame B and the social still and cover.
- **Share links' site files:** the apple-app-site-association file at christoforakis.com's root (live, christoforakis-site a64bab9), the share page under /starhop/s, one sentence on the privacy page, and the STUDENT code on the site.
- **The sample sky's Pro call:** Booth and Find a Path work on the sample for everyone; the person's own library keeps the plans.
- **The friend gift:** `DJFRIEND`, two weeks of Pro Monthly free (monetization.md).
- **1.1 ships within three days** ("we're shipping 1.1 within the next three days"): docs/plans/1.1.md.

## 2026-12-02, evening: the three calls Nick handed to the lead

Nick: "Your call on all 3", then, on the nomination: "submit with the Mac, please."
- **N8 stays.** Names and artists in lists take one line and end in "…" (nick-ledger.md N8). For 1.1, the four whole-names screens (Paste Notes and Read Screenshots review, the Song page's rows and Try Next, the transition header, Jot) go back to one line. They keep the one row order, Jot's relation line and the idea row fix. Cards and the Star Map keep whole names: they aren't rows. Why: it's Nick's own rule, written from his own note, and a wrapped list row is the first thing he'd stop on.
- **The creator-year codes: yes.** An offer "Creator year" on Pro Yearly, free for a year, for new and expired subscribers, with one-time codes for creators, press and testers. The codes live outside the repo. Why: no cash cost, nobody pays yet, and a creator with the whole app makes better videos than one on Free.
- **The 1.1 featuring nomination is submitted** (App Enhancements, Dec 26 to Jan 9, iPhone, iPad and Mac), from docs/marketing/app-store/featuring-1.1.json via `asc.py nomination`. The press kit link was left out because the page isn't live yet.
- **The press kit is live** at christoforakis.com/starhop/press/ (Nick's yes, given to the lead directly), and the nomination carries its link. **List the Mac everywhere now** (Nick: "report it as being on mac already, so we don't have to adjust later. There's no users currently"), though the Mac's 1.0 is still in App Review: the press kit, marketing's posts and slides, the landing page.

## 2026-12-03, night: 1.1 submitted

- **1.1 is in App Review,** released automatically on approval (Nick: "submit it all under 1.1"). The version with build 1709 and the three custom pages in one submission; Monthly, Yearly, Lifetime and the retention message (their version 2s) in a second beside it.
- **Submitted with one audit finding left for 1.2.** The full iPad suite failed ListenTests.testDenied on the audit's reading of Jot's "Recently Added" header. The header grows at every size; under it, at AX5 on a sideways iPad the results list gets no room. 1.0 has the same layout, so it isn't a 1.1 regression, and a fix needs a new build and the art director's gate. Why not hold 1.1 for it: it takes AX5, a sideways iPad and Jot together, and launch week starts Dec 7. It's the first 1.2 item (plans/1.1.md).
- **Jot's fix ships as 1.1.1, a fast follow, and the Larger Text label waits for it** (the lead, later that night). The art director's frames showed the iPhone worse: at AX5 with the keyboard up, typing in Into hides the line you're typing in. The rule is in art-gaps.md. VoiceOver and Voice Control still publish once 1.1 is live; Larger Text, which can't be unpublished, waits until Jot works at large text.

## 2026-12-03, afternoon: Monthly to $7.99

- **Monthly is $7.99 from Dec 5; Yearly stays $29.99 and Lifetime $79.99.** It came from marketing's onboarding and pricing audit, and the lead agreed. Yearly then comes to about 69% off paying monthly, against 50% at $4.99, and the monthly median for apps like this is about $8. Nick: "Whatever you guys think on price, do it."
- **In App Store Connect:** US $7.99, Apple's equalized price in the other 174 territories, all from Dec 5. That's the earliest day App Store Connect takes for an approved subscription: on Dec 3 it wanted Dec 5 or later. Existing subscribers keep their price (`asc.py subscription-price`, `preserveCurrentPrice`); there were none.
- **DJFRIEND** becomes two weeks free, then $7.99 a month. The gift message in the app names no price.
- **The site's three lines** (home, terms, press kit) say $7.99 from Dec 3. Until Dec 5, the store charges less than the site says.
- **In the repo, 1.2's first branch:** `Starhop.storekit` (the local test config, which doesn't ship), the GiftOffer comment, and OnboardingTests' and PlansScreenTests' $4.99. The plans screen's "save 69%" for 1.2 assumes $7.99.

## 2026-12-03, afternoon: iOS 1.1 approved; Mac 1.0's review asked after

- **iOS 1.1 was approved and released about 12:30 EST** (READY_FOR_SALE), with the three custom product pages. The purchases' own versions (submission 9397f82a) are still waiting; the purchases were already live. VoiceOver and Voice Control go into App Accessibility once the public listing shows 1.1. Jot 1.1.1 is merged; Nick said to hold its store build and submission for now.
- **Mac 1.0 has been in review since at least Dec 1.** It was submitted Nov 29, 10:33 pm, in the same minute as iPhone 1.0, which went through. App Store Connect has no message on it. The "New" App Compliance items are China mainland's Security Assessment and AI-generated content declarations, both missing; they didn't hold either iPhone version. Apple's help page says reviews take longer for apps with little review history, documents to check, or sensitive features and entitlements; a first Mac app with the microphone and Apple Music fits that.
- **A status inquiry went to App Review** (Contact Us, App Review Status, email), on Nick's "file whatever status request ... submit it". It offers a demo video, documents or detail on any feature, and names launch week, Dec 7. The case ID is 103032584944; the answer comes by email to Nick's developer account. If Mac 1.0 is still in review on Dec 6, the next step is an expedited review request, timed to launch week.

## 2026-12-05: the site plan live; Mac 1.0 followed up; 1.1.1 to go once gated

Nick, in this chat: "Yes to all 3, provided 1.1.1 is a meaningful and marketable improvement."
- **The site** is live: the hero "Know what to play next.", the free mix checker at /starhop/mix/, ct=web on the three badges, ig/tt/yt/x and creator to the Beginners page, 9to5 and midd for press, "Made by", and /starhop/mix/ and /starhop/press/ in the sitemap. Every page answers 200, and every short link sends its token.
- **Mac 1.0:** a follow-up went to App Review through Contact Us. It quotes case 103032584944 and Apple's Dec 4 word that the status would change within 24 hours. It also names launch week and offers a demo video or detail. The new case ID is 103034594005. If there's no answer by Monday, Nick chooses between waiting and pulling.
- **1.1.1** is submitted once the AD passes the funnel branch, with the AD's store art (song page, sky, route). No keyword change and no App Preview.

## 2026-12-05, evening: Mac 1.0 is on the App Store

- **Mac 1.0 (build 1171) is READY_FOR_SALE,** released on approval, a week after it was submitted (Nov 29). Nick saw it first. Cases 103032584944 and 103034594005 need nothing more, and the expedite request isn't needed.
- **The Mac is a version behind iPhone and iPad** (1.0 against 1.1, with 1.1.1 coming). Bringing it level is a new Mac submission, on Nick's yes.
- **The Mac goes to review with iOS 1.1.1, as 1.1.1** (Nick: "Sure, let's send the Mac to review alongside iOS."). Mac 1.0 is iPhone 1.0's build 1171, so the Mac's What's New covers 1.1 and 1.1.1 (docs/marketing/app-store/whats-new-1.1.1-mac.txt), without the iPhone-only lines. Both 1.1.1 versions are made in App Store Connect; the Mac's carries its six 1.0 frames.
- **The Mac's six frames are the AD's Dec 1 set** (Starhop Semibold captions, the hop line). App Store Connect held the Nov 29 set, captioned in the serif dropped on Dec 1; checksums matched build/storeshots/out/mac. Replaced on the Mac 1.1.1 version with the ad-m3 worktree's set; no new Mac shoot (the AD).

## 2026-12-05, evening: 1.1.1 in App Review, iOS and Mac

- **iOS and Mac 1.1.1 (build 1824, main 1fff3d81) are Waiting for Review,** released automatically on approval (Nick: "Yes to all 3, provided 1.1.1 is a meaningful and marketable improvement", and "Sure, let's send the Mac to review alongside iOS."). Default verify passed on 1fff3d81.
- **iOS's page:** the AD's out-1.1.1 set (iPhone 6.3 and 6.9, ten each: song page, sky, route, Booth, one song, set, Jot, keys, paste, screenshots with Make a Set on), the new Header (the keys-wheel set) and Search Results (Will these two mix?) in place of 1.1's, both still in the Asset Library. The iPad set carries over from 1.1.
- **The Mac's page:** the AD's Dec 1 set, and What's New covering 1.1 and 1.1.1 (marketing checked each line against the macOS code). A share link was opened in the Mac app (a Debug build at 1fff3d81, a scratch library): the add sheet showed its songs and transitions.
- **Next, once 1.1.1 is live:** the Larger Text label on iPhone and iPad (asc.py accessibility), and the Mac's labels after its own walk.
- **Waiting on Nick: fix/1.1.2-review-prompt (f06e4d42, pushed, verify --quick passed).** The rating prompt took a moment from a save under the sample sky and couldn't see the Mac's Booth window (marketing's code read of 1fff3d81). It ships as a Dec 10 1.1.2 before the freeze only on Nick's yes; otherwise in January.

## 2026-12-09: 1.1.1 live on iOS and Mac; Larger Text published

- **iOS and Mac 1.1.1 went live on Dec 6, 16:18 UTC** (the public listing's release date), both approved in about a day. The lead noticed on Dec 9; marketing had been holding "out" posts for the word, and got it then.
- **Larger Text is published on iPhone and iPad** (`asc.py accessibility --declare largertext`), with 1.1.1's Jot fix live, as planned on Dec 3. The iPhone and iPad labels now read VoiceOver, Voice Control, Larger Text, Dark Interface, Differentiate Without Color, Sufficient Contrast and Reduced Motion. The Mac's label is still a draft and waits for its own walk.
- **Still open:** the Mac share link from Safari on a Mac with the store build (Nick's click), and fix/1.1.2-review-prompt (Nick's call: a Dec 10 1.1.2 or January).

## 2026-12-09, night: Nick's answers on the 1.2 plan

Nick, in this chat: "1. Yes 2. B 3. We can do tips and we can do a walkthrough if we need to. As long as we actually need to. 4. Yes 5. I'm signed in. Don't start building yet."
- **The date:** submit Jan 11, live Jan 19, work in branches through the freeze, a TestFlight build around Jan 4. Nothing is built until Nick says go.
- **Trying Pro:** (b). The paywall stays, and its sheet offers the sample as a visit (sample-visit.md). The team's extra free route isn't in.
- **N28 amended:** tips and a walkthrough when actually needed. Doors first.
- **"Made with Starhop"** on Share Tonight and Share My Sky: yes.

## 2026-12-09, late: 1.1.2 in App Review (the store listing fix); Apple Ads yes

Nick, in this chat: "Go ahead and do whatever you gotta do, and DEFINITELY fix whatever is wrong with our app store listings and getting such low downloads." Later: "I actually read the marketing director's reasoning on doing the campaign for 1.1.2 and I actually agree, so we can start it whenever appropriate."
- **Why downloads were low** (App Store Connect, Nov 8 to Dec 7): 1,256 search impressions, 3 search downloads. In search our card was the Search Results art, a dark landscape that read as a blank tile, and the first frames and the nebula icon read as a stargazing app (marketing and the AD, docs/marketing/1.2-input.md).
- **iOS and Mac 1.1.2 (build 1878, main d891c88a, default verify passed) are Waiting for Review,** released on approval. The app change is the rating-prompt fix. The listing:
  - the Search Results asset removed, and both App Previews (iPhone 6.9", iPad 13") removed, since they open on the sky; search now shows the first three portrait frames;
  - frames: iPhone song page, Booth ("Keep it open beside the decks"), route, then the sky; iPad with Booth second; the Mac led by Booth;
  - subtitle "Remember every mix that works" (was "Know what to play next", now frame 1's caption); keywords from App Store autocomplete; the description opens "For DJs:"; new promo text;
  - the Mac description now says "your ratings" (it still said "flame ratings") and spells out Command-N.
- **Apple Ads:** account made by Nick (Advanced, $100 promo credit, App Store Connect linked, business details and payment accepted). Marketing's spec (docs/marketing/apple-ads-1.1.2.md) goes in on the day 1.1.2 is live with the new card: two campaigns, $60 and $40, 14 days, US iPhone and iPad, a manual pause at $95. If there's no total budget, daily caps of $4.00 and $2.70.
- **Left for 1.2:** es-MX, new App Previews that open on Booth, and an icon variant test (the AD is drawing; Nick sees it first).
