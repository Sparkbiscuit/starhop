# Product

## What Starhop is

A planning companion for whatever DJ app you play in (djay, rekordbox, Serato, Engine). Save the transitions you know work, see where they lead, check whether two songs will work, build sets and chains, and take them to the decks.

It isn't a DJ app: no decks, no beatmatching, no crossfades, no audio export. Nick, 2026-11-15: "We're not trying to make a DJ app... this is a companion to any other DJ app... we're more of a planning app and you can map out transition structures."

**Who it's for:** DJs who prep. College and party DJs like Nick (house, pop, German party rap; djay Pro on Mac and iPhone), and anyone who keeps transition notes in their phone today. Nick's own notes (`DJ notes.segue.json`) are the canonical example of the input.

**The edge.** Competitors (Mixgraph, KeyMatch, FlowSet DJ, MixTree) score songs or suggest sets. Starhop starts from your proven transitions:
- the map of what you've actually played
- the route to a requested song
- booth mode with your own notes
- capturing transitions you hear
- BPM and key you can trust on every song, whatever the source

Nick, 2026-11-15: "Having BPM and key/camelot is a nonnegotiable, no matter how one gets their music... it needs to be incredibly good."

## Release scope

### v1 (the first App Store release)

1. **Library.**
   - Apple Music search, library playlists and pasted Apple Music links.
   - The djay library on Mac, with djay's BPM and key and its play history.
   - rekordbox collection XML (BPM, key, cues, playlists, history).
   - CSV from Spotify exporters (Exportify, TuneMyMusic).
   - Notes text (the web parser).
   - Music files (tags).
   - Starhop and Segue backups.
2. **BPM and key on every song**, with source and confidence, one-tap correction and tap tempo (bpm-key.md).
3. **Transitions:**
   - rating (flames), technique, status, cue points, notes, star
   - mashups as their own kind
4. **Map:** the before/after tree up to four steps around any song (two in M0), and paths to a request (Yen's k-shortest, proven transitions first). A Tree/Network switch shows the whole library as a star chart (the web's Network view; moved into v1 on 2026-11-16).
5. **Mix check:** proven, then predicted bands with a plain reason (mix-check.md).
6. **Sets and chains:**
   - ordered songs with the transition between each pair
   - the energy, BPM and key flow chart
   - "What fits next"
   - longest chain from a song
7. **Listening:**
   - one Apple preview at a time, with an Apple Music link
   - full songs for Apple Music subscribers
   - nothing overlaps
8. **Booth mode** (Pro): big type, screen kept awake; now playing (advanced by hand), proven next songs with notes, and route to a request.
9. **Exports:**
   - an Apple Music playlist, so the set appears in DJ apps that read Apple Music (free)
   - a set sheet, CSV, M3U8 with file paths, rekordbox XML (Pro)
   - a full JSON backup (always free)
10. **Cold start.** djay and rekordbox play history become suggested transitions: "You played A then B on Oct 12. Keep it?"
11. **iCloud sync** across iPhone, iPad and Mac (Pro).
12. **Onboarding, the plans screen and StoreKit** (monetization.md).

### 1.1

- **Shazam capture:** at a party, tap Listen for song A, then song B. The pair saves as "heard". Shazam can miss pitched DJ edits; say so plainly when it does.
- **Screenshot import** (Vision OCR) for playlists from any app.
- **Sharing** a set or chain as a file, with the web version as a free viewer.
- **Back-to-back listening** for subscribers and local files: the end of A, then the start of B, without overlap.
- **Learned mix-check weights**, once evaluation shows they help.

### Later

- The Wheel view from the web (it works; it's just not v1). The Network view moved into v1 on 2026-11-16.
- Serato, Traktor and Engine import.
- A Shazam Listen button in booth mode.
- A SoundCloud API import, only if SoundCloud confirms in writing that storing metadata is fine.
- Widgets and Shortcuts (one "add transition" intent first).

### Cut

- The audio engine, set megamix and crossfaded auditions.
- Spotify sign-in: individual developers are capped at five users, and wider access needs a registered business with 250k monthly users.
- Deezer.
- Beatport streaming outreach.

## Free and Pro

| | Free | Pro |
|---|---|---|
| Apple Music search, import, previews, full songs, playlist export | yes | yes |
| BPM and key on every song, corrections, tap tempo | yes | yes |
| Mix check | yes | yes |
| Map tree | yes | yes |
| Transitions | 20 | unlimited |
| Sets or chains | 1 | unlimited |
| Paths to a request | no | yes |
| Set flow chart | the one set | yes |
| Booth mode | no | yes |
| Set sheet, CSV, M3U8, rekordbox exports | no | yes |
| iCloud sync | no | yes |
| JSON backup and export of everything | yes | yes |

- **Apple Music stays free.** Everything that touches Apple Music is free in every case, by Apple's rules (legal.md). Paywall copy never mentions Apple Music.
- **What counts toward 20:** every saved transition, including ideas and mashups. Unconfirmed history suggestions don't count.
- **Over the limit.** Imports bring everything in. When the library is over the free limits, everything stays visible and playable; the plans screen offers "Keep all N transitions". Free users can edit, rate and delete what they have, but can't add more until they're under the limit or on Pro.
- **Lapsed Pro** works the same way, and never locks data away. Export always works.

## Flows

### First run
1. Three short screens built from real UI: the map, a transition, booth mode.
2. Connect Apple Music (skippable).
3. Bring songs: an Apple Music playlist, djay (Mac), rekordbox XML, notes text, a CSV, or files.
4. The aha moment: the map appears with your first chain, and BPM and key on every song.
5. The plans screen, with "Continue free" clearly visible.

### Everyday
- Open a song, tap "Add next", pick from the list (proven first, then predicted), and rate it.
- Or build a set, and save transitions between rows as you go.

### Gig prep
- Pick the set, check the flow chart, export the Apple Music playlist, then open djay.
- On the night, booth mode on the phone.

### Morning after
An opt-in local notification: "Which transitions worked last night?" opens the set to rate each pair and mark them played.

### Notifications
Local and opt-in only, tied to a set's date, at most two per set:
- "Friday's set: 3 songs have no saved way out."
- The morning-after prompt.

## Success measures

- **First run:** the share of new installs that see their map with at least one chain on day 0.
- **Weekly use:** the share of weekly actives who save or rate a transition.
- **Business:** trial start and trial-to-paid (App Store Connect).
- **Ten DJs on external TestFlight** saying they'd pay, before sync work starts.
