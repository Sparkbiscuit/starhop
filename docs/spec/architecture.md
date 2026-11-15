# Architecture

## Platforms and project

- **One SwiftUI multiplatform app target** for iPhone, iPad and Mac: native macOS, not Catalyst. Same shape as Lagoon Air (`/Users/nichris/Desktop/Lagoon Air/project.yml`).
- **Minimum** iOS, iPadOS and macOS 26.0. Built with Xcode 27.2 and XcodeGen 2.46 on this Mac.
- **Swift 6** language mode with strict concurrency complete, string catalogs, and `ENABLE_USER_SCRIPT_SANDBOXING`.
- **Team** 8G2SF9YU87 (Nick's individual membership), automatic signing.
- **Bundle ID** `com.christoforakis.starhop` (permanent once registered). Tests are `.tests`.

### project.yml specifics
Copy Lagoon Air's shape, with:
- `supportedDestinations: [iOS, macOS]`
- `TARGETED_DEVICE_FAMILY: "1,2"`
- `SUPPORTS_MACCATALYST: NO`
- `SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD: NO`
- `CODE_SIGN_IDENTITY: Apple Development`
- `MARKETING_VERSION: "0.1.0"`
- `DEVELOPMENT_TEAM: 8G2SF9YU87`
- the deployment targets at 26.0

**Info.plist keys:**
- `CFBundleDisplayName: Starhop`
- `LSApplicationCategoryType: public.app-category.music`
- `ITSAppUsesNonExemptEncryption: false`
- `UILaunchScreen`
- all four iPad orientations
- From M1: `NSAppleMusicUsageDescription`. From 1.1: `NSMicrophoneUsageDescription`.

### Entitlements by milestone
| Milestone | Entitlements |
|---|---|
| M0 | macOS only: App Sandbox, outgoing network (`com.apple.security.network.client`), `com.apple.security.files.user-selected.read-only`, plus the hardened runtime. Follow Lagoon Air's `ENABLE_APP_SANDBOX[sdk=macosx*]` pattern. Nothing else: no iCloud, because that needs a provisioning profile and so the App ID |
| M1 | add `com.apple.security.assets.music.read-only` (Mac; Music.app library and ~/Music/djay). MusicKit is an App Service on the App ID, not an entitlement |
| M2 | add iCloud with CloudKit (container `iCloud.com.christoforakis.starhop`), and Remote notifications for CKSyncEngine |
| 1.1 | add `com.apple.security.device.microphone` (Mac) for Shazam capture |

### Layout of the repo root (`/Users/nichris/Desktop/Starhop`)

```
project.yml          XcodeGen spec (the .xcodeproj, Info.plist and entitlements are generated and gitignored)
App/                 the SwiftUI app: StarhopApp.swift, Features/, Components/, Resources/ (Assets, Localizable.xcstrings, AppIcon.icon)
Packages/
  StarhopCore/       model, Camelot, graph and paths (Yen), notes parser, catalog matching, mix check, exports. Pure Swift, no Apple frameworks beyond Foundation
  StarhopStore/      GRDB database, migrations, repositories, CKSyncEngine sync, backups (.starhop.json)
  StarhopSources/    Apple Music (MusicKit), djay library (Mac), rekordbox XML, CSV, notes text, files and tags, iTunesLibrary (Mac), GetSongBPM, ShazamKit (1.1)
  StarhopAnalysis/   BPM, key and energy from audio (the web analyzer ported, then improved; see bpm-key.md)
Tools/
  release/           archive and internal TestFlight upload, adapted from Lagoon Air
  analysis-eval/     the BPM/key evaluation harness and ground truth
  mixcheck-eval/     the mix check's hold-out evaluation
web/                 the web prototype (Vite + React), still live at christoforakis.com/segue
docs/                plans, specs, research, decisions
```

## Porting from the web

The web prototype's logic is tested and settled. Port it first and keep its tests: each vitest suite becomes a Swift Testing suite with the same cases.

| Web file | Swift home | Notes |
|---|---|---|
| `web/src/lib/camelot.ts` (+ test) | StarhopCore/Camelot | Key math, notation, relations, tempo relation |
| `web/src/lib/graph.ts` (+ test) | StarhopCore/Graph | Tree building, hops to target, Yen's k-shortest paths, longest chain, components |
| `web/src/lib/notes-parser.ts` (+ test, fixture `fixtures/nick-notes.ts`) | StarhopCore/NotesParser | Nick's four real notes are the fixture |
| `web/src/lib/match.ts` (+ test) | StarhopCore/Matching | Scoring catalog candidates against note text |
| `web/src/lib/state.ts` (+ test) | StarhopStore | Actions, undo semantics (restore only what an action removed), re-import never overwrites edits |
| `web/src/lib/export.ts` | StarhopCore/Exports | Text, CSV, M3U8; add rekordbox XML |
| `web/src/lib/audio/analyze.ts`, `dsp/`, `fft.ts` | StarhopAnalysis | Port on Accelerate (vDSP), with a parity test against the TypeScript output on the evaluation set |
| `web/src/lib/resolve.ts`, `itunes.ts` | StarhopSources | Resolving notes against the catalog; artist-lookup fallback |

The web's UI (`web/src/views`, `panels`, `styles/app.css`) is the visual reference; see design.md.

## Concurrency and state

- **UI:** `@Observable` models on the main actor.
- **Database:** one GRDB `DatabasePool`, shared directly. It's already thread-safe, so it needs no wrapping actor.
- **Actors:** the sync engine and the analysis queue.
- **Reads** go through GRDB `ValueObservation`, so views update when sync lands changes.
- **Undo** follows the web's semantics: each destructive action registers a restore that puts back only what it removed. Use `UndoManager` per window on Mac.

## Persistence and iCloud sync

See data-model.md.
- **Database:** GRDB.swift from 7.0.0 through SwiftPM (MIT licence; the one third-party dependency, chosen over raw SQLite for migrations and observation). Commit `Package.resolved`.
- **Sync:** CKSyncEngine in a custom zone of the private database, container `iCloud.com.christoforakis.starhop`.
- **Schema timing:** stays in the CloudKit Development environment until the two-device soak in M2 passes, then deploys to Production. TestFlight and App Store builds use Production, and Production is add-only.
- **Shared knowledge base:** a separate public-database record type, if approved (bpm-key.md).

## Playback

- **Previews:** AVPlayer streaming the preview URL. Never downloaded, cached or written to disk, and always shown with an Apple Music link.
- **Full songs** for Apple Music subscribers: ApplicationMusicPlayer. Stop any preview first.
- **Not used:** AVAudioEngine and decks. Starhop doesn't mix.
- **iOS audio session:** `.playback` while something plays; Now Playing info for full songs.

## Testing

- **Packages:** Swift Testing, run with `swift test --package-path Packages/<name>` per package. Port every web test.
- **Strings:** packages return values, never user-facing text. The app formats everything from `Localizable.xcstrings`.
- **The app:** a small XCUITest smoke test (launch, import the notes file, open a song, open a set) on `starhop-phone`, starting in M1.
- **Simulators.** This Mac is shared with Lagoon Air's crew, which runs a simulator pool and a foreman that shuts down simulators it doesn't recognize.
  - Name yours `starhop-phone` and `starhop-ipad`, boot at most two, reuse them, and shut them down when done.
  - Never create-and-delete simulators; Nick's SSD writes matter.
  - Never touch simulators named for Lagoon Air, Meds or Filuma.
- **Stopping processes:** only ones you started, by PID. Never `pkill -f`.
- **Evaluation gates:** `Tools/analysis-eval` and `Tools/mixcheck-eval` record their last scores, and a drop fails the test run.

## Release

- **Lagoon Air's pipeline, adapted** (`/Users/nichris/Desktop/Lagoon Air/Tools/release/`, `docs/release.md`), without variants, tvOS, ad hoc or Game Center:
  1. `xcodegen generate`
  2. `xcodebuild archive` with the App Store Connect key and `-allowProvisioningUpdates`
  3. export
  4. `altool --validate-app`, then `--upload-app`
  5. wait for processing, then put the build in the Internal group
- **Build number:** the commit count. Marketing version: `MARKETING_VERSION` in project.yml.
- **Signing.** The archive signs through the API key. The export signs through the Apple Account Xcode is signed in to (Nick): the key has the App Manager role, which can't use cloud-managed distribution certificates.
- **Encryption:** `ITSAppUsesNonExemptEncryption` is NO in project.yml.
- **Internal TestFlight only.** Exports carry `testFlightInternalTestingOnly` until Nick says yes to external testing. Nick said yes to Claude uploading internal builds of this app (2026-11-15).
- **Keys.** Only the release scripts touch the App Store Connect key in `~/.appstoreconnect`. Nothing else reads, prints or commits that folder.

## Privacy manifest

`PrivacyInfo.xcprivacy` declares the required-reason APIs used. Expect at least:
- UserDefaults (app's own defaults)
- file timestamps (folder scans)
- disk space (none expected)

List them in `Tools/release/privacy-uses.json`. Here it's a list only: Lagoon Air enforces its copy with a landing test, and nothing checks this one until such a test is ported. The App Privacy label is in legal.md.
