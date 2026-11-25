# Data model

Ported from the web prototype (`web/src/lib/model.ts`, `state.ts`) with the changes the native app needs: stable IDs that sync, several sources per song, BPM and key with a source and a confidence, tombstones for sync, and chains.

## Songs

| Field | Type | Notes |
|---|---|---|
| id | String | Stable, and the CloudKit record name (see IDs below) |
| title, artist, album | String | |
| durationMs | Int? | |
| durationSource | String? | Where `durationMs` came from: `appleMusic` (Apple's catalog), `djay` (the djay importer, 2026-11-17), or nil when unknown. Recorded when the length comes in, never worked out later from the Apple Music ID; nil whenever there's no length. Add values, never rename one; a value a build doesn't know reads as nil. The Song page credits "Apple Music" only for `appleMusic`, "From your DJ app" for `djay`, and "From your backup" for any other length |
| isrc | String? | The join between sources (Apple Music, djay, Spotify CSV, the shared knowledge base) |
| appleMusicId | String? | Catalog ID |
| artworkURL | String? | Template with {w} and {h}, as Apple returns it |
| previewURL | String? | Apple preview. Streamed only, never downloaded or cached (see legal.md) |
| genres | [String] | From Apple Music or the import |
| releaseDate | Date? | |
| explicit | Bool | |
| refs | JSON | Other source references: spotifyURI, soundcloudURL, rekordboxTrackID, djayTitleID, fileFingerprint. File bookmarks are per device and live in a local-only table, never here |
| bpm, key, energy | Value | Each a resolved value: the number, its source, its confidence, and up to three candidates. See bpm-key.md |
| bpmOverride, keyOverride, energyOverride | optional | Set by the user; always wins |
| notes, tags | String, [String] | |
| cues | JSON | mixIn and mixOut seconds, for the DJ's own reference |
| origin | JSON | Import kind, the raw note text, match confidence (exact or check) and up to six alternatives |
| addedAt, updatedAt | Date | |
| deletedAt | Date? | Tombstone for sync; purged after 30 days |

**Song IDs**, chosen in this order so two devices that add the same song converge on one record:
1. `am:<Apple Music catalog ID>` when the song is in the catalog.
2. `isrc:<ISRC>` when there's an ISRC but no catalog match (a djay or rekordbox song not on Apple Music).
3. `file:<fingerprint>` for a local file with neither (the fingerprint is file size plus a hash of the first and last 256 KB).
4. `local:<UUID>` for placeholders and songs typed in by hand.

When a song later gains a better ID (a placeholder gets matched, a file song turns out to be on Apple Music), it's re-keyed with the web's `replaceTrack` logic: links and set items move to the new ID, and an alias record (old ID to new ID) syncs so other devices do the same.

## Transitions

| Field | Type | Notes |
|---|---|---|
| id | String | Deterministic: `tr:` plus the first 16 hex characters of SHA-256 over the UTF-8 text `from|to|kind`. For a mashup the pair is sorted first. Not Swift's `Hasher`, which is seeded per launch. One transition per ordered pair and kind |
| from, to | String | Song IDs, stored as plain strings rather than CloudKit references, so a transition can arrive before its songs |
| kind | transition, mashup | |
| rating | 0 to 5 | Flames, as in the web app |
| technique | blend, cut, echo, filter, loop, drop, acapella, spinback | Planning notes for the DJ; nothing plays them |
| bars, outAt, inAt | optional | |
| notes | String | |
| status | idea, heard, tested, played | "heard" is new: captured with Shazam at a party (1.1) |
| source | manual, notes, djayHistory, rekordboxHistory, playlistOrder, shazam | Where it came from |
| starred | Bool | |
| createdAt, updatedAt, deletedAt | Date | |

## Sets and chains

One table with a `kind`: `set` (a full set) or `chain` (a saved run of two to four or more songs). DJs prep chains as often as whole sets.

| Field | Type | Notes |
|---|---|---|
| id | UUID string | |
| kind | set, chain | Both count toward the free tier's one |
| name, notes, venue | String | |
| date | Date? | For "Friday's set" reminders |
| items | JSON array | {itemID, songID, note}; the whole order syncs as one field, so it can't scramble |
| energyShape | JSON? | Optional intended energy curve, used by the mix check |
| createdAt, updatedAt, deletedAt | Date | |

## Ideas, settings, local-only data

- **Ideas:** id, text, kind (artist, note, unresolved), createdAt. Lines from notes that aren't songs yet.
- **Settings that sync:** key notation (Camelot, Open Key, musical), tempo fold range, maximum pitch for the mix check (default 6%), whether key lock is assumed (default on), learned mix-check weights, whether preview estimates are allowed.
- **Local only, never synced:** folder bookmarks, file paths, waveform and analysis caches, the djay database snapshot, search caches, StoreKit state (StoreKit keeps its own), and which one-time jobs have run on this library (`oneTimeJob`, v7).

## Storage and sync

- **Storage:** SQLite through GRDB, one table per type, with migrations from day one.
  - v1 (M0): the tables.
  - v2 (2026-11-16): adds `song.durationSource`, in place, so no other column of a row changes (`updatedAt` included). Rows from v1 with a length and an Apple Music ID are marked `appleMusic`, by the web rule below: until v2 every song came from a backup, and every length in one traces back to a web backup. Other lengths stay nil.
  - v4 (2026-11-17): iCloud sync's local bookkeeping (`syncPending`, `syncRecord`, `syncState`) and triggers that mark every insert, update and delete on the six synced tables. No library row changes (docs/plans/sync.md).
- **Sync:** CKSyncEngine, a custom zone in the user's private database, one record type per table (Song, Transition, Set, Idea, Settings, Alias).
- **Merges as built (2026-11-17)** are field by field against the server's last copy, and the rules below settle only fields both sides changed. `StarhopStore/Sync/SyncMerge.swift` has the full rules; docs/plans/sync.md has the two departures (field by field, and notes lines kept in the notes until there's a history).
- **Merges, by record (v1).** Fields carry no timestamps of their own, so the record with the newer `updatedAt` wins, except:
  - Tags union.
  - Rating takes the higher value.
  - Notes keep the newer text, and save the other into the song's notes history.
  - Status never moves backwards (idea, heard, tested, played).
  - A set conflict keeps the newer version and saves the other as "Name (conflict copy)".
