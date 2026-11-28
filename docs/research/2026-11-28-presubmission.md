# Before App Store submission: what's done and what's left

2026-11-28, the night before the submission (track H of docs/plans/sprint-2026-11-28.md, branch `m3-presubmit`). One section for each item of HANDOFF.md's "Agents, before App Store submission" list, then the release hygiene pass. Each says what was checked, what it found, and what only a person or a device can finish. None of this is legal advice.

| # | Item | Outcome |
|---|---|---|
| 1 | Calibrate djay's key mapping | The table holds up against every check an agent can make. Left marked provisional: only djay's own screen settles it (about ten minutes, below). |
| 2 | Read Algoriddim's EULA | Read. Reading a copy of the user's own library, with their consent, conflicts with nothing in it. |
| 3 | GetSongBPM | Not used anywhere. Left out of 1.0. |
| 4 | Apple Music playlist creation on the Mac | Can't work: the macOS 27.2 SDK marks it unavailable. The Mac hides the action. |
| 5 | rekordbox XML and histories | The format has no history element, and nothing published says the export carries them. Starhop works either way. Needs one real export to know. |
| 6 | The enriched-seed exception | Already gone since 789b250 (2026-11-18). Tidied tonight. |

## 1. djay's key mapping

**What the table says** (`DjayKeyMapping.provisional`): djay stores a key as `keySignatureIndex`, 0 to 23. Even index `2n` is the major key `n` semitones above C; the odd index after it is that key's relative minor (0 = C, 1 = A minor, 2 = D flat, 3 = B flat minor). So each index is a key signature (twelve of them, in chromatic order) plus a flag for major or minor. It was written from 17 songs, 11 of which fit.

**What can be checked without djay open.** Nick's djay library on this Mac now has 280 analyzed songs (276 when the table was written); all 24 indexes occur (101 songs on even indexes, 179 on odd). Two independent sets of keys exist for some of them:

1. **Starhop's own key estimates** (the preview and file analyzer, about six in ten exactly right against published keys) for 75 of the 280 songs, found in the Mac app's database. `Tools/djay/key-vote.py` repeats this and prints counts only.
2. **15 songs with a key two sources agree on** (the analyzer evaluation's previews-71 set, which shares songs with the library).

**Against the 75 estimates:** the table's key is the estimate for 47 (63%), its relative for 9, a fifth away for 8, its parallel for 6, a semitone off for 1, and unrelated for 4. Exact, relative or fifth is 64 of 75 (85%), which is the shape of the analyzer's own errors against published keys, so the table is about as right as the estimates are. Two more checks:

- The estimated key sits on the key signature the index names for 56 of 75, and the mode flag holds: 16 of 20 songs on even indexes were estimated major, and 40 of 55 on odd indexes minor.
- Of 480 tables of the same shape (the signatures in semitone, fifth, or reversed order from any start; majors and minors swapped; the minor a relative, parallel or other step from the major), the table in the app answers 47 exactly and the best of the other 479 answers 32. A different order or a swapped mode flag is ruled out.

**Against the 15 confirmed songs:** 8 exact, 4 relative, 2 a fifth away, 1 other. Three of the 15 labels are marked "disputed" in the evaluation's own data (one exact, two relative). Without them: 7 of 12 exact, 2 relative, 2 a fifth away, 1 other.

**By index:** the most common estimate matches the table at 17 of the 21 indexes that have songs. The four that don't are index 11 and 22 (one song each), 13 (two songs, a tie) and 20 (two songs, both estimated G minor against the table's B flat major, its relative). Indexes 14 and 16 have no song with an estimate; 2, 4, 10, 11, 17 and 22 have one.

**What this can't settle.** An analyzer can't tell a major key from its relative minor reliably, and the table pairs exactly those two (`2n` and `2n+1`). The checks show the pairs are in the right order along the circle and that the even-major, odd-minor flag is right overall; they can't show, for a single index, that djay's own display reads "E" and not "C sharp minor". That takes djay's screen.

