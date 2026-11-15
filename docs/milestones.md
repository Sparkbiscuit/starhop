# Milestones

Each milestone ends with an internal TestFlight build Nick installs on iPhone, iPad and Mac. Agent-day estimates are rough and include tests.

## Before M0: Nick (blocks the upload only)

1. **Register the App ID** `com.christoforakis.starhop` with:
   - iCloud, using the CloudKit container `iCloud.com.christoforakis.starhop`
   - App Services: MusicKit and ShazamKit
2. **Create the App Store Connect app record** "Starhop: DJ Transition Map" for iOS and macOS, with that bundle ID.

Until Nick confirms both, build and run locally without provisioning (HANDOFF.md, "Signing before the App ID exists"). Internal testers are App Store Connect users, so the Internal group covers Nick.

## M0: first build (about 3 agent-days)

Work in this order, committing at each step.

1. **Scaffold** the repo root per spec/architecture.md:
   - project.yml with the M0 entitlements and Info.plist keys listed there; App/; the four packages.
   - StarhopSources and StarhopAnalysis start as empty stubs.
   - Green builds for the `starhop-phone` and `starhop-ipad` simulators and for this Mac, unsigned (HANDOFF.md).
   - A placeholder icon.
2. **Port into StarhopCore,** each with its web tests ported case for case:
   - Camelot (`web/src/lib/camelot.ts`), Graph (`graph.ts`), NotesParser (`notes-parser.ts`, with the fixture `fixtures/nick-notes.ts`)
   - the model types
   - the bundle-import and `replaceTrack` parts of `state.ts`

   Matching and the rest of state come in M1.
3. **StarhopStore:**
   - GRDB schema v1 (spec/data-model.md)
   - repositories
   - the backup importer with the web-to-native field mapping in spec/data-model.md
4. **Screens:**
   - Library list with artwork and BPM/key badges
   - Song page with "Mixes into" and "Comes from"
   - Map tree, before and after, **two steps** (four in M1)
   - Single preview playback (AVPlayer, streamed) with an Apple Music link
   - Import: `fileImporter` and drag and drop accepting `public.json`, then a check that the file's `app` key is `segue` or `starhop`. Don't bundle any library file in the app.
5. **Seed enrichment** (web side, M0 only; internal builds only):
   - Write `web/tools/enrich-seed.ts`. It runs the web analyzer on each song's preview in Node, using `/opt/homebrew/bin/ffmpeg` and following `web/tools/analyzer-eval/fetch.ts`, including its retry for rotated preview URLs.
   - It writes `DJ notes.enriched.segue.json` (bundle version 1, values in `track.analysis`) next to the original. The file is gitignored.
   - The importer stores these values with source `previewEstimate`.
   - This is a deliberate M0 exception to "previews are never cached"; it's derived numbers, not audio, and is removed before external TestFlight.
6. **Release scripts and upload, last.** Adapt Tools/release (docs/release.md). Once Nick has done his two steps, archive and upload to internal TestFlight.

**Check before showing Nick:**
- An importer test asserts 32 songs, 14 transitions and 7 ideas from `DJ notes.segue.json` (or the enriched copy).
- All three destinations build.
- One screenshot per screen per device, looked at.
- `swift test` passes in every package; quote the counts.

**Done when** Nick has AirDropped `DJ notes.enriched.segue.json` to his iPhone (or saved it to iCloud Drive), opened it on iPhone, iPad and Mac, and sees:
- his 32 songs with BPM and key
- his 14 transitions on the map
- previews that play

## M1: the real v1 core (about 15 agent-days)

1. **Apple Music:**
   - authorization, catalog search, library playlists, pasted links
   - full-song playback for subscribers
   - playlist export (check the macOS gap in research/platform-facts.md)
2. **djay importer (Mac).** Headline feature; spec in spec/sources.md and research/bpm-key-program.md section 6:
   - copy the database first, read the analysis index, decode TSAF
   - calibrate the key index
   - history becomes suggested transitions
3. **More imports:** rekordbox XML (with cues and history), CSV (Exportify, TuneMyMusic), notes text with the review screen, music files and tags.
4. **BPM/key:**
   - the source ladder and consensus
   - tag readers
   - the Swift analyzer port, with the parity test
   - preview estimates behind their switch
   - the correction UI and tap tempo
   - Tools/analysis-eval with the CI gate
5. **Mix check:** fixed weights, explanations, and Tools/mixcheck-eval against the baseline.
6. **Editing everywhere**, with the web's undo semantics.
   - Sets and chains: the list, the set page and the flow chart (moved from M0).
   - Map tree to four steps.
   - The XCUITest smoke test.
7. **Paths to a request**, and the longest chain.
8. **Booth mode.**
9. **Exports:** set sheet, CSV, M3U8, rekordbox XML, JSON backup.
10. **First external TestFlight** to about ten DJs, if Nick says yes. Its review notes describe the preview estimates, to get Apple's read early.

## M2: sync and the analyzer jump (about 10 agent-days)

1. CKSyncEngine in the Development environment, with merge unit tests and a two-device soak (Mac and iPhone, airplane-mode scripts). Then deploy the schema to Production.
   - TestFlight builds always use the Production environment, so the soak needs Development builds on Nick's own iPhone and Mac.
   - That's a Nick step: his iPhone registered as a device, and the build installed from Xcode or `devicectl`.
2. The full-track analyzer for local files, and the key reranker and octave classifier (Core ML), against the v1 targets in spec/bpm-key.md.

## M3: business and polish (about 6 agent-days)

1. **StoreKit:**
   - products (spec/monetization.md), with a `.storekit` file for local tests
   - entitlements, gating and the lapsed behaviour
   - offer-code redemption
2. **Onboarding and the plans screen**, with the 3.1.2 checklist.
3. **Copy pass.** Every string in one table for Nick's approval (spec/design.md, Copy).
4. **Store pages:**
   - privacy policy, terms and support pages (Nick decides where they're hosted)
   - App Privacy label, privacy manifest
   - App Store screenshots and two custom product pages
5. **App icon final**, with Nick's eye.

## M4: App Store (about 2 agent-days plus review)

Submit with Nick's yes. Launch at the start of a semester; spring 2027 is the planned window.

## 1.1 (about 15 agent-days)

- Shazam capture
- the community knowledge base, opt-in (spec/bpm-key.md)
- screenshot import
- sharing
- back-to-back listening
- learned mix-check weights
- the CNN key model, if the reranker plateaus
- (Engine DJ import is Later, not 1.1)
