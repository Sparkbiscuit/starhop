# App bug hunt, 2026-11-28

Crashes, hangs and concurrency bugs in App/, Widgets/, StarhopSources and the StarhopCore parsers, before the App Store submission. Sync (Packages/StarhopStore/Sync) was out of scope; it had its own hunt.

## Fixed

### 1. Open Backup could hang for good on a file that never reads (high)

`App/Import/ImportModel.swift`, `read(_:into:)`; now `Packages/StarhopSources/Sources/StarhopSources/Files/FileData.swift`. Fix: e523250.

Open Backup, and a backup dropped on a window or opened from Files, read the file with a coordinated read that had no time limit, blocking a thread of the cooperative pool. A backup in iCloud Drive that won't download (offline, or iCloud signed out on that device), or one on a drive that stopped answering, never came back. The sheet sat on "Reading the file…" with nothing to press: a backup's reading has no Cancel, and `dismiss()` refuses while it's busy. Every later import queued behind it until the app was quit.

The review files (rekordbox, CSV) already had a 60-second limit in `FileImportReader`. The fix moves that read into `FileData.read(_:within:)` in StarhopSources and uses it for both: the read blocks on a GCD thread of its own, never the pool's, and the caller hears nil at the limit, which the sheet shows as "couldn't be read".

Test: `FileDataTests` "A file that never answers gives up at the limit" reads a FIFO with no writer (its open blocks, as a stuck placeholder does). With the read put back to no limit, the test hung until `Tools/time-limit.sh` stopped it; with the fix it passes in about 0.3 s. Two more tests cover a normal file and a missing one.

## Found, not fixed

### 2. A crafted backup's cue time can crash Booth's VoiceOver label and the Live Activity (low)

`App/Features/Booth/BoothStyle.swift:169-171`, `BoothText.spokenTime`, does `Int(seconds.rounded())` with no clamp. A cue above about 9.2e18 seconds, or an infinite one, traps. Its sibling `CueTime.format` (`App/Features/Transition/CuePointField.swift:170-173`) was clamped for the same reason.

Reached from Booth's VoiceOver labels (`BoothParts.swift:88-89, 334-335`) and from the Live Activity's spoken text, built on every snapshot whether or not VoiceOver is on (`App/Features/Booth/BoothLiveActivity.swift:318-319`). A cue that large only comes from a hand-edited native backup: `Transition.init(from:)` (`Packages/StarhopCore/Sources/StarhopCore/Model/Transition.swift:91-92`) and `WebBundle.swift:457-458` take cues unbounded, and the cue field itself never writes one. Song lengths are safe (milliseconds divided by 1000 always fit).

Not edited because Booth's files belong to the tabletop Booth work. The fix is one line, matching `CueTime.format`:

```swift
guard seconds.isFinite else { return "" }
Duration.seconds(Int(min(max(0, seconds), CueTime.maxSeconds).rounded())).formatted(...)
```

The better fix is a bound on cues where a backup is decoded, which would cover every reader.

### 3. A native backup's numbers aren't checked (low)

Song `bpm`, `energy` and `durationMs`, and a transition's cues and bars, decode as whatever the file says. Energy differences are Int arithmetic (`TransitionFacts.swift:131`, `MixCheckFactors.swift:149`) and would overflow on values near Int.max. Only a hand-edited file gets there. Worth a range check in the backup decoder after the submission.

## Suspicions, not confirmed

- **Music file reads block the cooperative pool.** `AudioFileReader.fingerprint(of:)` (`Packages/StarhopSources/Sources/StarhopSources/Files/AudioFileReader.swift:135`) and `FLACMetadata.read(from:)` read with `FileHandle` inline in async code. The 30-second `TimeLimit` skips a stuck file, but its read stays parked on a pool thread (lesson #73). A handful of iCloud placeholders that won't download, picked together, could starve the pool and stall unrelated async work until they answer. Not reproduced; the fix would be `FileData`'s pattern (block on a GCD thread).
- **`FullTrackLaunch.start` after its window closes** (`App/Analysis/FullTrackAnalysisQueue.swift:79-87`). It runs from the first window's `.task`; if that window closes during its 3-second wait, `checkFiles` still runs in the cancelled task, and `started` stops a later window from running it again. Harmless as far as I can see.
- **Main-actor work on a big library.** `NotesParser.parse` runs on the main actor in `PasteNotesModel.read`, and its merge is quadratic per note; `NoteMatching(librarySongs:)` tokenizes every song on the main actor (Paste Notes, file import, Jot's listening); `LibraryActions.importFile` writes on the main actor (202 ms at 5,000 songs, known). These belong with the paused big-library speed work.
- **Live Activity size.** Content state over 4 KB makes `Activity.request` throw (logged, no crash). Titles from a CSV are unbounded, so a long enough pair of titles would leave the Live Activity off for that night.
- **iPad, two windows in Booth.** `booth.isShowing` is one flag for the app; with Booth's cover up in two windows and one closed, it can read false while the other still shows Booth.

## Looked at and sound

Importers: TSAF, FLAC tags, CSV table and encodings, playlist CSV, rekordbox XML and collection, imported durations, audio tags, the song listener and Shazam session (cancelled and released on close). Core: the notes parser and its patterns, `JSText`, `TimeLimit`, the catalog resolver's failure streak, display titles and their cache, the network camera, set list editing. App: the preview player's observers (weak, removed), Booth's model, host, screen and clock (weak proxy), the Live Activity's app side, the star map and star field, Jot (listening cancelled on disappear), Paste Notes, the import models and views, Apple Music's track paging (checks cancellation), artwork loading, the catalog backfill queue, sync's watcher, app start (each `start()` runs once), the root view, window map, Try Next's writer and widget (art pre-sized to 240 px for the widget's memory). Every `MainActor.assumeIsolated` is inside an observer on the main queue or a main-queue dispatch source. The only `try!` is in a preview, and the only `preconditionFailure` checks a fixed table at first use.

## Tests

StarhopSources gained 3 tests (`FileDataTests`). No UI test or simulator was needed.
