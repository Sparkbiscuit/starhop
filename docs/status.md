# Status

Newest at the top.

## 2026-11-16: M0 built, on internal TestFlight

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
