# Native app plan

Working name: Segue (the store name will change; see Name). Written 2026-11-15 from three research reports in `docs/research/` (architecture by the Fable advisor, music-service licensing, name and pricing). The web prototype stays live at christoforakis.com/segue.

## The product

**Plan with any music service. Hear and mix for real with your own files.** Save the transitions you know, see every path they make, build sets, and take them to the decks. Free to plan; Pro for unlimited transitions and sets, iCloud sync, mixes and local files.

### What the research changed

- **The name.** "Segue" is taken on the App Store (an app with that exact name), and a live US trademark, SEGUE EDITOR, covers software for audio transitions. Segue can stay the internal codename and the bundle ID; the store name has to be new.
- **The paywall can't sell Apple Music.** Apple's license (DPLA 3.3.6(D)) and App Review 4.5.2: "do not require payment for or indirectly monetize access to the Apple Music service." Search, library import and playback stay free; Pro sells Segue's own features.
- **Full Apple Music songs can't be mixed.** They're DRM and play outside the app's audio graph. rekordbox, Serato and djay mix Apple Music through private partner deals (Mar 2025) with no public program.
- **Spotify is a personal-only extra.** Its policy bans mixing, overlapping and analyzing Spotify content, new apps lost audio features in 2024, and since Feb–Mar 2026 an individual developer is capped at five users. Playlist metadata import is allowed on paper.
- **SoundCloud is metadata only.** API keys are self-serve again (May 2026) but need Artist Pro. Importing likes and playlists with attribution is allowed; streaming into a mixer isn't.
- **Previews are a gray area.** Apple's 30-second previews are fine to play one at a time with attribution. Nothing grants analyzing or beatmatching them, and a preview megamix is the hardest feature to defend. Keep preview audition and analysis free and switchable, never part of Pro, and never cache the audio.
- **Local files are fully green:** analysis, real two-deck mixing, EQ and time-stretch.
- **There is competition.** Mixgraph (MWM; an AI set builder, a chemistry scorer and a live mode), KeyMatch (harmonic sets), FlowSet DJ and MixTree (web). Segue's edge is that it's built on **your** proven transitions: a map of what you've played, paths to a requested song, notes-speed capture, iCloud on every device, and real mixing from your files on Mac and iPad. No AI suggestions.

## Platforms and stack

- **Target.** One SwiftUI multiplatform target for iPhone, iPad and Mac (native macOS, not Catalyst). Minimum iOS, iPadOS and macOS 26.
- **Project.** XcodeGen and Swift 6, the same shape as Lagoon Air.
- **Packages:**
  - `SegueCore`: model, Camelot, graph and paths, notes parser, matching, exports.
  - `SegueAnalysis`: DSP on Accelerate.
  - `SegueAudio`: plan builder and engine.
  - `SegueStore`: database and sync.
  - `SegueSources`: music sources.
- **Port order.** The tested TypeScript logic goes first, each piece with the same test cases ported alongside: parser, key math, graph, matching, set exports and the mix planner.
- **Analyzer port.** Checked against the 71-preview evaluation set: the Swift output must match the TypeScript within tolerance before any tuning.

## iCloud sync

**Recommended: a local SQLite database (GRDB) with CKSyncEngine, in a custom zone of the private database.** Not SwiftData's automatic CloudKit sync: it forbids unique constraints, so the same song added offline on two devices becomes two records, and its merges are opaque.

- **Record names are the song's stable ID** (`am:<Apple ID>`, ISRC, or a file fingerprint), so two devices converge on one song. A clash arrives as a conflict that the app merges field by field (newer edit wins, tags union, higher rating kept).
- **Transitions** get a deterministic ID from their two songs and kind. **Sets** sync as one document each, so their order can't scramble.
- **What syncs:** analysis summaries (BPM, key, runners-up, energy, beat phase, analyzer version) and manual overrides.
- **What doesn't:** waveforms, audio, preview files, folder bookmarks.
- **Schema changes are additive only once in production.** CloudKit stays out of the first TestFlight builds; the schema is frozen at M2, after a two-device soak test.
- **No iCloud account still works.** The app runs fully local and shows a quiet status row; signing out asks before removing anything.

