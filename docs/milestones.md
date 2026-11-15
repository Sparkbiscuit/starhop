# Milestones

Each milestone ends with an internal TestFlight build Nick installs on iPhone, iPad and Mac. Agent-day estimates are rough and include tests.

## Before M0: Nick (blocking)

1. **Register the App ID** `com.christoforakis.starhop` with:
   - iCloud, using the CloudKit container `iCloud.com.christoforakis.starhop`
   - App Services: MusicKit and ShazamKit
2. **Create the App Store Connect app record** "Starhop: DJ Transition Map" for iOS and macOS, with that bundle ID.
3. Nothing else. Internal TestFlight testers are App Store Connect users, so the Internal group covers Nick.

## M0: first build (about 2 agent-days)

1. **Scaffold** the repo root per spec/architecture.md:
   - project.yml, App/, the four packages, Tools/release/ adapted from Lagoon Air
   - builds for an iPhone simulator, an iPad simulator and the Mac
   - a placeholder icon
2. **Port** Camelot, Graph and NotesParser into StarhopCore with their web tests (web/src/lib/*.test.ts). All tests pass.
3. **StarhopStore:**
   - GRDB schema v1 (spec/data-model.md)
   - repositories
   - the `.segue.json` and `.starhop.json` importer
4. **Screens:**
   - Library list with artwork and BPM/key badges
   - Song page with "Mixes into" and "Comes from"
   - Map tree (before and after, two steps)
   - Sets list and set page
   - Single preview playback (AVPlayer), with an Apple Music link
5. **Seed data.** `DJ notes.segue.json` has no BPM or key. For M0 only, write `web/tools/enrich-seed.ts`: it runs the web analyzer on each song's preview in Node, writes the values into a copy marked source "preview estimate", and puts that copy beside the original.
6. **Upload** to internal TestFlight.

**Done when** Nick opens the enriched notes file on iPhone, iPad and Mac and sees:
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
7. **Paths to a request**, and the longest chain.
8. **Booth mode.**
9. **Exports:** set sheet, CSV, M3U8, rekordbox XML, JSON backup.
10. **First external TestFlight** to about ten DJs, if Nick says yes. Its review notes describe the preview estimates, to get Apple's read early.

## M2: sync and the analyzer jump (about 10 agent-days)

1. CKSyncEngine in the Development environment, with merge unit tests and a two-device soak (Mac and iPhone, airplane-mode scripts). Then deploy the schema to Production.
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
- Engine DJ import
- the CNN key model, if the reranker plateaus
