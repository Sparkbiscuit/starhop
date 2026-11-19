# Status

Newest at the top.

## 2026-11-19, night: bug sweep from a cloud session (branch claude/ios-codebase-cleanup-99b8rb)

- **For Nick:** merge the branch into main when a Mac build is next made. Nothing here was built in Xcode: App and Widgets edits were checked by reading, by an independent compile review, and, where the logic allowed, by compiling a copy against stubs. The first Mac and iOS build of the branch is the real compile check.
- **What it is:** 30 commits, each a bug or a waste that two agents found and confirmed, most with a test that fails before the fix. No wording, layout or design changes.
  - **Data and sync:** a whole-file reading that lands as the app goes to the background goes again instead of counting as Not Saved; back on the library's own iCloud account, a pending account question clears instead of letting Keep drop the merge bases (lesson 49's regression); the next fetch clears "iCloud is full"; a send's saves land in one transaction (400 commits to 1).
  - **Crashes:** a CSV length of inf, 1e400 or a run of nines, a music file with an absurd duration, and Booth's spoken time on an odd cue no longer trap.
  - **Behaviour:** Now follows the link Up Next showed after Mixed In; Back routes a request with no route; a set slot restored by undo shows again; Jot's Swap drops the old played key; a regular window ignores what a compact one left pushed (Song menu, Jot), and widening goes back to Ideas or Add Songs; Try Next changes at 6am on clock-change days; the Star Map keeps a drop through a quick Keys/Links switch or a rotation, settles the clouds after a mid-switch library change, and draws one lit cloud, not two; export names and CSV fields handle a combining mark after "/" or a quote; a cancelled iTunes search stops waiting; a hung MusicKit catalog call times out to iTunes.
  - **Speed:** a Star Map drag at 2,000 songs (2.5ms a tick to under 1; a Reduce Motion drop 240ms to 3ms); a pinch on the tree redraws only its scale; the Library sorts once per change, not per keystroke; Paste Notes' search runs once per query; the hidden sky isn't restyled; the reading order isn't sorted twice.
  - **Debug safety:** -StarhopReset now fails closed off the simulator: it deletes only a scratch library (lesson 76).
  - **Tidying:** dead code and write-only state removed (four store observations, LibraryList, Booth state, a loudness helper, a counter); the Star Map's display link is released when the sky leaves.
- **Tests, run on Linux with Swift 6.4.2** (a mirror with small shims; App, Widgets and StarhopAnalysis can't build there):
  - StarhopCore 801/801 (792 before, 9 new).
  - StarhopStore 291/292 (284 before, 8 new). The one failure is the real-bookmark test, which needs Apple's bookmarks; CloudSyncEngine and SyncMappingTests' CloudKit cases didn't run.
  - StarhopSources 109/111 (110 before, 1 new). Both failures are Linux Foundation quirks (path standardising, libxml2 accepting truncated XML); AudioTagsTests (1 new) needs AVFoundation and didn't run.
  - Under heavy load two timing budgets tripped once each (MapFourStepTests, FullTrackRereadTests); both pass alone.
- **Independent review** of every App and Widgets hunk for compile errors and regressions: none found. Trade-offs it named, all intended: a MusicKit catalog call slower than 15s now starts the two-minute iTunes back-off; -StarhopReset does nothing on a physical device without -StarhopScratch YES (UI tests run on simulators, where it still resets); a glide that takes over a cloud dissolve snaps the clouds to rest at its end rather than fading them.
- **Only a Mac or a device can check:** the Xcode build itself; a Star Map pinch, drag and Keys/Links switch; set swipe-delete then Undo; Booth Back; a CSV with a bad length; the Try Next widget across the next clock change (March 2027).
- **Found, not fixed:** one verifier suspects a retain cycle that keeps the Star Map's NetworkModel alive after MapScreen goes (model to `onShowInTree` closure to MapScreen to its State); unconfirmed, worth a look in the memory graph. The mirror of the size-class fix (a regular window's Library selection outliving a switch to compact) was left for a separate change.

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