## Music sources

| Source | Plan (metadata) | Listen | Analyze / mix | When |
|---|---|---|---|---|
| Apple Music (native MusicKit, no token to manage) | search, library playlists, playlist export | full songs, one at a time | no | M1 |
| Apple previews | n/a | one at a time, with attribution | gray: free, switchable, never cached | M1 |
| Local files: Mac folders and Music.app library; iPhone and iPad via Files | yes | yes | yes: full-track analysis, real mixing | M5 |
| rekordbox collection XML | with its BPM, key and cues | n/a | n/a | M1 |
| SoundCloud | likes and playlists, attributed | link out | no | M6 |
| Spotify | your own playlists, personal use (5-user cap) | link out | banned | M6, optional |
| Beatport / Beatsource streaming | partner deal by email | | | after launch |

Songs carry several source references (Apple ID, ISRC, Spotify ID, file fingerprint); ISRC joins them. A song from a Mac file shows on iPhone with its analysis and falls back to the Apple preview.

**Key and BPM without local files.** Analysis of previews runs in memory, keeps only the numbers and never stores audio. GetSongBPM's API is a possible licensed fallback; it's free with a required backlink, and its terms for paid apps need confirming. rekordbox import brings the DJ software's own analysis. Manual override and tap tempo are always there.

## Audio