- **Schema.** CloudKit's production schema is add-only once deployed, so fields are named once, never renamed, and every record carries a `v` field.
- **Payload.** Only changed fields are sent, so an older build keeps fields it doesn't know.
- **No iCloud account:** everything works locally; a quiet status row says sync is off.
- **iCloud account changes:** ask whether to keep or remove the local library.
- **Sync is Pro.** If Pro lapses, sync pauses and each device keeps what it has.

## Backups and imports

### Web bundle (v1) to native fields
| Web | Native |
|---|---|
| `tracks` | songs |
| `links` | transitions |
| `appleId` | `appleMusicId` |
| `durationMs` | `durationMs`, with `durationSource` `appleMusic` when the track has an `appleId` (below) |
| `artwork` | `artworkURL` |
| `previewUrl` | `previewURL` |
| `genre` | `genres[0]` |
| `highlighted` | `starred` |
| `override.bpm` / `.key` / `.energy` | the override fields |
| `imported` (rekordbox) | tier 1 values |
| `analysis` | values with source `previewEstimate`, analyzer version 1 |

- **Keep as they are:** `url` (the Apple Music link), the track `rating` (kept, though not shown in v1) and the set `targetMinutes`.
- **IDs and dates:** web link IDs (`ln:notes0`) are replaced by the deterministic transition ID. Dates are epoch milliseconds.
- **Keys:** the web stores a key as `{tonic 0-11, mode}` (`web/src/lib/audio/types.ts`).

- `.starhop.json` is the backup format: version 2 of the web's `.segue.json` bundle (`web/src/lib/state.ts`, `makeBundle`). It holds songs, transitions, sets and ideas.
- The importer reads both. A version 1 (web) bundle's `analysis` block only ever came from the web's preview analyzer (`web/src/lib/audio/analysis.ts`, version 1), so its BPM, key and energy are imported as preview estimates of analyzer version 1, whatever the file is called, and a newer analyzer replaces a measure it has moved on. Builds before 2026-11-18 imported them as `web` (tier 3), which nothing replaced, so the web's energy stuck; the store's v6 migration turns those stored values into version 1 preview estimates (only the exact source `web`, which nothing else ever wrote). `web` now means only a source this build doesn't know.
- **Re-importing can't tell a cleared field from one never set.** A re-import keeps everything the library has and fills only its gaps (`Song.fillingGaps`, `ImportMerge.swift`). A field the user cleared after the backup was made (an override taken off, a rating, notes, tags or a cue point removed) is a gap to it, so opening that older backup again puts the old value back. Nothing records that a field was cleared, and no small rule tells the two apart safely: skipping a song edited after the file's copy would also stop the backup filling one that never had the field (a song imported from djay since, say). The real fix is a per-field change date or a cleared marker on the song, synced. Until then, taking the value off again is one tap on the Song page.
- **Lengths in a web bundle.** The bundle doesn't say where a length came from, but the web only ever took a catalog song's length from Apple: iTunes Search's `trackTimeMillis` (`web/src/lib/itunes.ts`, `tools/make-seed.mjs`) or MusicKit's `durationInMillis` (`musickit.ts`), through `candidateToTrack` and `addCandidates`; changing a match takes the new song's, and a shared link carries the sharer's (`export.ts`). Its one other length is rekordbox's `TotalTime` (`ImportView.tsx`), on a `local:` song with no `appleId`. So a length on a track with an `appleId` is imported as `appleMusic`, and any other as unknown. A native backup carries `durationSource` as it is, and the exporter writes it.
- `/Users/nichris/Desktop/Starhop/DJ notes.segue.json` is Nick's starter library: his four DJ notes, 32 songs, 14 transitions and 7 ideas, matched to Apple Music. It's the M0 test data.
- Backup and export are always free, Pro or not.
