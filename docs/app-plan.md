# App plan, v2

Updated 2026-11-15 after Nick's call to make this a planning companion with no mixing. Research behind it is in `docs/research/`. The earlier mixing-app plan is in this file's git history.

## Direction

A planning companion for whatever DJ app you play in. Save the transitions you know work, see where they lead, check whether two songs will work, build sets, and take them to djay, rekordbox or Serato.

It isn't a DJ app: no decks, no beatmatching, no crossfades. That removes the audio engine and the riskiest licensing questions. It also gives up the one feature competitors couldn't copy quickly (real mixing from local files), so the edge has to come from your own proven transitions: the map of what you've actually played, the path to a requested song, booth mode, and capture.

**Competitors:**
- Mixgraph (MWM): AI set builder, a "chemistry score", live mode.
- KeyMatch: harmonic sets.
- FlowSet DJ.
- MixTree (web).

Mixgraph and KeyMatch already sell scoring, so the score serves the map and doesn't lead the pitch.

## Name

Plain "Segue" is out: an app has that exact name, and the live mark SEGUE EDITOR covers audio-transition software. Round two shortlist, all checked against the App Store (US, GB, DE), live US marks and domains:

1. **Starhop:** stargazers find a faint star by hopping from bright ones they know; that's the path to a requested song, and the network view already looks like a star chart.
2. **Switchyard:** rail cars switched onto the right line; there are unrelated SWITCHYARD marks in class 9, so it needs a lawyer's look.
3. **Matchcut:** in film, a match cut works because both shots share a shape.
4. **Nightbus:** a route through the night, one stop per song.
5. **Tracklayer:** rail crews lay track, DJs lay tracks.