- **Engine.** AVAudioEngine with four decks: player, varispeed (optional key lock with time-pitch), three-band EQ with high- and low-pass filters, and an echo send. Sample-accurate scheduling from the ported mix planner, background audio, Now Playing, and interruption handling.
- **Local files.** Full-length transitions at the cue points saved on each link (the web app records them but can't use them), and set mixes that play like a real run-through.
- **Previews.** The two-song audition, free.
- **Full Apple Music songs.** A plain "play the whole song" player.
- **No recording or exporting of audio, ever.**

## Mac library, the djay way

- **Linked, not copied.** Folders are added once and watched (security-scoped bookmarks, a recursive scan, file-system events, a rescan at launch), plus drag and drop.
- **Music.app library.** Read through the iTunesLibrary framework. Protected Apple Music downloads show as catalog songs.
- **Full-track analysis:** beat grid with downbeats, whole-track key, an energy curve, and suggested mix-in and mix-out points.
- **Formats:** MP3, AAC, ALAC, WAV, AIFF, FLAC.

## Business model

- **Free:**
  - crate, analysis, preview audition
  - Apple Music search, import, playback and playlist export
  - up to 50 transitions and one set
- **Pro:**
  - unlimited transitions and sets
  - the path-finder
  - local-file mixing and set mixes
  - exports (set sheet, CSV, rekordbox)
  - iCloud sync

  Sync and continuing analysis are the "ongoing value" Apple asks of subscriptions (3.1.2).

**Prices:**

| Plan | Price | Per month | Trial |
|---|---|---|---|
| Monthly | $4.99 | $4.99 | none |
| 6 months | $19.99 | about $3.33 | 2 weeks |
| Yearly | $29.99 | about $2.50 | 2 weeks |

A lifetime unlock around $79.99 can come later.

**How that compares:**
- MixTree: $3.99–$7.99 a month, billed yearly.
- KeyMatch: $5.99 a month or $49.99 a year.
- djay Pro: $6.99 a month or $49.99 a year.
- Mixgraph Pro: $9.99 a month or $69.99 a year.

The yearly plan undercuts every direct peer and stays under $30 for student DJs.

**StoreKit 2:**
- `SubscriptionStoreView`
- a visible Restore
- entitlements that work offline
- a `.storekit` file for local testing, and the sandbox in TestFlight
- Family Sharing off at launch (to decide; it may not be reversible)

## First run

1. Three short welcome screens built from the real UI: the map, a transition, a set.
2. Connect Apple Music, which can be skipped.
3. Bring your songs: paste notes, pick an Apple Music playlist, open a rekordbox XML, or (Mac) choose a music folder.
4. The first moment: your map appears with your first chain, and you hear one transition.
5. The plans screen with **Continue free** clearly offered (the free tier isn't optional for us; see Apple Music above).

## Milestones

| | Scope | Needs from Nick |
|---|---|---|
| **M0, today** | Internal TestFlight on iPhone, iPad and Mac. Opens a `.segue.json` (your notes and the web library), with Crate, song detail with transitions, Sets, and single-preview playback. No sync, paywall or analyzer yet | Name, app record, yes to uploads |
| M1 | Editing everywhere, Map, Network, Wheel, notes importer, MusicKit search and playlists, rekordbox import, the analyzer port with parity tests | MusicKit checkbox on the App ID |
| M2 | Audio engine (audition, set mixes from previews and files), CKSyncEngine in development, a two-device soak, then the production schema | iCloud capability and container |
| M3 | First run, plans screen, free-tier limits, exports, privacy policy and support pages, App Privacy labels | Paid Apps Agreement, tax, banking; products approved |
| M4 | External TestFlight (Beta App Review is the first outside read on the preview features), then App Store submission | Screenshots sign-off, submit |
| M5 | Mac local library, full-track analysis, real mixing from files | |
| M6 | SoundCloud metadata, Spotify playlists for personal use, Beatport/Beatsource outreach | Artist Pro and Spotify dev accounts if wanted |

**Pipeline.** Copy Lagoon Air's release scripts (XcodeGen, then archive with the App Store Connect key and automatic signing, upload, then add the build to the internal group), minus variants and tvOS. Internal TestFlight needs no App Review.

## What only Nick can do

1. **Name.** Pick one; creating the App Store Connect record reserves it.
2. **App Store Connect app record**, iOS and macOS, bundle ID `com.christoforakis.segue` (invisible to users, so the codename is fine). Add the testers.
3. **Say yes to Claude uploading internal TestFlight builds for this app** (the Lagoon Air yes doesn't carry over).
4. **Start the Paid Apps Agreement, tax and banking now.** They're slow, and subscriptions can't be sold or fully tested without them.
5. **For M1:** tick MusicKit under App Services on the App ID. **For M2:** add iCloud with a CloudKit container.
6. **Web version:** make a permanent MusicKit key later and revoke the temporary one; the web's Apple Music stops when the temporary key is revoked.
7. **Optional:** the domain for the chosen name (blendpath.app was open); a lawyer's read only if a Segue-based name is chosen.

## Risks

1. **Apple Music rules.** Keep Apple Music out of Pro, never cache audio, make preview features switchable, and get an early outside read through Beta App Review.
2. **Sync losing or duplicating data.** Stable IDs, merge unit tests, automatic local backups, and a two-device soak before the production schema.
3. **Production schema is one-way.** CloudKit stays out until M2, and the container is versioned.
4. **Analyzer drift in the port.** The parity harness comes before tuning.
5. **Engine automation glitches.** Spike echo, spinback and filter in M2's first days.
6. **Agreement lead time.** Start today.
7. **Crowded category.** Lead with the personal transition map, iCloud everywhere and real Mac mixing.

## Decisions (recommendation first)

1. **Store name:** Blendpath ("Blendpath: DJ Set Planner"), or Mixladder, Mixroute, or a name you bring.
2. **Prices:** $4.99 / $19.99 / $29.99, a 2-week trial on 6-month and yearly, free tier at 50 transitions and one set.
3. **Preview audition and analysis in the app:** keep them free and switchable, or leave them out of the native app.
4. **Sync:** GRDB with CKSyncEngine, or SwiftData with CloudKit (faster to start, with the duplicate and merge problems above).
5. **Minimum OS:** 26, or 27.
6. **TestFlight today with M0's scope:** yes or no.
7. **Family Sharing:** off at launch, or on.
