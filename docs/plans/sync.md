# iCloud sync: the engine, and what's left

M2 step 1, first half (docs/milestones.md; tonight's sprint, item F). The engine is built and tested in StarhopStore. It isn't wired into the app: that needs the iCloud capability, push, Nick's devices and a two-device soak, all below.

## What only Nick can do, in order

**Done 2026-11-18, about 09:00 (the session, in the browser pane):** step 1, Push Notifications on for `com.christoforakis.starhop` (not Broadcast); step 2, the App ID's iCloud (CloudKit) lists `iCloud.com.christoforakis.starhop`, checked. Also for next sprint: the App Group `group.com.christoforakis.starhop` registered and assigned to both App IDs (the app and `com.christoforakis.starhop.widgets`), and ShazamKit was already on for the app's App ID. Each change invalidated the App IDs' provisioning profiles; the release scripts' automatic signing makes new ones.

**2026-11-18:** Nick handed the portal steps over ("go for it... just keep me informed afterwards"): a session does 1 and 2 (and 7 when it's time) in the built-in browser and tells him. Planned right after the 1pm build is VALID, not before, since a capability change regenerates the provisioning profiles. Steps 3 and 4 still need his hands.

1. **Turn on Push Notifications for the App ID** (developer portal, Identifiers, `com.christoforakis.starhop`). It's been open since 2026-11-15 (HANDOFF.md). CKSyncEngine hears about the other device's changes through silent pushes. A session can do it in the browser pane if Nick asks in chat (confirm the field first).
2. **Check the App ID's iCloud box** lists the container `iCloud.com.christoforakis.starhop` (registered 2026-11-15; just look).
3. **Register his iPhone for development.** Plug it into this Mac, trust the Mac, and turn on Developer Mode on the phone (Settings, Privacy & Security, Developer Mode, then restart). With automatic signing, Xcode registers the phone on the first Development build. The Mac registers itself the same way.
4. **Same iCloud account on both**, signed in, with iCloud on for apps (Settings, his name, iCloud).
5. **Say go for the wiring branch** (below). It adds the entitlements, so builds from then on need a provisioning profile: Development builds for the soak, and the release scripts handle TestFlight. Done 2026-11-18 (Nick asked for sync next); TestFlight builds carry the entitlements but keep sync off until the switch in What's wired flips.
6. **Run the soak** (below, about an hour spread over two days), and tell the session what he saw.
7. **Deploy the schema to Production** in the CloudKit Console (icloud.developer.apple.com, the container, Schema, Deploy Schema Changes) once the soak passes. Production is add-only from then on. TestFlight and App Store builds only ever talk to Production, so until this step, TestFlight builds can't sync. **Done 2026-11-29** by the lead, on Nick's go ("go ahead and enable sync"). The Development schema only knew the fields the soak had saved with a value, so it lacked the Alias record type and 15 fields (`bpmOverride`, `keyOverride`, `energyOverride`, `durationSource`, `fromKey`, `toKey`, `inAt`, `energyShape`, `targetMinutes`, `learnedMixCheckWeights` and others). Deploying it as it stood would have left Production unable to take those fields. Each was added by hand in Development with its type from the library's columns, then deployed; Production was read back field by field against the library: six types, 87 fields, names and types all matching.

Steps 1 to 4 take about ten minutes. Nothing here costs money.

## What's built

All of it is in `Packages/StarhopStore/Sources/StarhopStore/Sync/`, inside StarhopStore rather than a new package. Sync has to read and write rows below the repositories' "live only" filters, use the record types in Records.swift, and own a migration; inside the target those stay internal instead of being made public for another package. The app already links StarhopStore, and CloudKit is a system framework that needs no entitlement until a container is touched, so linking it changes nothing for the app today. Only `CloudSyncEngine.swift` imports CloudKit.

| File | What it does |
|---|---|
| `SyncSchema.swift` | The v4 migration: three local tables and the triggers that mark changes |
| `SyncRecordType.swift` | The six record types (Song, Transition, Set, Idea, Settings, Alias) and record names |
| `SyncFields.swift` | Rows to CloudKit fields and back, for every type |
| `SyncMerge.swift` | The merge rules, written out in its doc comment |
| `SyncRepairs.swift` | After a fetch: follow aliases, fold the same song under two IDs |
| `SyncStore.swift` | The database side: pending changes, the server's last copies, applying, conflicts, the purge, accounts |
| `SyncCoordinator.swift` | The engine's delegate logic, behind `SyncEngineDriver`, so a fake stands in for tests |
| `CloudSyncEngine.swift` | The real `CKSyncEngine`: translates its events, errors and records. Compiled, never run yet |

### The v4 migration

- **What it adds:** `syncPending` (one row per record with a change iCloud hasn't taken), `syncRecord` (the server's last copy of each record: change tag and field values), `syncState` (the engine's saved state, the account, a pause, a refetch owed), and 18 triggers, an insert, update and delete trigger on each of the six synced tables.
- **What it does to an existing library: nothing.** No library row changes, `updatedAt` included (a test opens a v3 library and compares every row). Nothing is marked pending until sync starts for an account, which then marks the whole library once.
- **Cost:** each insert, update or delete writes one small indexed row in the same transaction. A test times a 2,000-song import with and without it.
- **Older builds:** GRDB opens a database a newer build migrated and ignores migrations it doesn't know, so a TestFlight build without v4 still opens a library a Development build migrated. v4's triggers keep marking its edits, which is what we'd want.
- **Merging with other branches:** if another branch tonight also adds a migration called v4, one of them has to be renumbered. The migration tests list the IDs (`["v1", "v2", "v3", "v4"]` in StarhopStoreTests, LibraryEditorTests and LengthSourceTests).

### Change tracking

Local edits need nothing from the code that makes them. The triggers mark every insert, update and delete on the six tables, so `LibraryEditor`, both importers, the analyzer, the repositories and the debug seed are all covered, and anything added later is too. What comes from iCloud is written inside one transaction with `syncState.applyingRemote` set, so the triggers skip it and it never echoes back (a test counts iCloud's writes before and after). A merge whose result differs from iCloud's copy is marked by hand, so it goes up.

Every change gets a rising `seq`. A save clears only the change it carried, so an edit made while that save was in flight still goes up (tested by editing between building a batch and sending it).

### Record mapping

- **The mapping is the table:** every column of a synced table is a CloudKit field of the same name. INTEGER is an integer (dates are epoch milliseconds, booleans 0 or 1), REAL a double, TEXT a string (the JSON columns too), BLOB bytes. A test checks every type's fields against its columns, and another round-trips one of each type with every field set.
- **Add-only:** a column a later migration adds becomes a field with no mapping code. A field from a newer build is ignored coming in and never written going out, so the server keeps it. A field an older build's record lacks reads as the column's default. Only changed fields are sent (CloudKit's `changedKeys`), so an older build never wipes a newer field. Never rename a field or change its type; to change a meaning, add a field and raise `StarhopSchema.recordVersion` (every record carries `v`).
- **Enum cases a newer build adds** (the imports branch just added `playlistExport` and two length sources): the record is never dropped. The row keeps the raw value as it came, and the model reads it as a fallback: an unknown length source as none, technique as none, status as idea, a set kind as set, and inside the JSON fields an unknown BPM, key or energy source as `web` (tier 3, "origin unknown", so a preview estimate can't replace it; `ValueSource.reading`) and an unknown origin kind as manual. Merges and the merge base use this build's reading, so a value it can't represent never counts as changed and never goes back up: iCloud keeps the newer build's value, and once the app updates, the row reads right. A test plays a newer build's song and transition through an older one.
- **JSON fields go whole.** refs, cues, origin, the resolved values and set items are each one field. An older build that changes one member sends the whole JSON, without members a newer build added. So add new data as new columns, not as members of an existing JSON field, unless the field is always written whole by one source.
- **Record names:** a song's is its ID (`am:1440`), a transition's its ID (`tr:…`). Sets, ideas and aliases get a prefix (`set:`, `idea:`, `alias:`): an alias's old ID is also a song's ID, and one zone holds every type. An ID CloudKit can't take is escaped or hashed.
- **One custom zone,** `Starhop`, in the private database of `iCloud.com.christoforakis.starhop`.

### Merge rules

Written out in `SyncMerge.swift`'s doc comment; in short:

1. **Field by field against the base,** the server's copy as this device last saw it. A field only one side changed keeps that change, so a technique set on the phone and bars set on the Mac both survive. Only a field both changed, differently, is a conflict.
2. **A conflict goes to the newer record,** except: ratings take the higher; status never moves back; tags keep both sides' additions; notes keep the newer text and add the lines the older side wrote; BPM, key and energy take the better source on the ladder; a set's running order goes to the newer, and the older version is saved as "Name (conflict copy)".
3. **A delete against an edit: the later one wins,** a tie to the delete. A stale edit can't bring a record back; restoring it or adding it again afterwards does. Tombstones are purged after 30 days, here and in iCloud; that's the window.
4. **The same song from two devices:** under the same ID it merges as above, with a blank base, so whatever either knew is kept. Under two IDs (an `isrc:` song from djay on the Mac, the `am:` song from Apple Music on the phone), it's folded into the better ID with both sides' details, the way a re-key folds. Two catalog songs never fold: an album track and its single share an ISRC.
5. **Re-keys follow aliases:** anything still naming an old ID on the other device (an edit it made meanwhile) moves to the new one.

Two departures from docs/spec/data-model.md's merge list, both deliberate:
- **Field by field rather than whole records.** The data model's rule ("the record with the newer updatedAt wins") is the tie-breaker for fields both sides changed. Whole-record wins would undo the phone's edit whenever the Mac touched anything else on the same transition.
- **Notes conflicts keep the older side's new lines in the notes,** not in a notes history: there's no history yet, and text Nick can't see is lost to him. When a history arrives, move them there.

### The engine

- `SyncCoordinator` (an actor) makes every decision: hands pending changes to the engine, builds each record with only its changed fields, applies fetches, merges conflicts, and saves the engine's state in `syncState`.
- **Errors:** a conflict merges with the server's copy and sends again only if the merge differs from it (a batch's conflicts merge in one transaction). A missing zone is made again and everything goes up. A record iCloud lost goes up as new. A full iCloud stops sending (status `iCloudFull`) until `retry()` or the next fetch; nothing is lost, the changes wait in the database. Network trouble, rate limits and a busy zone are the engine's to retry. After every fetch, everything still pending is handed to the engine again, so a change the engine dropped never waits for a relaunch.
- **A fetch that fails to apply** (a database error; CKSyncEngine already counts it delivered): a refetch is recorded in the database, the engine's state stops being saved, and the engine starts again with no state, once per launch. Only a full fetch that applies cleanly clears it; until then every launch starts fresh. Tested with a trigger that makes the apply fail.
- **Accounts:** signing in uploads the library to that account. Signing out keeps the library and forgets only the change tags; the merge bases stay, so signing back in and sending everything again doesn't undo what the other device changed meanwhile (a stale rating, a deleted note line). A different account than the library last synced with pauses sync until the person chooses: keep the library and merge it into the new account, or remove it from the device and take the new account's (the old account's iCloud copy is untouched); either way the bases go, since the new account's records share no history with these. At launch the app checks the account itself (`confirmAccount`), so a library that never synced goes up even if the engine doesn't report a sign-in. If Starhop's data is deleted from iCloud in Settings, sync pauses and asks before uploading again; an encrypted-data reset uploads again on its own, as Apple advises.
- **The purge's race:** a purge's delete is unconditional, so it can delete a copy another device added again moments before. That device then sees the deletion of a live record it changed inside the 30-day window, and sends it up again as new.
- **Status** for the app's quiet row: `on`, `signedOut`, `paused(accountChanged or iCloudDataDeleted)`, `iCloudFull`.

### Tests

`swift test --package-path Packages/StarhopStore`: **205 tests in 29 suites pass** (145 before; 60 new in five suites). `swift test --package-path Packages/StarhopCore`: 674 in 86 (2 new, for enum cases from a newer build).
- **Sync: the v4 migration and change tracking** (8): the tables and triggers, a v3 library unchanged, the editor and both importers marked, `seq`, purge deletes, no marks while applying, the tracking cost.
- **Sync: record names and fields** (10, one of them run for each of the six types): names, escaping, every column a field, round trips, every field of every type through a real `CKRecord`, older and newer builds' records, system fields, CloudKit errors, only changed fields sent.
- **Sync: merge rules** (11): each rule above, and that merging is settled.
- **Sync: two devices** (26): a phone and a Mac on a fake iCloud that behaves as CloudKit does (change tags, conflicts, only sent fields written, a change feed, a full quota, a lost zone), through the coordinator and a fake engine. Jot and edit, different and same fields, an edit in flight, settings, delete against a stale edit, adding again and undo, deleting songs with their transitions and slots, the 30-day purge, the same song added on both, the djay and Apple Music song folded, album and single kept apart, a re-key followed, a set conflict copy, changes made before a relaunch, batches, a lost zone, a full iCloud, a lost record, an unreadable record, the engine's state, sign-out, both account-switch choices, and iCloud data deleted.
- **Sync: edge cases** (9), from independent reviews of the engine: signing out and back in while the other device edits, the purge's race, a fetch that fails to apply, a newer build's enum cases, an account confirmed at launch, a re-key followed with the other device's later corrections, a moved transition deleted later, two re-keys into each other, and switching back to the library's own account. All but the fetch, enum and launch cases were checked to fail with their fixes taken out.
- **Timing a fetched batch over a big library** (1, off unless `STARHOP_TIMING` is set): 400 songs applied over 10,000, and the fold's share.

The app builds for the iOS simulator with the engine in the package (`xcodebuild ... -destination 'generic/platform=iOS Simulator'`).

## Not verified

- **Nothing here has talked to CloudKit.** `CloudSyncEngine` compiles, and its record and error translation is tested with real `CKRecord`s and `CKError`s, but no engine has run: that needs the entitlements and a signed Development build. The fake follows CloudKit's documented behaviour; the soak is where we find where it doesn't.
- **CKSyncEngine's bookkeeping, from memory of Apple's docs and sample:** that it keeps a pending change the record provider returns nil for (so `CloudSyncEngine` removes it, as the sample does), whether it keeps a failed save pending on a retryable error (the coordinator adds it again either way), and whether it reports `signIn` for a fresh engine (`confirmAccount` covers it if not).
- **Push:** that silent pushes arrive and wake a fetch on both platforms.
- **Production schema:** what the Development schema looks like after the soak (field types are set by the first save of each field).

## What's wired (2026-11-18, branch worktree-agent-ae172158dac35a56b)

Items 1 to 6 of the list that was here are done; 7 (Pro gating) waits for StoreKit (M3), and 8 is for What to Test: **an undo after the other device changed the same field does nothing**, by `EditStep`'s rules.

**Release builds sync behind one switch, on since 2026-11-29.** `SyncLaunch.isOnInRelease` (StarhopStore, `Sync/SyncLaunch.swift`) was `false` until the soak passed and the schema reached Production; switched off, a Release build (TestFlight, the App Store) never makes a `CloudSyncEngine`, never touches CloudKit (no account check), never registers for pushes, and its status line says "iCloud sync is coming soon". No launch flag turns it on. Debug builds sync, for the soak, but only a scratch library (`-StarhopScratch YES`): a Debug build on `Library.sqlite` stays off whatever the flags say, and its debug row says so (`OffReason.realLibraryInDebug`). A silent push launches the app with no arguments, so on 2026-11-18 a Debug build installed over TestFlight opened Nick's real library with sync on and the soak's scratch data could merge into it; the rule makes such a launch fail closed. The phone's library did merge; the build after 503 takes out exactly what came in, once per library on every device, after a backup to Documents, and resets the sync bookkeeping (`SoakCleanup`, StarhopStore; 313 records: the zone's 314 less the settings). **Shipped 2026-11-29:** set to `true` with its pin in SyncLaunchTests ("Release builds sync") in one commit, after step 7. Turning it off again means changing both together; the test fails otherwise, on purpose.

- **Entitlements:** `App/Supporting/Starhop-iOS.entitlements` (`aps-environment`) and `Starhop-macOS.entitlements` (`com.apple.developer.aps-environment`), each with the container `iCloud.com.christoforakis.starhop` and CloudKit, both `development`; the App Store Connect export re-signs with production push and the Production iCloud environment. Written by hand and committed (`.gitignore` excepts these two). `UIBackgroundModes: [remote-notification]` on iOS. Release builds carry them too, so the TestFlight archive signs with them now.
- **Signing.** They need a provisioning profile. The simulator never checks, so `CODE_SIGNING_ALLOWED=NO` builds are unchanged. On the Mac, Xcode refuses to sign them ad hoc, so project.yml picks the Mac's file by the signing identity: Apple Development (the project's, and the archive's) and Apple Distribution get it; `CODE_SIGN_IDENTITY=-` (day-to-day Mac builds, the shots, `Tools/release/smoke-mac.sh`) leaves it out and keeps only the sandbox, and the app then doesn't start sync. No script needs `CODE_SIGN_ENTITLEMENTS=`.
- **The archive** now needs development profiles with iCloud and push; `-allowProvisioningUpdates` makes them. The Mac's development profile lists the Macs it runs on, so `Tools/release/archive.sh` also passes `-allowProvisioningDeviceRegistration`, which registers this Mac if the team has none (as Xcode does on a first Development build; a portal change to report to Nick if it happens). Not run here: the first archive after this branch is the check. If the Mac archive still fails over its profile, `STARHOP_MAC_ENTITLEMENTS_Apple_Development=` on the archive command leaves the Mac's entitlements out, which costs nothing while Release sync is off.
- **Launch** (`App/Sync/SyncModel.swift`, one for the app): after the library opens, one `CloudSyncEngine` with a `SyncMergeContext` whose conflict copy name is `sync.conflictCopyName` ("%@ (conflict copy)"), then `start()`. Both platforms register for remote notifications (`StarhopAppDelegate`, `StarhopMacAppDelegate`) and hand a CloudKit push for Starhop's container to the engine (`fetchChanges()`; CKSyncEngine also listens itself). The app coming to the front calls `retry()` and reads the status again; so does any change to `syncState` or `syncPending`.
- **When sync doesn't start** (`SyncLaunch.decide`, tested in SyncLaunchTests): a Release build before the switch; `-StarhopSyncOff YES` or the UserDefaults key `StarhopSyncOff` (the kill switch; `StarhopUITestCase` passes it, and so does `smoke-mac.sh`); a simulator, unless `-StarhopSyncOn YES` (the shots and UI tests run there on unsigned builds, where CloudKit would stop the app); a Mac build without the iCloud entitlement (checked with `SecTaskCopyValueForEntitlement`); and last, no Starhop Pro (`OffReason.notPro`, 2026-11-28: sync is Pro). The decision is asked again whenever Pro changes: buying or restoring Pro starts the engine, and Pro lapsing stops it, with changes kept in the pending table until it's back (`SyncModel.proChanged`). A soak launch (`-StarhopSoak`) is Pro by itself; any other Debug launch that should sync passes `-StarhopPro pro`, or buys Pro from the Xcode StoreKit configuration.
- **The status line,** quiet, in ink2 and ink3: under the iPhone Library's last song (not under a search or Fits), at the foot of the iPad sidebar, and in the Mac's Settings (⌘,, new: the app had no Settings). "iCloud sync is on"; "iCloud sync is off" (with "No iCloud account on this device." when that's why); "iCloud sync is coming soon" (Release, before the switch); "iCloud is full" ("Changes wait on this device until there's room."); "iCloud sync is paused" (with why, and Resume Sync…); "Checking iCloud…" while it starts. Without Pro, "iCloud sync is off" with "Sync between your devices comes with Starhop Pro." and See Plans; once Pro lapses, "iCloud sync is paused" with "Starhop Pro ended. Changes wait on this device." and See Plans. Placement is the lead's call for now; the art director may move it.
- **The two questions,** alerts on every window, asked once per launch when a pause is first seen; Not Now leaves sync paused and Resume Sync… asks again. "Different iCloud Account": Keep This Library / Remove from This Device (asked a second time: "Remove the library from this device?", Remove Library) / Not Now. "Starhop's iCloud data was deleted": Upload Again / Not Now. 24 new strings, all `sync.*`, in the catalog and approved.txt.
- **The debug lines** (Debug builds only, not in the catalog): the raw status, Pending (`pendingCount()`), and the last error (the coordinator's, a failed start, or push registration). Under the status line on iPhone and iPad, and a section in the Mac's Settings.

## The soak (M2 step 1)

Development builds on Nick's iPhone and this Mac, both signed in to his iCloud, on the Development environment. TestFlight builds use Production and can't take part.

**Before:** back up the library on both (Back Up Library), since the Mac's Development build shares the TestFlight app's library (docs/lessons.md, 2026-11-16). Launch the Mac build without `-StarhopReset`. Have the CloudKit Console open on the Development environment to watch records arrive.

**The builds:** Debug, signed for development (the project's Apple Development identity with automatic signing, not `CODE_SIGN_IDENTITY=-`, which leaves the Mac's iCloud entitlement out), on a device, not a simulator. Without `-StarhopSyncOff`. Check the status line says "iCloud sync is on" and the debug lines show no error before line 1.

**The script.** Each line: do it, wait up to a minute, check the other device. "Offline" means airplane mode on the phone, or Wi-Fi off on the Mac.

1. Phone: jot a transition between two new songs. Mac: it appears, with both songs.
2. Mac: rate it and add a note. Phone: both show.
3. Phone offline: set the technique. Mac: set the bars and add a note line. Phone online. Both: technique, bars and both note lines.
4. Both offline: rate it 2 on the phone, 4 on the Mac. Both online. Both: 4.
5. Phone offline: delete the transition. Mac: change its notes (after the delete). Phone online. Both: the transition is back, with the Mac's notes (the later change wins).
6. Mac offline: rate the transition. Phone: delete it (after the rating). Mac online. Both: deleted.
7. Phone: delete a song that's in a set. Mac: the song, its transitions and its slot are gone. Phone: undo. Mac: all of it back.
8. Both offline: reorder the same set differently. Both online. Both: the later order, and a "(conflict copy)" set with the other.
9. Mac: Import from djay. Phone, offline at the same time: add from Apple Music a song djay streams from Apple Music (or one with an ISRC). Both online. Both: one song with djay's BPM and Apple's artwork, not two.
10. Phone: change the key notation. Mac: it follows.
11. Quit both apps. Phone offline: jot three transitions and quit. Relaunch online. Mac: all three.
12. Mac: delete 20 songs at once. Phone: gone, and Undo on the Mac brings all 20 back on the phone.
13. Leave both overnight with Starhop closed. Next day, open the phone first, then the Mac: no duplicates, nothing missing, nothing marked as a conflict that wasn't one.

**Passes when** every line matches on both devices, the debug row shows no pending changes once both are online and idle, and the Console shows one record per song, transition and set (no duplicates, no stray conflict copies). Anything else gets fixed and the failing lines run again. Then Nick deploys the schema to Production (step 7 above), and the next TestFlight build syncs.

## Soak run, 2026-11-29

**Passed: all 13 lines on both devices, with nothing pending once both were online and idle, no duplicates from the run and one conflict copy (line 8's). Line 13 was the hour-long version, by Nick's call. Next: Nick deploys the schema to Production (step 7), then `SyncLaunch.isOnInRelease` flips.** Both done the same evening (step 7 has the schema gap that was found and filled first); the next TestFlight build is the first that syncs.

- **The run:** tag `r20261129a`, scripted with `-StarhopSoak` (App/Debug/SoakDriver.swift), on the Development environment. Debug builds from 037db81, signed with the project's Apple Development identity and automatic signing. `codesign -d --entitlements` shows the iCloud container, CloudKit and development push on both. The phone was Nicholas' iPhone over the cable (`devicectl device process launch --console`), and the Mac ran the Debug executable directly. Every launch passed `-StarhopScratch YES -StarhopScratchName Soak1129`, a fresh scratch library on each device. Offline is `-StarhopSyncOff YES`.
- **Before:** the Mac's container went to `build/soak-backup/mac-20261129-163302/` in the main checkout (Library.sqlite lives in `Containers/com.christoforakis.starhop/Data/Library/Application Support/Starhop/`). Nick backed up the phone's library himself and AirDropped it to this Mac.
- **Setup:** `seed` ran on both with sync off (36 pending each). Then `hello` ran on the phone, then on the Mac: each saw the other's idea within one launch. The Mac's identical seed merged into the phone's with nothing sent again. Both fresh libraries also pulled the zone's older records (348 songs, 43 transitions). Three duplicate titles came with them, each a pair of distinct catalog IDs (album and single, which never fold). They were there before line 1 and didn't change, so they aren't from this run.

| Line | Result | Evidence (both devices unless named) |
|---|---|---|
| 1 | Pass | Mac: the jotted transition and both new songs (26 soak songs) |
| 2 | Pass | Phone: rating 3, Tested, "Mac note" |
| 3 | Pass | Echo, 16 bars, notes "Mac note / Mac line / Phone line" |
| 4 | Pass | Rating 4 |
| 5 | Pass | The transition is back with "Mac notes after the delete" |
| 6 | Pass | Deleted |
| 7 | Pass | Mac, while the phone held: song 3, its two transitions and its slot gone (set 01, 02, 04, 05, 06). After the undo, all of it back |
| 8 | Pass | The Mac's later order 06, 01, 02, 03, 04, 05, and one "Soak Set r20261129a (conflict copy)" with the phone's 02, 03, 04, 05, 06, 01 |
| 9 | Pass | One `am:9112920261`, with djay's BPM 124 and Apple's artwork, 1 song with that catalog ID. Run as `9bp` against `9bm` (below); the real Import from djay afterwards made no duplicates |
| 10 | Pass | Key notation Open Key on both (it was Musical) |
| 11 | Pass | Mac: all three offline jots (14 to 16, 16 to 18, 18 to 20) |
| 12 | Pass | Phone, while the Mac held: songs 5 to 24 gone with 12 transitions and their set slots. After the undo, all 20 back, set orders as they were |
| 13 | Pass | Closed from 16:44 to 17:44, then the phone first and the Mac second: both still 352 songs, 46 transitions, 5 sets and 15 ideas, 0 pending. Every snapshot field matches between the two (all 16 soak transitions, both sets, ideas, key notation), with one conflict copy and the same 3 old duplicate titles as before line 1 |

- **Every step** ended with 0 pending, status `on` and no last error. Each took 1 to 8 seconds. The launch fetch arrived within 3.5 seconds every time, so the driver's 25-second fetch fallback and 45-second send fallback never ran.
- **The phone auto-locked after line 8** (`devicectl`: "device was not, or could not be, unlocked"). Nick turned Auto-Lock off and lines 9 to 12 ran on the same tag. Turn Auto-Lock off before the next soak.
- **Line 9 can't race the real import anymore.** All of djay's songs on this Mac were already in the Development zone (the 2026-11-18 soak's `9m`), so Import from djay brings almost nothing new. So the phone, offline, added a new catalog song with Apple's artwork (`9bp`), and the Mac added the same ID with djay's BPM and title ID (`9bm`), as the import would. Then the real `9m` ran as a no-duplicates check: 1 song added (one new in djay since 11-18), 2 updated, 279 unchanged, still 3 duplicate titles and nothing pending on either device.
- **Not checked here:** the CloudKit Console's record counts (Nick's to look at, if he wants). Silent pushes: every step fetches at launch, and the driver's `watch` step wasn't run. Line 9's Apple Music side: `9bp` passes the catalog details in rather than asking MusicKit.
- **Evidence:** `build/soak/r20261129a/` in this worktree, also copied to `build/soak-backup/evidence-r20261129a/` in the main checkout. Each step has a log, its SOAK-JSON as `<run>-<step>-<device>-<phase>.json`, and there's a `timeline.txt`. The phone keeps its own copies in Documents/soak.

## Known limits

- **An automatic change counts as an edit.** If the analyzer fills in a song's BPM on one device after the other deleted the song, and before the delete arrived, the song comes back (its change is later). Rare, since deletes usually arrive within seconds; worth watching in the soak.
- **A device offline for more than 30 days** brings back records the other device deleted and purged meanwhile, if it edited them. That's the window data-model.md sets.
- **A database error while applying a fetch** fetches everything again. Safe (merges are settled), but slow on a big library.
- **Device clocks decide "newer".** A device whose clock is far off wins or loses same-field conflicts, and deletes against edits, by its wrong clock. Phones and Macs set their clocks from the network, so this should be rare.
- **The engine and its delegate hold each other** (`CloudSyncEngine` is CKSyncEngine's delegate and owns it). Fine for one engine that lives as long as the app; don't make one per window.
- **A record a newer build wrote that this build can't read** is skipped, not stored; a later save of it brings a readable copy.
- **An edit sent before a re-key arrives can lose to the new song.** If one device re-keys a song and the other edits the old song meanwhile (notes, rating, cues, a BPM, key or energy correction), the edit is merged onto the new song when the other device fetched first (the old song's base is then the re-key's tombstone). If it sent the edit first, its own copy is the base and it can't tell its edit from the re-key's, so the re-key's rule stands (`SongRekey`): the new song keeps its own notes, rating, cues and corrections, taking the old song's only where it has none, and tags are unioned. Devices fetch at launch and on coming to the front, so the fetch-first case is the usual one.
- **Folding needs an Apple Music ID or an ISRC.** A djay song with neither (a `local:` ID from djay's title ID) and the same song added from Apple Music on the other device stay two songs: sync never folds by title and artist, which can't tell a remix from the original. Changing the match on the Song page re-keys it, and the re-key syncs.
- **Pending changes wait for sync to start.** Until the app wires the engine, the triggers mark every edit; the table holds at most one row per record, so it stays small.
