<!-- Research report, 2026-11-15. Native architecture and delivery (Fable advisor). Kept verbatim; dated facts may change. -->

# Segue native: architecture and delivery plan

Read: `/Users/nichris/Desktop/Segue` (README, `src/lib`, about 4,200 lines of TypeScript) and `/Users/nichris/Desktop/Lagoon Air` (`project.yml`, `docs/release.md`, `Tools/release/`, `Tools/asc/`). Nothing was modified. This Mac has Xcode 27.2 and XcodeGen 2.46. Several Apple doc pages did not render for my fetches, so claims marked "(verify)" come from memory.

## 1. App structure

- **Target:** one SwiftUI multiplatform target (`supportedDestinations: [iOS, macOS]`, Catalyst off), the same shape as Lagoon Air's `project.yml`. Catalyst would make the Mac file import and menus worse.
- **Minimum OS:** iOS/iPadOS 26.0 and macOS 26.0. That is one version back from current and matches Lagoon Air. It covers CKSyncEngine and `SubscriptionStoreView` (both 17+) and the current design. Targeting 27 only adds SwiftData's `HistoryObserver` ([WWDC26 274 summary](https://wwdc.ai/2026/274)), which this plan doesn't need.
- **Project:** XcodeGen with generated entitlements and Info.plist, Swift 6 mode, strict concurrency.
- **Packages:**
  - `SegueCore`: model, Camelot, graph and Yen paths, notes parser, matching, exports. Pure Swift; port the vitest suites.
  - `SegueAnalysis`: DSP on Accelerate.
  - `SegueAudio`: plan builder and engine.
  - `SegueStore`: persistence and sync.
  - `SegueSources`: source protocol and Apple Music.
  - `App`: SwiftUI, `NavigationSplitView`, Canvas for Map/Network/Wheel, Swift Charts for sets.

## 2. Persistence and sync

**Recommendation: a local SQLite store (GRDB) with a hand-written CKSyncEngine layer.** Do not use SwiftData + CloudKit.

