# Sources

Where songs, BPM/key and transitions come from. Every import ends on a review screen that lists matches marked "check" with alternatives, and adds everything in one undoable step. Re-importing never overwrites what the user changed in the app; it only fills gaps (web `state.ts` `addLink` behaviour).

## Apple Music (MusicKit for Swift), all free

- **Setup.** The MusicKit App Service on the App ID; the developer token is automatic. Add `NSAppleMusicUsageDescription` (required, or the app is terminated) and ask with `MusicAuthorization.request()`. Whether catalog search works before access is granted is unconfirmed: test it, and fall back to the public iTunes Search API during onboarding (`web/src/lib/itunes.ts`; about 20 requests a minute, throttled and cached).
- **Search:** `MusicCatalogSearchRequest`. **Library playlists:** `MusicLibraryRequest` (works on iOS and macOS). **Pasted links:** music.apple.com playlist, album and song URLs (web `parseAppleMusicUrl`).
- **Previews:** `Song.previewAssets`, streamed with AVPlayer, never stored, always beside an Apple Music link.
- **Full songs:** `ApplicationMusicPlayer` when `MusicSubscription.current` (async) reports `canPlayCatalogContent`.
- **Playlist export:** `MusicLibrary.shared.createPlaylist` and `add(_:to:)` work on iOS and iPadOS but not on macOS. On Mac, spike the web API's create-playlist call through `MusicDataRequest` with the user token. If it fails, the Mac shows "Send to Apple Music from your iPhone or iPad" and the set syncs there.
- **As built (2026-11-17, sprint item C).**
  - `PreviewPlayer` is the one player every view uses. A song with a catalog ID plays in full through `FullSongBackend` (`MusicKitFullSongs`: `ApplicationMusicPlayer.shared`, a one-song queue, no repeat, `transition = .none` on iOS) when Apple Music is allowed and `canPlayCatalogContent`; otherwise its preview, as before. The subscription answer is cached for 10 minutes and asked within 4 seconds.
  - Airtight fallback: the check and the start share an 8-second budget from the tap (`Deadline`); a refusal, a throw or no answer plays the preview quietly. The bar shows a full song only once it plays, so a fallback changes nothing on screen. A late answer after the fallback is stopped, not played. A yes that never plays falls back too (2026-12-15): after MusicKit answers, its player must say playing within 4 seconds (one more play is asked at 1.5), else the preview plays. A whole song ignores audio-session interruptions: MusicKit runs its own session and pauses itself for a real one, and our own activation raised a false one that paused every song at 0:00. Failures go to the log (category `playback`). `-StarhopFakeFullSongs stall` tests it. The second ask isn't waited on or cancelled while the song is still wanted: cancelled, its late answer stopped a song already playing (2026-12-16, `late` tests it).
  - The bar: one line for the title and artists, then elapsed, a gold scrubber and the time left; same height as a preview's. A tick reads MusicKit's player four times a second, so the Lock Screen's pause and play show.
  - The cue: the transition editor's Cue Points has "Play Ritual from 1:52" (the into cue, else the song's own mix-in), whole songs only.
  - Playlist export: a set's Share menu has Apple Music Playlist on iPhone and iPad (`MusicLibrary.createPlaylist`, a new playlist each time). The Mac leaves it out: the macOS 27.2 SDK still marks `createPlaylist`, `add(_:to:)` and `edit` unavailable there. The web API spike through `MusicDataRequest` wasn't tried (it needs a signed Mac build and Nick's account).
  - SDK facts checked against Xcode 27.2: `ApplicationMusicPlayer` is macOS 14+, so full songs play on the Mac too; `SystemMusicPlayer` and the crossfade `transition` are iOS only; `MusicPlayer.State` is `Observable` only from 26.4, hence the tick.
  - Debug: `-StarhopPreviewsOnly YES`, `-StarhopFakeFullSongs play|hang|fail|stall|late`, `-StarhopPlayFrom`, `-StarhopCueIn` (App/Debug/DebugLaunch.swift); UITests/PlaybackTests.swift.
- **Resolving notes text, CSV rows and djay entries:** by ISRC first (`/v1/catalog/{sf}/songs?filter[isrc]=`), then the web's matcher (`web/src/lib/match.ts`, `resolve.ts`) on title and artist, with the artist-lookup fallback for new releases.

## djay library (Mac), the v1 headline

Full research: `docs/research/bpm-key-program.md` section 6. Probe scripts: `Tools/analysis-eval/probes/tsaf_probe.py` and `calib.py`.

- **Where:** `~/Music/djay/djay Media Library.djayMediaLibrary/MediaLibrary.db`, a YapDatabase (SQLite) open in WAL mode while djay runs. With `com.apple.security.assets.music.read-only` the sandboxed app can read `~/Music` without a picker (research/platform-facts.md section 9). Never open the live file: copy `MediaLibrary.db`, `-wal` and `-shm` to a temp folder and open the copy read-only.
- **BPM and key need no decoding:** `secondaryIndex_mediaItemAnalyzedDataIndex(rowid, bpm, manualBPM, keySignatureIndex 0-23)`. Its rowid joins `database2.rowid` for collection `mediaItemAnalyzedData`, whose `key` is the 32-hex title ID. On Nick's Mac all 276 analyzed songs have both values.
- **Song identity:** `database2` collection `mediaItemTitleIDs`, data is a TSAF record (magic `TSAF`, version 03 00 03 00) holding uuid, title, artist, duration and isrc (158 of 277 on Nick's Mac). `globalMediaItemLocations` holds `apple-music:catalog:track:<id>` for streaming songs, so every song resolves to the catalog. Decode TSAF with the MIT prior art (ArloL/tsaf-parser, which has a TSAF.md spec; dip-proto/djay-pro-autohotcue). Skip any record that fails, and never fail the import.
- **Key index:** provisional mapping, checked 2026-11-28 against Starhop's own key estimates for 75 songs and 15 confirmed keys (it fits best of 480 alternatives; only djay's own display can settle a relative major or minor, docs/research/2026-11-28-presubmission.md). Even indexes are major keys going up in semitones from C (0 = C, 2 = Db), and each odd index is the relative minor of the major before it (1 = Am, 13 = Ebm, 19 = F#m). It matched 11 of 17 songs with known keys; the misses look like ordinary analyzer errors. To calibrate: make 24 synthetic loops, one per key, have djay analyze them, read the indexes back, and cross-check against rekordbox.
- **History:** `historySessions` and `historySessionItems` (15 sessions, 472 items on Nick's Mac, all Apple Music) carry startTime, deckNumber and the title ID. Suggest A then B only when:
  - they're on different decks,
  - A played at least 60 seconds or 30% of its length, and
  - the gap is under A's length.

  Rank by how often the pair recurs across sessions, and always present them as suggestions to confirm.
- **Fragility.** Fingerprint the schema and `yap2` version rows. Keep the key mapping and a kill switch in a small remotely updatable config. Add a fixtures test. Fall back to other sources if the format changes. Read Algoriddim's EULA, and name it only as "Import from djay" (plus a non-affiliation line).
- **iPhone and iPad:** djay's library isn't reachable there. It arrives through Starhop's own iCloud sync once imported on a Mac.
- **As built (2026-11-17, M1 step 4).** `StarhopSources/Djay` (reader, snapshot copy, key table, history), `TSAF/TSAF.swift` (the record format, with its tag table), and `StarhopStore/SourceImport.swift` (matching and merging). On Nick's Mac:
  - Not every song resolves to the catalog: 173 of 277 have an `apple-music:catalog:track` ID. The other 104 are known only by an Apple Music library ID (`apple-music:library:track:i.…`) and have no ISRC, so they land as `local:` songs (an ID made from djay's title ID) and meet the library by title and artist. Resolving them to the catalog is follow-up work with MusicKit.
  - The history gives 267 suggested transitions from 472 plays, 9 of them in two or more sessions. The review screen should lead with those and page the rest.
  - Calibrating the key table: `python3 -I Tools/djay/key-check.py` lists songs per index beside the key Starhop reads; compare with the key djay shows.
  - Not built yet: the suggestions review screen, the remote kill switch and key-table config, and the non-affiliation line in Settings (it's on the Import page).

## rekordbox collection XML

From rekordbox: File, Export Collection in xml format. The web importer is the starting point (`web/src/views/ImportView.tsx`, `RekordboxImport`).
- **Tracks:** `COLLECTION/TRACK` attributes Name, Artist, Album, Genre, TotalTime, AverageBpm, Tonality (Camelot or musical; the web `parseKey` reads both), Location, DateAdded, PlayCount. `TEMPO` (beat grid) and `POSITION_MARK` (cues) children.
- **Playlists:** `PLAYLISTS/NODE` with Type 1 holds the playlists; folders nest.
- **Transitions:** check whether exported histories appear as playlists. If they do, consecutive songs become suggested transitions, as with djay.
- **Matching:** by Location for files on this device, and by ISRC or title and artist to the catalog. BPM and key are tier 1.
- **As built (2026-11-17, M1 step 5).** `StarhopSources/Rekordbox` (`RekordboxXMLReader`, `RekordboxCollection`), into the shared `ImportBatch` and its review (`App/Import/FileImportSheet.swift`).
  - Title, artist, album, genre, `TotalTime`, `AverageBpm` and `Tonality` at tier 1 (source `rekordbox`), an `ISRC` attribute when another tool wrote one. A song new to the library is `isrc:` with an ISRC, else a `local:` ID hashed from its Location, so a re-import lands on the same songs.
  - Cues: a song keeps only mix in and out (`SongCues`), so only cues that say what they are count: fade-in and fade-out marks, cues named "Mix In"/"In"/"Mix Out"/"Out", else the first and last of two or more memory cues. Hot cues and loops are read but not kept.
  - Playlists (folders flattened) are offered as sets, none ticked. A playlist named "HISTORY" and a date or number ("HISTORY 2026-04-02"), or a dated or numbered one inside the top-level HISTORY folder, is a history (a playlist that only starts with the word, "History of House", is a set): its consecutive tracks are suggested transitions, ranked by how many histories hold the pair, each ticked to keep (status tested, source `rekordboxHistory`). Unverified against a real rekordbox 6 or 7 export: whether it still writes histories (2026-11-28: Pioneer's format list has no history element and no page says the export carries them; see docs/research/2026-11-28-presubmission.md).
  - Matched to the library only, not Apple Music (a collection can hold thousands of songs; djay's import does the same). Resolving those songs to the catalog is the same follow-up as djay's `local:` songs.

## Files and tags

**Formats:** whatever AVFoundation opens (MP3, AAC, ALAC, WAV, AIFF, FLAC).

**Tags, by format:**

| Format | BPM | Key | Other |
|---|---|---|---|
| ID3 | TBPM | TKEY ("Am", "8A", "1m"; parse all) | Serato "Serato Autotags" GEOB frame (BPM); Mixed In Key writes TKEY and a comment like "8A - 126" (detect the pattern before trusting it) |
| MP4 | `tmpo` (whole numbers) | `----:com.apple.iTunes:initialkey` | |
| Vorbis | BPM | INITIALKEY | |

**Getting files in:**
- **Mac:** watched folders through a picker or drag and drop, saved as security-scoped bookmarks (per device, never synced), scanned recursively, watched with FSEvents, rescanned on launch.
- **Music.app library:** through `ITLibrary` with `com.apple.security.assets.music.read-only`. It gives title, artist, album, genre, the user's `beatsPerMinute` (tier 3), location, playlists, and the cloud and DRM flags. No key or ISRC.
- **iPhone and iPad:** files and folders picked in Files, with bookmarks.

**Analysis:** v1 reads tags; full-track analysis lands in M2 (spec/bpm-key.md).

**As built (2026-11-17, M1 step 5).** `StarhopSources/Files` (`AudioFileReader`, `AudioTags`): picked, dropped or opened files (several at once), read with AVFoundation inside their security scope. Only the tags, the length and a fingerprint (`SongID.fileFingerprint`, the first and last 256 KB) are read; nothing is copied or kept, and no bookmark is saved yet (watched folders are later). TBPM/TKEY/TSRC, MP4 `tmpo` and `initialkey`, Mixed In Key's "8A - 126" comment (tier 1 when it agrees with TKEY) and Serato's Autotags BPM (tier 1) are read; bare tags are tier 3. Each file is matched to the library, then Apple Music (ISRC first), in the same review; a file with no match is a `file:` song (or `isrc:`). Tested on MP4 and ID3 files the tests write; FLAC/Vorbis comments and Serato's GEOB are unverified against real files.

## CSV (playlists exported from Spotify and others)

- **Exporters:** Exportify (exportify.app) and TuneMyMusic.
- **Columns:** detect them by header. Expect Track Name, Artist Name(s), Album Name, ISRC and Duration (ms).
- **Exportify extras:** may also include Spotify's Tempo, Key and Mode. If present, import them as a tier 3 source named "Spotify (exported)" (key is pitch class 0 to 11, mode 1 major and 0 minor).
- **Wording:** "Import a playlist exported from Spotify", never a Spotify integration. No Spotify logo.
- **Transitions:** consecutive rows can become suggested transitions if the user ticks "Save the running order as transitions".
- **As built (2026-11-17, M1 step 5).** `StarhopSources/CSV` (`CSVTable`, `PlaylistCSV`): Exportify, TuneMyMusic (one set per `Playlist name`) and a generic layout whose title, artist, album, ISRC, length, BPM, key and playlist columns are found by header. Exportify's Tempo, Key and Mode come in as tier 3, source `playlistExport`. Every row is matched like a line of Paste Notes: the library first, then Apple Music by ISRC, then title and artist, with the same review (Check this one, alternatives, Search…). The playlist is ticked as a set; "Save the running order as transitions" saves ideas (source `playlistOrder`).

## Notes text

Port `web/src/lib/notes-parser.ts` and its tests (Nick's four notes are the fixture):
- `>` chains, and a line starting with `>` continues the line before.
- `x`, `vs` and `/` make a mashup; a bare slash with a short side, like AC/DC, is left alone.
- 🔥 is a rating, capped at 5, with the count kept.
- "in Gflat" is a key note.
- `(...)` is a note, and `(> song?)` is a tentative transition.
- A first line with no separators is the note's title.
- Unmatched songs inside a chain become placeholders, so the chain stays whole.

## SoundCloud (v1: links only)

Any song can carry a SoundCloud URL (pasted), stored as the user's own field with a backlink. No API until SoundCloud confirms in writing that storing metadata is fine. API keys need Artist Pro, and the terms allow only session caching of content, metadata included.

## Spotify

No sign-in: the cap for individual developers is five users, and extended access needs a registered business with 250k monthly users. CSV import covers playlists.

## ShazamKit capture (1.1)

- **Setup:** the ShazamKit App Service on the App ID, plus `NSMicrophoneUsageDescription` (and `com.apple.security.device.microphone` on Mac).
- **Matching:** `SHManagedSession`. Stop recording as soon as there's a match.
- **Flow:** "Listen" for song A, "Listen" for song B, then save A to B as status "heard". Listen outside the overlap.
- **Data:** a match gives ISRC, Apple Music ID and `frequencySkew`. Pitched or key-locked playback and private edits often miss or match the original; say so plainly.
- **Terms:** link every result that's on Apple Music to Apple Music. Feed the community base with the ISRC of the confirmed catalog song, never the raw match.

## Backups

`.starhop.json` and the web's `.segue.json` (spec/data-model.md).
