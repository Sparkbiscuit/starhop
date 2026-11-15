<!-- Research report, 2026-11-15. Companion direction review (Fable advisor). Kept verbatim; dated facts may change. -->

## What I'd tell Nick

- **The pivot is right.** It removes the audio engine and the worst licensing exposure. But it drops your one technical moat (real mixing on Mac) and puts you level with Mixgraph and KeyMatch, which already sell scoring and a live mode.
- **Don't lead with the score.** Mixgraph already markets a six-dimension "chemistry score". Your edge is still your own proven transitions; the score should serve that map.
- **"No mixing" does not unlock Spotify.** The block is the access cap, not the mixing ban. Build file, text and screenshot import; skip Spotify sign-in.
- **A free tier of 20 transitions is too low.** The map only looks like something at 40 to 50, and MixTree gives 100 free. Keep 50 and one set, and gate the path-finder, DJ-software exports and sync.
- **Drop the 6-month plan.** At $29.99 a year it has no job. Ship monthly, yearly and a lifetime unlock at launch. Family Sharing on is fine, but it can't be switched off later (from memory, not re-checked).

## 1. Planning companion, no mixing

**Gains**
- The four-deck engine, time-stretch, set mixes and the old M2 and M5 milestones all go.
- Nothing left depends on overlapping or modifying licensed audio.
- "Works beside djay, rekordbox and Serato" is cleaner than "a lesser djay".

**Losses**
- "Hear the transition" was the prototype's magic moment.
- Mac local-file mixing was the only thing competitors couldn't copy quickly.

**Listening that should survive, all free and never in Pro**

| Listening | Verdict |
|---|---|
| One Apple preview, with attribution and an Apple Music link | Keep. It's the clearly licensed use. |
| Full song for Apple Music subscribers, standard controls | Keep. |
| "End of A, then start of B", no overlap | Subscribers and local files only. Previews are a 30-second middle excerpt, so they can't do this honestly. With full songs it's a queue with a seek, which is defensible. Ship in 1.1. |
| Crossfaded preview audition and megamix | Cut. Hardest to defend, and it contradicts the positioning. |
| Spotify playback | None. Playback through the SDK makes it a streaming app, which can't be sold. Link out. |
| SoundCloud playback | None. Its terms bar playback that aggregates SoundCloud with other services. Link out. |

## 2. Spotify and SoundCloud

**Spotify.** I confirmed this on Spotify's quota-modes page today:
- Development mode allows "up to 5 authenticated Spotify users", and the owner needs Premium.
- Extended quota takes "organizations (not individuals)" with "at least 250k MAUs".
- So there is no public Spotify sign-in for you, and tempo and key have been closed to new apps since November 2024.

A pasted playlist link is also out. Resolving it needs the same API, or scraping, which I'd avoid.

**What to build instead, in v1, with no Spotify API:**
- **CSV import.** Exportify still works and reportedly includes ISRC; TuneMyMusic exports too. Match by ISRC against the Apple Music catalog, then fuzzy title and artist, with a review screen for misses.
- **Pasted text.** Your notes parser already does most of this.
- **Screenshot OCR with Vision.** On-device and cheap; add it in 1.1.

Describe it as "import playlists exported from Spotify", not as an integration.

**SoundCloud.** The official docs confirm app keys need Artist Pro. The terms are stricter than the earlier "yellow" rating suggested:
- They allow only "session-based caching", and their definition of content includes metadata. A library that stores and syncs SoundCloud tracks is in tension with that.
- They require credit to the uploader and SoundCloud, with visible backlinks.
- They bar in-app purchases for features SoundCloud already offers.

For v1, let any song carry a pasted URL, stored as the user's own entry with a backlink. Do an API import only after SoundCloud confirms in writing that persistence is fine. The edits and bootlegs DJs find there end up as local files anyway.

## 3. Where BPM and key come from

Use a ladder, highest trust first, and show the source on every value:

1. **The user's DJ software.** rekordbox XML now; Serato and Mixed In Key file tags and Traktor NML later. It matches what the decks will show, and a mismatch there kills trust.
2. **Local files:** tags, then on-device analysis. Fully green. Ship analysis only, in 1.1.
3. **Manual entry and tap tempo.** Always available.
4. **GetSongBPM.** Search results say it's free for commercial use with a mandatory backlink, in the app and on a static web page. The official page returned 403 to me, so read the terms yourself. It's a small service and coverage of German party rap will be patchy.
5. **Preview analysis,** labelled "estimated".

**Rejected sources**
- Deezer: its terms are non-commercial.
- AcousticBrainz: CC0 but frozen in 2022, and it needs a server or a large bundled table.
- Cyanite and similar: enterprise pricing, and they need the audio.

Apple Music's API gives genre, release date, ISRC and duration, but no tempo or key.

**The preview-analysis risk.** Nothing permits it and nothing names it. The realistic downside is a review rejection, not a lawsuit. Without it, though, a user with only Apple Music songs sees blank BPM and key, and first run is dead. So:
- Keep it free, in memory only, off the marketing page and behind a build flag.
- Make it the last rung, so removing it degrades the app without breaking it.
- Describe it plainly in the review notes for the first external TestFlight. That is the cheapest way to get Apple's answer.

## 4. The "can these mix?" check

Call it "Mix check". It has two layers: **Proven** (your saved pair, shown with its rating and never as a score) and **Predicted**.