Why not SwiftData + CloudKit (or Core Data with NSPersistentCloudKitContainer, which it wraps):
- **Schema rules:** every attribute must be optional or defaulted, every relationship optional with an inverse, and unique constraints are not allowed ([Apple doc](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices), [forum](https://developer.apple.com/forums/thread/735349)).
- **Duplicates:** record names are opaque UUIDs. The same song added offline on two devices becomes two records, and you need a dedupe pass that also re-points links.
- **Opacity:** merge is last-writer-wins with no hook, and failures are hard to debug. There are open reports of sync breaking on iOS 26 with no resolution ([811675](https://developer.apple.com/forums/thread/811675), [815583](https://developer.apple.com/forums/thread/815583)).

Why CKSyncEngine ([docs](https://developer.apple.com/documentation/cloudkit/cksyncengine), [WWDC23 10188](https://developer.apple.com/videos/play/wwdc2023/10188/), [Apple sample](https://github.com/apple/sample-cloudkit-sync-engine)):
- **You choose record names.** The web app already uses `am:<appleId>` as the track ID. Use it as the `recordName` and two offline devices converge on one record. The "duplicate" arrives as a `serverRecordChanged` conflict that you merge.
- **You own conflict resolution.** Merge per field by `updatedAt`, union the tags, keep the higher rating.
- **You own the schema.** There are five small record types.

[SQLiteData](https://github.com/pointfreeco/sqlite-data) packages the same idea; I'd hand-roll to avoid a core dependency.

Design:
- **Zone:** one custom zone in the private database.
- **Record types:** `Track`, `Link`, `Set`, `Idea`, `Settings`.
- **Links:** store `from` and `to` as plain string IDs, not `CKReference`, so there are no ordering or dangling-reference failures. The UI tolerates a link whose track hasn't arrived yet. Give links a deterministic name (hash of from, to, kind) if you accept one link per ordered pair.
- **Ordered set items:** embed them as one JSON field on the `Set` record. A set is a 20 to 40 item document, so this is atomic, ordered, and has no orphan rows. On conflict, the newer `updatedAt` wins and the loser is saved as "Name (conflict copy)".
- **Analysis:** sync the summary as fields on `Track` (BPM, key, runners-up, confidence, energy, loudness, beat phase, `analyzerVersion`), with overrides in separate fields.
- **Never sync:** waveforms, decoded audio, preview files, security-scoped bookmarks, per-device settings.
- **Schema evolution:** TestFlight builds use the Production CloudKit environment, and production schema is additive only ([deploying schema](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema)) (verify).
  - Keep CloudKit out of the first TestFlight builds.
  - Design fields once and never rename them.
  - Put a `v` field on every record.
  - Send only changed keys, so old builds preserve fields they don't know.
  - Name the container `iCloud.com.christoforakis.segue.v1`, so a botched schema can be abandoned.
- **Account edge cases:**
  - No account or restricted: the app works fully local, with a quiet status row.
  - Sign-out or account switch (the `accountChange` event): drop sync state and ask whether to keep or remove local data.
  - Zone deleted from Manage Storage: do not silently re-upload.
  - Quota exceeded: surface it.
- **Testing:** unit-test merge functions; integration-test two engines with `automaticallySync = false`; then real Mac and iPhone with airplane-mode scripts and the CloudKit Console. Don't rely on simulators for push.

## 3. Music sources

- **Tokens:** tick MusicKit under App Services on the App ID and the developer token is automatic. The `.p8` and `config.json` flow from the web disappears. Add `NSAppleMusicUsageDescription`.
- **Search before consent:** keep the iTunes Search client (`src/lib/itunes.ts`) as the path during onboarding, because MusicKit requests need the user's `MusicAuthorization` (verify).
- **Library playlists:** use `MusicDataRequest` against the same `/v1/me/library/...` paths the web uses. `MusicLibraryRequest` may not be available on native macOS (verify), and one code path is simpler.
- **Previews:** preview assets are DRM-free ([Apple engineer](https://developer.apple.com/forums/thread/685311)). Download, open with `AVAudioFile`, and feed AVAudioEngine and the analyzer.
- **Full songs:** `ApplicationMusicPlayer` only. There is no PCM access, no EQ, and no second deck ([forum](https://developer.apple.com/forums/thread/683039)). It is a "listen to the whole song" button. djay's Apple Music decks are, as far as I know, a partner arrangement not open to other developers (verify).
- **Abstraction:** a `MusicSource` protocol with capabilities (search, playlists, preview, full playback) and an audio result of `.pcmFile(URL)`, `.opaquePlayer` or `.none`. Tracks gain `sourceRefs` (Apple ID, ISRC, Spotify ID, file fingerprint); ISRC is the cross-source join.
- **Spotify:** development mode is now capped at 5 users and needs a Premium owner, and only playlists the user owns are returned ([migration guide](https://developer.spotify.com/documentation/web-api/tutorials/february-2026-migration-guide), [TechCrunch](https://techcrunch.com/2026/02/06/spotify-changes-developer-mode-api-to-require-premium-accounts-limits-test-users/)). I believe extended quota is limited to established businesses (verify). Plan for playlist import matched by ISRC, and assume a public launch may be blocked.

## 4. Audio engine

- **Graph per deck:** `AVAudioPlayerNode` → `AVAudioUnitVarispeed` → `AVAudioUnitEQ` (low shelf 180 Hz, peak 1 kHz, high shelf 4.5 kHz, plus high-pass and low-pass, as in `engine.ts`) → deck mixer → main. Add an `AVAudioUnitDelay` send for echo-out. Use four decks so loops and mashups have room.
- **Rate:** varispeed matches the web's `playbackRate` and is clean at ±6%. Offer `AVAudioUnitTimePitch` as an optional key lock.
- **Port:** `buildPlan` is pure. Port it line for line and test it against plans dumped from the TypeScript.
- **Scheduling:** convert plan times to `AVAudioTime` on one shared anchor and use `scheduleSegment(..., at:)`. Segments stream from disk, which removes the web's 10 MB-per-preview memory window.
- **Automation:** AVAudioEngine has no Web Audio style parameter ramps. Version 1 drives gains, EQ and rate from a roughly 100 Hz task against `lastRenderTime`. If zipper noise is audible, move to `AUParameter` ramps.
- **iOS session:** `.playback` category, audio background mode, interruption and route-change handling, Now Playing info. Stop the engine before starting `ApplicationMusicPlayer`.
- **No audio export of mixes** (licensing).

## 5. Analysis

- **Port:** `analyze.ts` plus `dsp/` and `fft.ts` is about 1,150 lines. Use vDSP for FFT and windows and keep the 11,025 Hz target rate.
- **Parity:** run the TypeScript analyzer over the 71-preview evaluation set, dump features, and assert the Swift output within tolerance.
- **Execution:** an actor-backed queue with a `TaskGroup` sized to the performance cores.
- **Full tracks on Mac:** decode in chunks with `AVAudioConverter`. This is new work, not a port: a beat grid with a downbeat, tempo-change tolerance, whole-track key, and an energy curve.
- **Caching:** key by source ID and analyzer version; for files, by size, modified time and a partial hash.
- **Sync:** summary yes, waveform no (store in Caches and regenerate).

## 6. Mac local library

- **What djay does:** it links files and does not copy them ("Adding tracks to djay Pro only links them"), takes drag-and-drop from Finder, and has Auto Import watched folders ([My Collection](https://help.algoriddim.com/user-manual/djay-pro-mac/music-library/my-collection), [Library settings](https://help.algoriddim.com/user-manual/djay-pro-mac/settings/music-library)). One user reports Auto Import doesn't recurse into subfolders.
- **Segue:** sandboxed with `files.user-selected.read-only`. Folders come in by `fileImporter` or drag-and-drop and are stored as security-scoped bookmarks, local to the device and refreshed when stale. Scan recursively, watch with FSEvents, and rescan on launch.
- **Music.app:** the `iTunesLibrary` framework (`ITLibrary`) with `com.apple.security.assets.music.read-only` gives tracks, playlists and file locations. Protected Apple Music downloads can't be decoded; show them as catalog tracks.
- **Formats:** whatever `AVAudioFile` opens (MP3, AAC, ALAC, WAV, AIFF, FLAC).
- **Other devices:** a Mac file track syncs its metadata and analysis; on iPhone it falls back to the Apple preview by ISRC.

## 7. Monetization

- **Products:** StoreKit 2 with no server. One subscription group with monthly ($4.99), six-month and yearly, and a one-week free trial on yearly.
- **Paywall:** `SubscriptionStoreView` with policy links and a visible restore button (`AppStore.sync()`).
- **Entitlement:** `Transaction.currentEntitlements` plus a `Transaction.updates` listener. StoreKit caches on device, so it works offline ([forum](https://developer.apple.com/forums/thread/706450)).
- **Free tier, not a hard paywall.** Guideline 4.5.2 says apps using MusicKit must not require payment for, or indirectly monetize, access to Apple Music ([guidelines](https://developer.apple.com/app-store/review/guidelines/)) (verify wording). Keep search and preview playback free. Sell Segue's own features: unlimited crate (free up to about 30 songs and one set), iCloud sync, megamix, exports, local files. Sync and continuing features also answer 3.1.2(a).
- **Family Sharing:** off at launch; I believe it can't be turned off once enabled (verify).
- **Testing:** a `.storekit` configuration file works in Xcode runs only. TestFlight uses the sandbox, where subscriptions renew daily up to six times ([Apple](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testing-subscriptions-and-in-app-purchases-in-testflight/)).
- **Agreements:** a free upload to TestFlight needs no Paid Apps Agreement. Real App Store Connect products generally won't load in TestFlight until that agreement, with banking and tax, is active (verify). The first subscription is reviewed with an app version.

## 8. Delivery

**Today (honest scope):** a three-platform shell with an icon, with no sync, paywall, analyzer or MusicKit.
- `SegueCore` ported with tests.
- A local store.
- Import of a `.segue.json` backup, so Nick's real crate, links, sets and existing analysis values appear.
- Crate, song detail with links, and Sets views.
- Single-preview playback.

**Pipeline:** copy the Lagoon Air scripts into Segue's own `Tools/release`, without variants and tvOS:
- `xcodegen`, then `xcodebuild archive` with the API key and `-allowProvisioningUpdates`.
- Export signs through Xcode's signed-in Apple Account, because the key is App Manager and not Admin (per `docs/release.md`).
- `altool --validate-app` and `--upload-app`, then `asc.py` for the build wait and the Internal group.
- The key in `~/.appstoreconnect/` is reusable. Keep `ITSAppUsesNonExemptEncryption: false` and `testFlightInternalTestingOnly`.

**Nick by hand:**
1. Create the App Store Connect app record for `com.christoforakis.segue` with iOS and macOS platforms. Check the name "Segue" is free.
2. On the App ID, tick MusicKit under App Services.
3. Enable iCloud/CloudKit and create the container (needed by M2, not today).
4. Check Agreements; start Paid Apps, banking and tax now.
5. Later: subscription group and products, privacy policy and terms URLs, privacy labels.

**Milestones:**

| Milestone | Scope |
|---|---|
| M0 (today) | Shell on internal TestFlight |
| M1 | Editing, Map/Network/Wheel, notes importer, MusicKit search and playlists, analyzer port |
| M2 | Audio engine with audition and megamix; CKSyncEngine on the Development environment, then schema to Production |
| M3 | Onboarding, paywall, free-tier limits, exports |
| M4 | External TestFlight (Beta App Review), then App Store |
| M5 | Mac local files and full-track analysis |
| M6 | Spotify and SoundCloud |

## 9. Top risks

1. **Apple Music terms.** Charging near MusicKit, and beatmatching or crossfading previews, could both draw a rejection. Retire it with the free-tier design, no audio export, and an early external TestFlight submission that includes audition.
2. **Sync data loss or duplicates.** Deterministic IDs, merge unit tests, a two-device soak before the production schema, and automatic local backups.
3. **Irreversible production schema.** The `.v1` container, and schema frozen only at M2.
4. **Analyzer parity.** The golden-file harness comes before any tuning.
5. **Automation quality in the engine.** Spike echo, spinback and filter in week one.
6. **Paid agreement lead time.** Start today.
7. **Spotify gating.** Treat it as optional and confirm quota rules before promising it.
8. **MusicKit differences on macOS.** A one-hour spike on library requests and `ApplicationMusicPlayer`.

## Decisions Nick needs to make

1. Sync stack: GRDB with CKSyncEngine (recommended), or SwiftData + CloudKit (faster to start, duplicates and opaque merges).
2. Free tier with Pro (recommended) or a hard paywall with trial. Whether to add a lifetime option.
3. Six-month and yearly prices, and which plan carries the trial.
4. One link per ordered song pair (enables deterministic link IDs) or several.
5. Bundle ID `com.christoforakis.segue` and the app name, both permanent.
6. Minimum OS 26 (recommended) or 27.
7. Whether today's build is the import-backup shell described, or he would rather wait a few days for editing and MusicKit.
