# Research, 2026-11-15

The reports behind the plan, kept verbatim. They were written while the project was still called Segue and lived at `~/Desktop/Segue`. Read that as `~/Desktop/Starhop`, with the web prototype's files (`src/`, `tools/`, `package.json`) now under `web/`. Where a report and the specs disagree, the specs and docs/decisions.md win: several of these predate decisions (for example the mixing features, the 6-month plan, and a free tier of 50).

| Report | What it covers | By |
|---|---|---|
| architecture.md | Native stack, sync (GRDB plus CKSyncEngine over SwiftData), audio, StoreKit, delivery; written for the earlier mixing plan | Fable advisor |
| licensing.md | What Apple Music, Spotify, SoundCloud and others allow a paid app to do | Fable |
| naming-pricing.md | First name knockout (Segue out) and price benchmarks | Research agent |
| monetization.md | Paywall model, the Apple Music line, pricing, offers, onboarding, growth, year-one expectations | Fable |
| companion-direction.md | Review of the "planning companion, no mixing" direction; mix check design; MVP | Fable advisor |
| naming-v2.md | Second name round (Starhop, Switchyard, Matchcut, ...) | Research agent |
| naming-final.md | Starhop clearance: App Store, US/EU/DE/UK marks, domains, handles, languages | Research agent |
| bpm-key-program.md | How to make BPM/key excellent: sources, consensus, analyzer, targets, djay importer | Fable advisor |
| platform-facts.md | Offer codes, StoreKit views, ShazamKit, MusicKit gaps, CloudKit, privacy manifest, iTunesLibrary, bookmarks | Research agent |

The web analyzer's own evaluation is in `web/tools/analyzer-eval/RESULTS.md`.

Later notes:

| Note | What it covers |
|---|---|
| 2026-11-24-preview-tempo.md | Why Strobe's and Opus's previews read 176 and 89, the tempo error kinds on preview-length audio, and analyzer version 4's floor on weak preview tempos |