**What's left, for a person (about ten minutes).** Run `python3 -I Tools/djay/key-check.py`, open djay, and read the key it shows for one song at each of the indexes that have little or no evidence (14, 16, 22, 11, 17, 4, 10, 2) and for one song at each side of one pair that shows a relative split (8 and 9). If all agree, set `isProvisional` to false and rename the table. If one disagrees, the table is a key-signature shift, and the 480-table run says which. A re-import then corrects keys (a djay value refreshes a newer djay value, `SourceImport`).

**Done in the repo:** `Tools/djay/key-vote.py` (new, repeatable, names no songs); `DjayKeyMapping.swift`'s notes carry these numbers. The mapping itself is unchanged, and so are stored keys.

## 2. Algoriddim's EULA

Read at https://www.algoriddim.com/eula on 2026-11-28. The page shows no version or date, so read it again before each major release. The licensor is Algoriddim GmbH, Munich; the licence is to the person using djay, on their devices.

**The answer: reading a copy of the user's own djay library, with their consent, doesn't conflict with anything in it.** Why:

- The agreement binds the person who uses djay and covers "the Licensed Application", the services and the external services (streaming providers, reached through their own APIs). It has nothing on the library data a person makes with it: no clause on exporting, copying, reading or importing it into other software, and none on automated access or scraping.
- The restrictions that could be read near this are two sentences (sections 1 and 6.1) against reverse engineering, decompiling, disassembling or deriving source code of the application and its services. Starhop doesn't ship, call or run any of djay's code. It reads a SQLite file that the person owns, from a copy in the app's own temporary folder, read-only, and only after they asked for the import.
- The closest thing is how the record format was learned: by looking at bytes of a library file (research of 2026-11-15 to 17, with open-source notes by others, `ArloL/tsaf-parser` and `dip-proto/djay-pro-autohotcue`). That's a data format, not the application's code, and section 6.1's own words are about reducing code "to source code or other human-perceivable form". I read it as outside the clause, but it's the one place I'd point a lawyer to.
- Nothing in it asks for or forbids a non-affiliation line, and the app says it twice (Import from djay's page, and now About). The name "djay" is used only to say what Starhop imports from, as legal.md asks.

**Risks that aren't the EULA:** the format is private and can change (Starhop checks the schema's fingerprint and says "Starhop can't read this djay version yet" instead of guessing; the remote kill switch the spec describes isn't built); Algoriddim could ask for the feature to go. The app's other defence is that it works without djay.

Not read: Algoriddim's privacy policy and any terms in the Mac App Store listing for djay Pro.

## 3. GetSongBPM

**Not used anywhere.** No code calls it: there's no client, key, network request or backlink. What's left of it is the value source `ValueSource.getSongBPM` in StarhopCore (kept so a value stored under that name would still read; nothing writes it), its slot on the source ladder (tier 4, with preview estimates), and the Song page's label for it (`stat.source.lookup`).

**Decision (2026-11-28): left out of 1.0.** Nobody emailed them: the terms page returns 403 to a fetch (as on 2026-11-15) and a message to a third party is Nick's to send. Adding it means writing the client, a backlink where its values show, and an answer on paid-app use. Nothing in the 1.0 listing or privacy label mentions it, so nothing there needs to change. docs/spec/legal.md and spec/bpm-key.md now say so.

## 4. Apple Music playlist creation on the Mac

**It can't work, and the Mac doesn't offer it.** In the macOS 27.2 SDK's MusicKit interface, `MusicLibrary.createPlaylist` (both forms), `add(_:)`, `add(_:to:)` and both `edit` calls are `@available(macOS, unavailable)` and unavailable on Mac Catalyst. In the code:

- `MusicKitCatalog.createPlaylist` and `AppleMusic.savePlaylist` are inside `#if os(iOS)`.
- `AppleMusic.canSavePlaylists` is false on macOS, and `SetShareMenu` shows "Apple Music Playlist" only when it's true, so the Mac's Share menu has Set Sheet, CSV, Playlist (M3U8) and rekordbox XML.
- `AppleMusicPlaylistExport`, the modifier that does the saving and shows the answer, does nothing on macOS.

**Not tried:** the Apple Music web API route (`POST /v1/me/library/playlists` through `MusicDataRequest`). It needs a signed Mac build and Nick's Apple Music account, and one forum report got a 403. It's a 1.1 spike. The M3U8 file is the Mac's way out for now.

## 5. rekordbox XML and histories

**Unknown without a real export; Starhop works either way.**

- Pioneer's published format list (`xml_format_list.pdf`, linked from rekordbox.com/support/developer) describes `DJ_PLAYLISTS` with a `COLLECTION` of tracks and a `PLAYLISTS` tree of folders (type 0) and playlists (type 1). There's no history element, and `PlayCount` and `LastPlayed` (a day, not a time) are the only play data on a track.
- rekordbox's own support pages describe Export Collection in xml format and importing histories from a USB drive, and say nothing about histories in the XML. pyrekordbox's notes keep history in separate database tables (`djmdHistory`, `djmdSongHistory`). I found no report, either way, of a HISTORY folder in an exported XML.
- Starhop's reader already treats a playlist named HISTORY with a date or number, or one inside a top-level HISTORY folder, as a history and suggests transitions from consecutive tracks; with none in the file the review has no "From Your History" section. No screen promises histories from rekordbox (`fileImport.section.history` appears only when found).
- rekordbox isn't installed on this Mac (its folders in ~/Library/Pioneer hold an empty library from 2026-11-18), so no export could be made here.

**For a person (two minutes):** export a collection from a rekordbox that has played history ("turn the play history into a playlist" first, in case histories only travel as playlists), drop it on Starhop, and see whether "From Your History" appears. If it doesn't, nothing changes for 1.0; say in the 1.1 notes that history playlists must be turned into playlists first.

## 6. The enriched-seed exception

M0 read the values in a file named `.enriched.` as preview estimates (decisions.md, 2026-11-16: "M0 only, removed before external TestFlight"). **That was already removed on 2026-11-18** (789b250, "a web bundle's analysis is preview estimates"): the file-name rule and its `analysisSource` parameter went, and every web bundle's analysis block imports as a version 1 preview estimate whatever the file is called, which any better source replaces (and the store's v6 migration moved the older `web` values the same way). Tonight's change finishes it: `BackupImporter.importData` no longer takes a file name at all (it was accepted and ignored), and the test that checks the name changes nothing now writes files named plain, `.enriched.`, upper-case `.ENRICHED.` and bare `enriched` and imports each through `importFile(at:)` and `open(_:fileName:)`, comparing the whole library. Nothing in the app reads the name for anything but the import report.