**Factors**
- **Tempo.** Take the best ratio of ×1, ×2 or ×½ and express it as a pitch change. Full marks up to 2%, falling to about 0.6 at 4%, 0.3 at 6% and zero near 10%. The user sets a maximum pitch, default 6%. Half and double time take a small penalty and a label.
- **Key.** Same key 1.0; adjacent or relative 0.9; +2 or diagonal 0.7; a semitone up 0.6; anything else 0.2. Then try shifting B by one or two semitones, at a 0.1 penalty each, and say so ("works if you drop B a semitone"). Without key lock, add the key drift from the pitch change. Scale the weight by key confidence and halve it for cuts, which matter for party rap and pop.
- **Energy.** Score the change against the intended slope at that point in the set. For a standalone pair, a change within one step is fine.
- **Genre and era.** Apple genres, your tags, release-year gap. Low weight; cross-genre is often the point.
- **Vocals and intro/outro.** Only where real data exists (your tags, rekordbox cues, local analysis). Otherwise leave the factor out. Don't guess.
- **Your graph.** B scores higher if it shares predecessors with songs you already play after A, or if a two-hop bridge exists. A saved reverse pair also counts.

**Combining.** Tempo multiplies, so an impossible tempo can't be rescued. The rest is a weighted mean, starting around key 0.45, energy 0.2, graph 0.2, genre 0.15. Missing factors drop out and the rest renormalise, with a stated basis ("based on tempo and key only").

**Display.** Show bands, not false precision: Proven, Should work, Needs a trick, Hard. Add one plain line: "126 to 128 BPM (+1.6%), 8A to 9A, energy up one."

**Learning without a server.** Fit a small logistic regression on the device: saved pairs weighted by rating as positives, sampled unsaved pairs as weak negatives. Shrink it toward the defaults until about 50 transitions exist. If 40% of your saves break Camelot, the key weight falls. Sync the weights through iCloud.

**Evaluation.** Use `/Users/nichris/Desktop/Segue/DJ notes.segue.json`. Hide 20% of your transitions and measure how often the hidden song lands in the top 10, against a plain Camelot-plus-BPM baseline. If it doesn't beat the baseline, ship the baseline. Then have a few DJ friends rate 50 pairs blind.

## 5. Companion features, ranked by value against effort

1. **DJ-software exports** (rekordbox XML, M3U8 with file paths, set sheet). High value, low effort; it only works for songs imported with paths. Pro.
2. **Apple Music playlist export.** This is your own djay workflow. Keep it free, because it is Apple Music access. Forum reports say MusicKit's playlist-write calls are unavailable on macOS, so use the Apple Music web API there. Create a new playlist each time; editing is unreliable.
3. **Booth mode, manual advance.** Big type, screen kept awake, your proven next songs with notes, and "route to a request" from the current song. Competitors have live modes, so this is table stakes, but yours shows what you have actually played. v1.
4. **Party capture with ShazamKit** (A, then B, saved as "heard, untested"). It's the most differentiating of the six, and it grows the graph. Pitched tracks and edits will often fail. v1.1.
5. **Sharing sets** as a file through the share sheet, with the web prototype as the free viewer. No server, and a modest growth loop. v1.1.
6. **Shazam inside booth mode.** A "Listen" button only; continuous listening in a loud booth with two tracks blending is unreliable. Later.
7. **Shortcuts, then widgets.** Low value. One "add transition" intent is cheap; skip widgets.

## 6. Revised MVP

**v1**
- Library from Apple Music search and playlists, rekordbox XML, pasted text and CSV.
- Transitions with notes, kind and rating.
- Map tree and paths to a request.
- Sets with BPM, key and energy flow.
- Mix check: baseline plus plain explanation.
- Single preview or full-song playback.
- The BPM and key source ladder.
- Exports, manual booth mode, iCloud sync, StoreKit.
- A full JSON backup that is always free.

**Later**
- ShazamKit capture.
- Local-file analysis.
- Serato, Traktor and Engine import.
- Sharing.
- Learned weights.
- Back-to-back listening.
- Network and Wheel views.
- OCR import.
- SoundCloud, if cleared.

**Cut**
- The audio engine, megamix and crossfade audition.
- Spotify sign-in.
- Deezer.
- Beatport outreach.
- Widgets.

## 7. What you haven't raised

- **Cold start is the real risk.** An imported playlist gives songs and no transitions. Import play history from rekordbox and Serato and offer consecutive songs as candidates ("you played A then B on Oct 12, keep it?"). I haven't verified the export formats.
- **DJs prep chains and crates, not linear sets.** A cap of one set matters less than you think. Treat the two-to-four-song chain as a first-class object.
- **Apple artwork and text** "may not be used separately from music playback or managing playlists". Keep play one tap away everywhere, and share song IDs, not artwork.
- **Lapsed subscriptions go read-only, never locked,** and export stays free. DJs are sour on subscriptions.
- **Naming.** "DJ Set Planner" is Mixgraph's exact subtitle. Use something like "DJ Transition Map". Keep djay, rekordbox and Serato out of the name and keywords, and add a non-affiliation line.
- **Validate before the sync work.** Put ten DJs on TestFlight with local-only data first. It's a niche with existing competitors.

I edited no files. The plan at `/Users/nichris/Desktop/Segue/docs/app-plan.md` still describes the mixing version.