Subtitle "DJ Transition Map" (Mixgraph's is "DJ Set Planner"). Before filing, run EUIPO and DPMA on the pick. The bundle ID follows the name. Creating the App Store Connect record reserves it.

## v1

- **Library.**
  - Apple Music search and library playlists.
  - rekordbox collection XML (BPM, key, cues and play history).
  - Pasted notes (the web parser).
  - CSV, which covers Spotify playlists exported with Exportify or TuneMyMusic, matched by ISRC then title and artist.
  - Music files on Mac, iPhone and iPad (tags only in v1).
- **Transitions.** Notes, technique, rating and status. Two- to four-song chains are first-class, because DJs prep chains, not only full sets.
- **Map.** The before/after tree around any song, and paths to a request.
- **Mix check** (see below).
- **Sets.** BPM, key and energy flow.
- **Listening.**
  - One Apple preview at a time, with attribution and an Apple Music link.
  - Full songs for Apple Music subscribers.
  - Nothing overlaps.
- **Booth mode.** Big type, screen kept awake. Shows what's playing (advanced by hand), your proven next songs with your notes, and the route to a request from here.
- **Exports.**
  - An Apple Music playlist, so the set shows up in DJ apps that read Apple Music.
  - rekordbox XML and M3U8 with file paths (for songs that came with paths).
  - A printable set sheet, CSV.
  - A full JSON backup.
- **Cold start.** rekordbox play history becomes suggested transitions: "You played A then B on Oct 12. Keep it?"
- **iCloud sync** across iPhone, iPad and Mac.

**1.1:**
- ShazamKit capture: hear a transition at a party, identify song A then song B, saved as "heard, untested".
- On-device analysis of local files.
- Screenshot import with Vision OCR.
- Sharing a set as a file, with the web version as a free viewer.
- Back-to-back listening for subscribers (end of A, then start of B).

**Later:**
- Learned mix-check weights.
- Network and Wheel views.
- Serato, Traktor and Engine import.
- SoundCloud API import, if SoundCloud confirms in writing that stored metadata is fine.
- A Shazam "Listen" button in booth mode.

**Cut:**
- The audio engine, set megamix and crossfaded auditions.
- Spotify sign-in.
- Deezer.
- Beatport outreach.
- Widgets.

## Music services

| Service | v1 | Why |
|---|---|---|
| Apple Music | search, playlists, single previews, full songs for subscribers, playlist export | Licensed through MusicKit. All of it stays free (guideline 4.5.2) |
| Spotify | CSV import from an exported playlist, linking out | Sign-in is capped at 5 users for individual developers; wider access needs a registered business with 250k monthly users. No mixing doesn't change that |
| SoundCloud | a SoundCloud link stored on any song, linking out | API keys need Artist Pro, and the terms only allow session caching of content, metadata included. Ask SoundCloud before building an import |
| Local files | tags in v1, analysis in 1.1 | Fully allowed |

## BPM and key, best source first

Every value shows where it came from.

1. **Your DJ software's analysis** (rekordbox XML now; Serato and Mixed In Key tags later). It matches what the decks will show.
2. **Local files:** tags, then on-device analysis.
3. **Manual entry and tap tempo.**
4. **GetSongBPM,** free with a required backlink. Its terms for a paid app still need reading; coverage of German party rap may be thin.
5. **An estimate from the Apple preview,** labelled "estimated".

That last one is the gray area. Nothing allows analyzing previews and nothing names it; the realistic downside is a review rejection. Without it, someone with only Apple Music songs sees blank BPM and key and the first run falls flat. So:
- It stays free, runs in memory only, and is never marketed.
- It sits behind a switch, so removing it degrades the app rather than breaking it.
- We describe it in the review notes for the first external TestFlight, which is the cheapest way to get Apple's answer.

## Mix check

**Two layers.**
- **Proven:** a pair you've saved, shown with your rating and never scored.
- **Predicted:** shown as a band (Should work, Needs a trick, Hard) with one plain line, e.g. "126 to 128 BPM (+1.6%), 8A to 9A, energy up one."

**Tempo** is a gate: an impossible tempo can't be rescued. The best of ×1, ×2 or ×½ is expressed as a pitch change against the DJ's maximum (default 6%).

**The rest is a weighted mean:**

| Factor | Starting weight | How it's scored |
|---|---|---|
| Key | 0.45 | Camelot, plus "works if you drop B a semitone", weighted by key confidence, and halved for cuts |
| Energy | 0.2 | The change against the set's intended slope at that point |
| Your graph | 0.2 | B shares predecessors with songs you already play after A, or a two-song bridge exists |
| Genre and era | 0.15 | Low weight, because cross-genre is often the point |

Missing factors drop out, and the score says what it was based on.

**Learning.** A small model on the device learns from your rated transitions: if 40% of your saves break Camelot, the key weight falls. Until about 50 transitions exist, it leans on the defaults. The weights sync through iCloud.

**Evaluation.** Hide 20% of Nick's own transitions and check that the hidden song lands in the top 10 more often than with plain Camelot plus BPM. If it doesn't, ship plain Camelot plus BPM. No "AI" claims anywhere.

## Business model

**Free:**
- every Apple Music feature
- BPM and Camelot everywhere
- the basic mix check
- the map tree
- 20 transitions and one set
- Apple Music playlist export
- the JSON backup

**Pro:**
- unlimited transitions and sets
- paths to a request
- set flow
- booth mode
- DJ-software exports
- iCloud sync

A lapsed subscription goes read-only with export still free, never locked.

**Prices:**

| Plan | Price | Notes |
|---|---|---|
| Monthly | $4.99 | |
| Yearly | $29.99 | 14-day free trial; pre-selected, shown per month |
| Lifetime | $79.99 | |

Both reviews recommended dropping the 6-month plan: at $19.99 it's beaten by the yearly plan, and an offer code does the semester job better. Family Sharing is on; Apple says that can't be undone. Enrol in the Small Business Program for the 15% rate.

**Onboarding.**
1. Three screens built from the real UI.
2. Connect Apple Music (skippable).
3. Bring songs.
4. Your map appears.
5. The plans screen with "Continue free".

If an import goes over 20 transitions, the whole map shows first, then "Keep all 143 transitions" makes the pitch. Later prompts are contextual: the 21st transition, a second set, paths, export, sync.

The paywall uses Apple's subscription view, with restore and terms and privacy links in view. No third-party paywall SDK at launch.

**Growth.**
- Offer codes for college DJ clubs, DJ schools and creators, which also count where people came from without tracking.
- Short videos of "path from this song to that request".
- The web version with an App Store banner.
- Two custom product pages (transitions, harmonic mixing).
- Launch at the start of a semester.

**Expectations, year one, after Apple's 15%:**

| Case | Downloads | Net |
|---|---|---|
| Low | 1,500 | about $500 |
| Base | 5,000 | about $3,400 |
| High | 15,000 | about $17,000 |

Yearly renewals land in year two.

## Stack

- One SwiftUI app for iPhone, iPad and Mac. Minimum OS 26. XcodeGen, Swift 6.
- **Packages:**
  - `Core`: model, Camelot, graph and paths, notes parser, matching, mix check.
  - `Store`: GRDB plus CKSyncEngine.
  - `Sources`: Apple Music, rekordbox, CSV, files.
  - `Analysis`: local files, 1.1.
- **Playback:** AVPlayer for previews and ApplicationMusicPlayer for full songs. No audio engine.
- **Sync:**
  - Records are named by stable song IDs, so two devices converge.
  - Each set syncs as one document.
  - Fields are additive once in production.
  - Everything works without an iCloud account.
- **Release:** Lagoon Air's scripts adapted (XcodeGen, archive with the App Store Connect key, upload, internal group).

## Milestones

| | Scope |
|---|---|
| M0 | Local-only build: import (backup, rekordbox, Apple Music), transitions, map tree, sets, preview playback. Internal TestFlight, then external to about ten DJs (Beta App Review, usually a day or two) |
| M1 | Mix check, booth mode, exports, notes and CSV import, play-history suggestions |
| M2 | iCloud sync, a two-device soak, then the production schema |
| M3 | Onboarding, plans screen and limits, StoreKit, terms and privacy pages, privacy labels, product pages |
| M4 | App Store release |
| 1.1 | ShazamKit capture, local-file analysis, screenshot import, sharing |

## Nick's list

1. **Pick the name.** Then the App Store Connect record and bundle ID, MusicKit (and later iCloud) on the App ID.
2. **Enrol in the App Store Small Business Program.**
3. **Line up about ten DJs** for external TestFlight.
4. **Optional:** a lawyer's look and EU/German marks on the final name, and its domain.

## Open decisions

1. The name.
2. Drop the 6-month plan and add lifetime at launch.
3. Free tier at 20 transitions (Nick's call; the monetization review agrees if Pro features carry the conversion) or 50 (the product review, so the map looks like something).
4. The preview estimate as the last BPM/key fallback, yes or no.
5. Booth mode in Pro or free.
6. Student offer: three months free, or 50% off the first year.
7. Launch window: spring semester 2027.