One thing to know: the exception is gone by making the old exception the rule for all web bundles, not by dropping the preview estimates. A web bundle's `analysis` block only ever came from the web's own preview analyzer, so "preview estimate" is the honest label; and it sits behind the same "Estimated" wording and the same switch as the app's own. If it should instead import with no analysis at all, that's a one-line change in `WebTrack.resolvedValues`.

## Release hygiene

Checked on branch `m3-presubmit` at the merge of main's 12:40 plans commit. Report only, except where it says fixed.

### Usage strings in the Info.plist

Two, both in project.yml, both plain words and both in the built app's Info.plist:

- `NSAppleMusicUsageDescription`: "Starhop searches Apple Music, plays whole songs if you subscribe, reads your playlists so you can add songs, and saves your sets as playlists when you ask."
- `NSMicrophoneUsageDescription`: "Starhop listens only when you tap Listen, to name the song that's playing. The sound isn't saved."

Nothing else the app does needs one: no photos, location, contacts, local network, speech, tracking or Bluetooth use anywhere in the code. **Two small untruths on the Mac, not fixed:** the microphone line says "tap" where the Mac clicks, and the Apple Music line says it saves sets as playlists, which the Mac can't (section 4). One string serves both platforms; giving the Mac its own means a per-platform build setting substituted into the plist, which touches project.yml tonight for a line few will read. Worth doing after 1.0 if the Mac prompt reads wrong to Nick.

### The privacy manifest against privacy-uses.json

`App/Resources/PrivacyInfo.xcprivacy` declares no tracking, no collected data, UserDefaults with CA92.1, and file timestamps with 3B52.1 and C617.1, and it's in the built app. It matches the three category and reason pairs in `Tools/release/privacy-uses.json`. **Fixed:** the JSON had 5 entries and had fallen behind the code; it now has 12 (the sidebar, Booth's saved night, Live Activity, Jot's hint, Star Map pins, the rating prompt, and the sync switch, with the AppModel count corrected from 4 to 5). Nothing checks this file automatically (Tools/release/README.md), so the scan was by hand:

- **Boot time** (`systemUptime`, `mach_absolute_time`): none. The Star Map reads `CACurrentMediaTime`, which isn't on Apple's list.
- **Disk space, active keyboard:** none.
- **File timestamps:** two Mac-only uses, both listed (the djay snapshot's size and date check, 3B52.1; the sweep of leftover djay copies in the app's own temp folder, C617.1). The 3B52.1 one reads files in the Music folder the sandbox entitlement grants rather than one picked in a panel, which is the reason's nearest fit, not an exact one. The export sweep goes by folder names, not file dates.
- **UserDefaults:** all the app's own domain. Nothing uses an App Group's defaults (the widget reads files in the group container), so CA92.1 alone is right.
- **Widget extension:** no manifest, and none of these APIs in its code. **GRDB:** ships its own manifest in `GRDB_GRDB.bundle`, with no required-reason APIs.

### Anything behind a Debug flag, in a Release build

`App/Debug/` is whole-file `#if DEBUG` (the seed and scratch libraries, the soak driver, forced file states, the slow catalog, the import fixtures, the window snapshot). Every other use of `DebugFlags` sits inside `#if DEBUG`, since the type doesn't exist without it. **Proof, not reading:** a Release build for the simulator (unsigned) compiles, and the binary holds none of the harness's flag names or files (checked: Scratch, Reset, Soak driver, Seed, Booth, Demo, Fake, Import, Reanalyze, TouchScreen, NoBackground, FlipLayout, OpenSettings, NetworkSynthetic, ReviewPrompt, SlowCatalog, DebugFlags, DebugLaunch, ImportReviewFixtures, DebugFileStates). What is in it, and is by design:

- **`StarhopSyncOff` and `StarhopSyncOn`** (`SyncLaunch`, in StarhopStore): hidden keys, read from the launch arguments or the app's defaults. Off is a kill switch for sync; On only matters on a simulator. No flag turns sync on in a Release build; `SyncLaunch.isOnInRelease` does, and it's still false.
- **The soak cleanup** (`SoakCleanup`, run as the library opens on every device): it needs records only the 2026-11-18 soak made. A fresh install returns before it writes anything ("nothing to remove"), so no backup file appears. It ships the soak's record IDs as constants. **Not removed:** it still has work to do on Nick's devices until the cleanup has run on each; after that it can come out.
- **`UIFileSharingEnabled`:** makes the app's Documents folder show in Files (On My iPhone > Starhop), which the soak cleanup's backup needed. For App Store users it's an empty folder with the app's name. Drop the key once the cleanup has run everywhere.

The Mac in Release wasn't compiled here; the archive does it.

## What only a device or a person can check

Nothing below was run in a simulator tonight (the two Starhop ones were taken); the package tests, the iOS Debug and Release builds, the Mac Debug build and launch (`smoke-mac.sh`) and the strings check were.

- **About Starhop, by eye on each device:** iPhone, the Library's More menu, "About Starhop" at its foot; iPad, the sidebar's foot row and the same menu; Mac, Starhop > About Starhop (the links in the panel are clickable and the last line says where the credits are) and Settings (⌘,), where the second tab is About. On each: the version and build read "Version 0.1.0 (N)", the three links open the pages in the browser, Acknowledgements opens a list of 294 songs that scrolls and whose rows open the Free Music Archive. Look for the row spacing and the dark surface on iPhone and iPad against the transition editor's, the Mac tabs' width (the General tab keeps its old size), and VoiceOver reading each row once.
- **The rating prompt:** `-StarhopReviewPrompt seeded` on a simulator (the record then looks three days old), end a Booth night after three Mixed Ins, and the system's sheet comes up a few seconds after Booth closes. Without the flag a Debug build never asks. On a real device only a person sees whether the system lets it show (it limits itself to three a year), and TestFlight builds may show it too, which Nick will see.
- **The Mac's Settings and About panel** under macOS 26 and 27: the tab bar's look, and whether the About panel's credits colour reads on both appearances.
- **djay's key display:** section 1, ten indexes.
- **A real rekordbox export with a play history:** section 5.
