# The video: App Previews, the trailer and their music

Written 2026-11-28 by the art director, from Nick's brief (20:20): music, made in code or royalty free; come in on a fun, calm song, introduce the app, transition into an upbeat one, and cut everything on the beat. This replaces the silent 25-second preview in visual-system.md and screenshots.md. Their captions, frame rules, demo library and canvases still hold, except that the preview now has music.

## The idea: the video is a transition

The music is two songs from the demo library, made for real: **Say It Slower** (Ava Merriden, Pop, 120 BPM, 4B) and **Cherry Lights** (Pia Novak, Dance Pop, 124 BPM, 5B). The library already holds a transition between them: an echo out, rated 3 flames, with the note "Echo out the last line." That is the transition the music uses.

So the video's hinge is one frame. Booth shows *Now: Say It Slower, Up Next: Cherry Lights*, the calm song throws its last line into an echo, and on the downbeat where Cherry Lights drops, Mixed In fires and the hop arc carries Now to Cherry Lights. The viewer hears the app's own advice being taken. Everything before that is calm and introduces the map; everything after it is fast and runs through the app.

Why this pair, not Paper Lanterns into Golden Mile: that pair goes down in tempo (122 to 120) and isn't a saved transition. Say It Slower into Cherry Lights rises 4 to 7 in energy and 120 to 124 in tempo, is one step round the wheel (4B to 5B, Key +1), and is a real link, so Booth shows it truthfully. An echo out is how a DJ leaves a calm song for a drop without a muddy blend, so the transition teaches something too.

Two small changes to the demo library (`Tools/storeshots/demo/make_demo.py`), so Booth shows the cues: give that link `outAt` 221 (3:41) and `inAt` 0. Rerun `check_names.py` afterwards. No other demo data changes.

## The music brief

**v3 (2026-11-29), approved.** Nick heard v2 as "super corporate and tinny… no soul" and named his references: "a little John Summit, a little Porter Robinson, a little Fred again… real and professional tracks". v3 is built from human-played Apple Loops and Logic's instruments, chopped and re-sequenced (scripts and notes on branch claude/charming-swirles-a45ce5, `build/music/v3/`). Of three sketches he liked A and C; one song combines them, chill into energetic, with the mid-lows rebuilt around an 808. Nick on the 808 take: "It's good to go as-is." Then he asked for a touch more syncopation, and the sync take is the one to keep (build/music/v3/sketches/starhop-v3-808-sync.m4a, stems in build/music/v3/stems/starhop-v3-808-sync/; Nick: "This is the version we should keep"). **Social cuts start late:** "we can basically omit the first 15 seconds of music since people's attention spans are ridiculously short, and if the drop doesn't come in the first 5 seconds of a video they'll scroll." So social edits open at bar 12 (20.95 s), where the kick, bass and chops all start on the downbeat, and the drop lands 1.9 s in (build/music/v3/sketches/starhop-v3-social.m4a, 31.4 s, stems in build/music/v3/stems/starhop-v3-social/; bar 11 opened mid-word). **Social versions run 25 s at most** (Nick, with his storyboard), so the social cut is build/music/v3/sketches/starhop-v3-social-25.m4a: 23.8 s, bars 12–20 then the G minor button, with bars 21–24 left out and re-rendered as an arrangement rather than spliced (`Tools/music/v3/song.py --short`; stems in build/music/v3/stems/starhop-v3-social-25/). Its bar map: 0.00 is bar 12; 1.90 the drop; 9.52 the vocal hook; 15.24 the fill bar; 17.14 the button; the ring-out is gone by about 21 s. Before 17.14 add 20.95 s for the full take's time, from there add 28.57 s. The 31.4 s cut stays for places that allow it. G minor, 126 BPM, 52 s; the drop on bar 13 (22.86 s); re-cut points at bars 9, 13, 17, 21 and 25. The tempo, key and cut points below are v2's and give way to v3's and Nick's storyboard.

**v2 (2026-11-28).** Nick heard v1 as thin and the wrong vibe and asked for deep house; the lead is making v2 in Logic Pro from MIDI parts (`Tools/music/logic/`, branch music-logic). The tempos, keys, chords, cuts, bar counts and the echo out below hold for v2 and are final; the sound and mood lines are v1's.

For the music agent. Both songs are synthesised in code from nothing: oscillators, noise and envelopes rendered by a script (Swift with AVAudioEngine's offline render, or raw samples written to WAV). Use no samples, loops, presets, MIDI files or melodies from anywhere else, and nothing that quotes a known song's hook. Nick checks both songs by ear before anything is cut to them; none of us can listen, so give him the stems as well as the mix.

### Say It Slower (the opener)

- **120 BPM, A♭ major (4B), 4/4.** One bar is exactly 2.0 s. (Final, from the lead, 2026-11-28: the drop lands at 12.0 s in the preview cut and 16.0 s in the trailer cut.)
- **Mood:** fun but calm. A Sunday-morning smile, unhurried, warm and a little playful. Not lo-fi mush, not sleepy.
- **Sounds:** a round electric piano (FM or sine with a soft tine), finger snaps on 2 and 4, a soft round kick, a plucked bass, and a whistle-like lead (a sine with slow vibrato and a little breath noise) carrying the melody. There are no vocals, so "the last line" is the lead's last phrase.
- **Chords:** A♭, Fm, D♭, E♭ (I, vi, IV, V), one per bar.

| Bar | Preview cut (6 bars) | Trailer cut (8 bars) |
|---|---|---|
| 1 | Keys alone, soft, a slow filter opening | Keys alone |
| 2 | + snaps | Keys alone, the filter opening |
| 3 | + kick and bass | + snaps |
| 4 | The lead's phrase begins | + kick and bass |
| 5 | The lead | The lead's phrase begins |
| 6 | The lead's last line; **the echo out** (below) | The lead |
| 7 | (Cherry Lights) | The lead, with a small fill on beat 4 |
| 8 | | The lead's last line; **the echo out** |

### The transition: an echo out

- On the echo-out bar, beat 3, the lead's last phrase goes into a delay: half a beat at 120 BPM (0.25 s), feedback 55%, fully wet.
- On beat 4's "and", the dry Say It Slower stops dead: keys, kick, bass, snaps, everything.
- The echo tail rings on under Cherry Lights for about 2.5 s. A high-pass rises from 200 Hz to 1.2 kHz over the tail so it thins as it goes, and Cherry Lights' kick ducks it 3 dB.
- A reverse cymbal swells over the echo-out bar's beats 3 and 4 and peaks exactly on Cherry Lights' first downbeat.
- Cherry Lights starts cold, at full energy, on its bar 1 beat 1. That downbeat is the video's hinge, and Mixed In fires on it.

### Cherry Lights (the closer)

- **124 BPM, E♭ major (5B), 4/4.** One bar is 1.935484 s.
- **Mood:** bright, upbeat, a dance-pop drop. Joyful and confident, not aggressive.
- **Sounds:** a four-on-the-floor kick, clap on 2 and 4, open hats on the offbeats, an octave-bouncing bass, detuned saw chord stabs and a bright pluck lead with a two-bar hook.
- **Chords:** E♭, B♭, Cm, A♭ (I, V, vi, IV), one per bar.
- **Accents for the cuts:** a crash on bar 1 beat 1. A chord stab with a small fill marks every caption change (each odd bar's downbeat in the preview).

| Bar | Preview cut (8 bars) | Trailer cut (16 bars) |
|---|---|---|
| 1 | The drop: everything, crash | The drop, crash |
| 2 to 6 | Full; the hook every two bars | 2 to 12: full; the hook every two bars; a stab on every odd bar |
| 7 | Full; a snare roll on beats 3 and 4 | 13 and 14: full, the last hook |
| 8 | One stab on beat 1, then a ringing E♭ chord with a long tail; nothing else | 15: a snare roll building; 16: one stab on beat 1, then the ringing chord |

### What to deliver

- Each cut (preview: 6 + 8 bars; trailer: 8 + 16 bars) as a WAV at 48 kHz, 24-bit, stereo, with the ring-out included, plus stems (drums, bass, keys or chords, lead, echo and FX).
- A tempo map (`tempo.json`): every bar's start time in seconds, from the first sample.
- Mastered to about −14 LUFS integrated, true peak −1 dBTP.
- The full songs aren't needed. Each piece starts on its bar 1 beat 1 at sample 0, with no lead-in silence.

## The beat map: App Previews (iPhone, iPad, the Mac)

29.5 seconds, 30 fps. Times are from the tempo; frames are rounded to the nearest frame. Say It Slower runs bars 1 to 6 and Cherry Lights bars 7 to 14.

**When (2026-11-30):** 1.0's store page is locked, so the App Previews ship with 1.0.1, with the new header art and any frame changes. If Booth v3 is in 1.0.1, the previews show v3's Booth, so they're shot after Nick's call on v3.

| Bar | Starts | Frame | Music | On screen | Caption |
|---|---|---|---|---|---|
| 1 | 0.000 | 0 | Keys | The Star Map in Links, arriving: the first look's intro, stars fading in | Your transitions, mapped |
| 2 | 2.000 | 60 | + snaps | The lines drawing on, landing as the bar ends | (held) |
| 3 | 4.000 | 120 | + kick and bass | On beat 1, Say It Slower is chosen and One Song opens on it | See where every song leads |
| 4 | 6.000 | 180 | The lead begins | One Song: on beat 1 the Cherry Lights card is picked and highlights | (held) |
| 5 | 8.000 | 240 | The lead | Booth: Now is Say It Slower; Up Next is Cherry Lights, "Echo out the last line." | Know your next mix, mid-set (Pro) |
| 6 | 10.000 | 300 | The last line; the echo out from beat 3 | Booth holds; nothing moves (the music moves) | (held) |
| 7 | 12.000 | 360 | **The drop** | **On beat 1, Mixed In fires**: the hop arc carries Now to Cherry Lights | (held) |
| 8 | 13.935 | 418 | Full | Find a Path, Tidewater to Velvet Static: one hop lights on each of beats 1 to 4 | Find the way to any request (Pro) |
| 9 | 15.871 | 476 | Full | On beat 1, Velvet Static's nameplate; the route holds | (held) |
| 10 | 17.806 | 534 | Full | The Library sorted by BPM; on beat 1 Glasshouse's Song page pushes in | Every song gets its BPM and key |
| 11 | 19.742 | 592 | Full | The Song page scrolls to Try Next, landing on beat 1 | (held) |
| 12 | 21.677 | 650 | Full | On beat 1, Links turns to Keys: the stars glide onto the wheel | Your library on the key wheel |
| 13 | 23.613 | 708 | Full; a snare roll on beats 3 and 4 | Jot with "Velvet Static > Dovetail": one flame fills on each beat | Save a transition in seconds |
| 14 | 25.548 | 766 | One stab, then the ringing chord | On beat 1, the Star Map in Links with Cherry Lights chosen: its line from Say It Slower lit | Your transitions, mapped |
| end | 27.484 | 825 | The ring-out | Holds | (held) |
| | 29.500 | 885 | | The last frame | |

- **Cuts.** In Say It Slower (bars 1 to 6), footage changes by a dissolve one beat long that ends on the downbeat. In Cherry Lights, every cut is hard and lands on the downbeat's frame. The one exception is the drop: bars 6 to 7 are one continuous shot of Booth, so the viewer sees the app do the mix.
- **Captions.** (Superseded: no band anywhere, captions straight on the picture with a faint drop shadow only; Nick, twice; promo.md, Storyboards v3.) The same New York Bold as the screenshots, on a night band at the top (below), with the Pro tag on Pro beats (visual-system.md). In bars 1 to 6 they crossfade over 8 frames ending on the downbeat. From bar 7 they cut hard on the downbeat.
- **Action frames.** Every app action (a choice, a tap's result, Mixed In, a hop lighting) lands on its beat's frame. For a motion that lasts a while (Mixed In's arc, the Keys glide, the push to Song), the motion **starts** 2 frames before the beat, so the eye reads it as on the beat.
- **Poster frame:** 16.8 s (frame 505), bar 9 beat 3: the route fully lit with the nameplate, under "Find the way to any request (Pro)". The poster stands alone as a still, as screenshot 2 does.
- **Silent.** Previews autoplay muted, so the captions carry the story without sound. The music is a gift to those who unmute.
- **Audio:** AAC, 256 kbps, 48 kHz, stereo. No voice-over.

### The three canvases

**Superseded by Storyboards v3 (promo.md):** the screen floats on the app's own nebula and the caption sits on that sky, no band. The sizes below still hold for the screen. The old rule: the recording sits under a night band with the caption, as a screenshot's screen sits under its caption. The band has the same star field as the screenshots (same seed, static), and there is no gold line. No device frames, hands or footage that isn't the app (App Review 2.3.4).

| Preview | Canvas | The screen | The band | Caption size |
|---|---|---|---|---|
| iPhone 6.9" | 886 × 1920 | `starhop-shots-max` (1320 × 2868) at 84% width (744px), top at 300px, cropped by the bottom edge | 0 to 300px | 70px, at most two lines |
| iPad 13" | 1200 × 1600 | `starhop-ipad13` portrait (2064 × 2752) at 82% width (984px), top at 288px | 0 to 288px | 74px |
| Mac | 1920 × 1080 | The Mac window (1440 × 900 pt) at 74% width (1421px), top at 192px, centred | 0 to 192px | 64px, one line |

- **iPhone Duo:** ASC shows no Duo preview slot, so the Duo listing uses the iPhone preview. If a slot appears, use the open inner screen with the iPad canvas's rules.
- **The Mac** shows the same beats in its own window. Booth is Booth's own window. Record only that window (ScreenCaptureKit with a single-window filter, never the whole screen), while Nick's Mac is unlocked.
- **The iPad** shows the same beats, with the inspector open where the screenshots open it.
- **Order:** iPhone first, then iPad, then the Mac. One preview each, and only in English.

## The trailer (site and social)

50 seconds: Say It Slower for 8 bars, Cherry Lights for 16, then the ring-out. Two masters: 16:9 at 1920 × 1080 (also 3840 × 2160 if the render allows) for the site and YouTube, and 9:16 at 1080 × 1920 for TikTok, Reels and Shorts. Here motion design is free, inside the house rules:

- **The look.** The store's look: real app screens floating on the night sky, no bezels, the screen's own corner radius, a 2px white hairline at 12%. The gold hop line is the one gold thing in frame, as in the listing.
- **The camera.** The camera travels along the hop line: each screen is reached by following the line out of the last one, as the listing is swiped. In Say It Slower it moves slowly: two parallax layers of stars, a drift of about 2% of the frame per bar. In Cherry Lights it moves fast: one move per bar, landing on the downbeat, eased out (quick start, soft landing).
- **Stars on the beat.** In Cherry Lights, the field pulses with the kick: each kick lifts the stars' opacity by 25%, decaying over an eighth note. Say It Slower has no pulse.
- **The echo, seen.** On the echo out, the Booth screen echoes too: three ghost copies trail along the hop line at the delay's rate (half a beat), each fainter and thinner, as the high-pass thins the sound.
- **One 3D move only:** the Duo folding from flat to 110° into the tabletop Booth. Everything else is flat, 2D.
- **Never:** glows, lens flares, light leaks, glitches, confetti, emoji, stickers or whoosh-text.

### Trailer beat map

Say It Slower bars are 2.000 s; Cherry Lights bars, from bar 9, are 1.935 s.

| Bars | Starts | On screen | Caption |
|---|---|---|---|
| 1 to 2 | 0.00 | Black. On each beat, one star appears in a key colour (eight stars), then the whole field fades up | (none until bar 2 beat 3) "Every DJ keeps notes" |
| 3 to 4 | 4.00 | The Jot sheet floats in; "Say It Slower > Cherry Lights" types on in sixteenth notes; the flames fill one per beat | Save the mixes that work |
| 5 to 6 | 8.00 | The camera pulls back: the jotted pair becomes a line on the Star Map in Links; the gold line draws from Say It Slower to Cherry Lights across bar 6 | Your transitions, mapped |
| 7 to 8 | 12.00 | Booth on the iPhone: Now is Say It Slower, Up Next is Cherry Lights. Bar 8 beat 3: the echo, seen (above); the stars stream toward the centre under the reverse cymbal | Know your next mix, mid-set (Pro) |
| 9 | 16.00 | **The drop.** Mixed In fires on beat 1; hard cut wide, and the camera flies along the gold arc | (none) |
| 9 to 10 | 16.00 | Into the Star Map; the route from Tidewater to Velvet Static lights one hop per beat | Find the way to any request (Pro) |
| 11 to 12 | 19.87 | One Song on Glasshouse; on bar 12 beat 1 a card is tapped and the map refocuses | See where every song leads |
| 13 to 14 | 23.74 | Glasshouse's Song page; beside it in the trailer's own type, "124 BPM" then "9A" set on beats in their key colour | Every song gets its BPM and key |
| 15 to 16 | 27.61 | Keys: on beat 1 the glide onto the wheel; then the camera turns the wheel one step (30°) per bar | Mix in key, by eye |
| 17 to 18 | 31.48 | The set "Friday at Kiln": the flow chart draws on and scrolls | Plan the set, check every mix |
| 19 to 20 | 35.35 | iPhone, iPad and Mac screens slide into a row, one per beat (beats 1, 2, 3); on bar 20 beat 1 the Duo folds to 110° and Booth takes its tabletop layout | On iPhone, iPad and Mac |
| 21 to 22 | 39.23 | Paste Notes: five lines turn into transitions, one per beat | Bring the notes you already have |
| 23 | 43.10 | The camera pulls back from everything into the sky; every screen becomes a star, and the gold line joins them | (none) |
| 24 | 45.03 | On beat 1, with the last stab: the end card | (end card) |
| end | 46.97 | The ring-out under the end card, to 50 s | |

- **The end card:** plain A, the logo (docs/design/wordmark.md): One hop beside "Starhop", "Know what to play next" under the name; under that, Apple's "Download on the App Store" badge (Apple's own artwork, unaltered, from Apple's marketing resources) and "christoforakis.com/starhop" in ink2. Nothing else. The logo comes into focus where it stays and holds, with no A5 flight and no cut to a smaller card (Nick, 2026-12-01: "let's not do the A5 with motion. Let's just do the static logo"). The App Preview ends on plain A, with no badge.
- **Captions:** New York Bold in ink1, as large as the frame allows in two lines. Pro beats carry the Pro tag (we don't hide what's paid).
- **9:16 safe areas:** captions between 220 and 700px from the top. Nothing important in the bottom 420px or the right 140px (the apps' buttons and caption text sit there). The end card sits above 1400px.
- **16:9:** captions in the top 22%; screens centred below.
- The trailer's caption words are mine and may be tuned by ear against the cut. "Every DJ keeps notes" and "Mix in key, by eye" are new; the rest are the store's.

## What to capture

All footage is the demo store (`-StarhopDemoStore YES -StarhopNoTips YES -StarhopPro pro`, as `Tools/storeshots/capture.sh` adds), the status bar at 9:41, dark, recorded at 60 fps where the simulator gives it and conformed to 30 fps constant in the edit.

### The take director (new, DEBUG only)

The edit needs app motion to land on the beat to the frame, and a UI test's taps jitter by 100 ms or more. So each take is performed by the app itself: a DEBUG-only director in `App/Debug/` runs a scripted list of real state changes (choose a song, fire Mixed In, light a route, switch to Keys) on a beat clock.

- `-StarhopTake <name>` picks the script.
- `-StarhopTakeBPM <bpm>` sets the clock (120 or 124).
- `-StarhopTakeLead <seconds>` (default 3) sets how long after the first frame beat 0 falls.
- **Syncing the recording.** Two beats before beat 0, the director flashes one full-screen white frame. The edit finds that frame by luminance and so knows beat 0 to the frame. The flash falls outside every used range.
- Each script is a list of `beat: action`. Actions call the same model methods the UI calls, so the footage is the app doing what it does; only the timing is scripted.
- `-StarhopRouteHopSeconds <s>` (new) sets the route's draw-on to one hop per beat (0.4839 at 124 BPM), so the lighting is on the beat, not merely started on it.
- `-StarhopBoothUpNext <title>` (an extension of the existing flag) makes that song Up Next, as well as `YES`, `proven` or `predicted`.
- **Built (2026-12-01)** in `App/Debug/TakeDirector.swift`, with the clock and parser in StarhopCore (`TakeTiming`). Each launch line below also takes the demo store's flags (`-StarhopDemoStore YES -StarhopNoTips YES -StarhopPro pro -StarhopAppearance dark`; on the Mac `-StarhopScratch YES` too). Open for the gate: in `booth-mix` the cap starts its 0.26 s spring before beat 8 and Mixed In confirms on beat 8, so check the arc against "2 frames before bar 7".

**Preview v3 (2026-12-01, the art director's notes; app-preview-v3.pdf, music v3 at 126 BPM).** Every take is at 126 BPM. The table's "Used in" column is v2's beat map; v3 uses these, with beat 0 on the bar named:
- Bars 7 to 9: `jot-flames` (beat 0 is bar 7; Save lands on bar 9, the turn).
- Bars 10 to 12: `song` (beat 0 is bar 10; bar 12 taps Low Orbit).
- Bars 13 and 21: `sky-arrive`. Bar 14: a still of `-StarhopMapMode onesong -StarhopFocus Glasshouse`.
- Bars 15 to 16: `route` (beat 0 is bar 15).
- Bars 17 to 18: `booth-mix` with the store's 04-booth flags, beat 0 on bar 16, so Mixed In lands on bar 18.
- Bars 19 to 20: a still of `-StarhopSet "Friday at Kiln"`.

| Take | Device(s) | Launch arguments (on top of the demo store's) | Script (beat: action) | Used in |
|---|---|---|---|---|
| `sky-arrive` | phone, ipad, mac | `-StarhopMapMode links -StarhopTake sky-arrive -StarhopTakeBPM 126` | 0: play the first look's intro (`playIntro`), so the lines finish drawing on by beat 8 | Preview 1 to 2; trailer 5 to 6 (as plate) |
| `onesong` | phone, ipad, mac | `-StarhopMapMode links -StarhopTake onesong -StarhopTakeBPM 126` | 0: choose Say It Slower and open One Song on it; 4: pick the Cherry Lights card | Preview 3 to 4 |
| `booth-mix` | phone, ipad, mac (Booth window), duo | `-StarhopBooth "Say It Slower" -StarhopBoothUpNext "Cherry Lights" -StarhopBoothClock "11:41 PM" -StarhopTake booth-mix -StarhopTakeBPM 126` | 0: hold (this is bar 5's downbeat); 8: fire Mixed In (bar 7's downbeat, the drop); then hold 4 beats | Preview 5 to 7; trailer 7 to 9 |
| `route` | phone, ipad, mac | `-StarhopMapMode links -StarhopNetworkSelect "Velvet Static" -StarhopRouteHopSeconds 0.4762 -StarhopTake route -StarhopTakeBPM 126` | 0: choose Velvet Static; 3: light Path From Here toward the request, Velvet Static, Last Tram Home, Low Orbit, Glasshouse, Tidewater, one hop a beat, landing on bar 16's four beats | Preview 8 to 9; trailer 9 to 10 |
| `song` | phone, ipad, mac | `-StarhopSection library -StarhopSort bpm -StarhopTake song -StarhopTakeBPM 126` | 0: open Glasshouse's Song page; 4: scroll Mixes Into to the top, landing at 8 (Low Orbit's row near the top for bar 12) | Preview 10 to 11; trailer 13 to 14 |
| `keys` | phone, ipad, mac | `-StarhopMapMode links -StarhopTake keys -StarhopTakeBPM 126` | 0: switch to Keys (the glide) | Preview 12; trailer 15 to 16 |
| `jot-flames` | phone, ipad, mac | `-StarhopJot "Velvet Static|Dovetail" -StarhopJotNote "Swap the hats first, then the bass on the drop" -StarhopTake jot-flames -StarhopTakeBPM 126` (`|` preselects both songs) | 0, 2, 4, 6: set the rating to 1, 2, 3, 4; 8: Save (its checkmark, then the sheet goes), bar 9 | Preview 13 |
| `jot-type` | phone | `-StarhopJot open -StarhopTake jot-type -StarhopTakeBPM 126` | From 0: type "Say It Slower > Cherry Lights" one character per sixteenth note; 16 to 19: rating 1 to 4 | Trailer 3 to 4 |
| `sky-end` | phone, ipad, mac | `-StarhopMapMode links -StarhopTake sky-end -StarhopTakeBPM 126` | 0: choose Cherry Lights (its line from Say It Slower lights) | Preview 14 |
| `set-chart` | phone, ipad, mac | `-StarhopSet "Friday at Kiln" -StarhopTake set-chart -StarhopTakeBPM 126` | 0: scroll the flow chart into view, landing at 4; 4 to 8: scroll on through the chain | Trailer 17 to 18 |
| `paste` | phone | `-StarhopPasteNotes YES -StarhopPasteNotesText "<the five lines from shots.txt 09-paste>" -StarhopTake paste -StarhopTakeBPM 126` | 0 to 4: read one line per beat into a transition | Trailer 21 to 22 |
| `duo-fold` | duo | `-StarhopBooth "Say It Slower" -StarhopBoothUpNext "Cherry Lights" -StarhopBoothTabletop tabletop,2 -StarhopTake duo-fold -StarhopTakeBPM 126 -StarhopTakeLead 2` | 0: the stand-in hinge half opens (2 s after the first frame, on the take's clock); record straight through | Trailer 20 (screen plate under the 3D fold) |

- **iPhone** takes record on `starhop-shots-max` (1320 × 2868) for the 6.9" preview; **iPad** on `starhop-ipad13` in portrait; the **Mac** at `-StarhopWindowSize 1440x900`; the **Duo** on `starhop-duo`.
- `Tools/video/take.sh <phone|ipad|duo> <take> -- <launch arguments>` records a take: it builds Debug, takes `build/shots.lock`, boots and holds the simulator, installs the demo library, makes one throwaway launch, and runs `xcrun simctl io <device> recordVideo --codec=h264 --force` around the take's launch. It then reports the flash's frames, where beat 0 falls, and the longest stretch with no frames. The recorder writes a frame only when the screen changes, so a still count-in leaves a gap.
  - First run (2026-12-01, booth-mix on starhop-shots-max): the flash is one frame at 8.505 s, so beat 0 is at 9.505 s. The cap's spring starts at 13.36 s, and by 13.505 s (beat 8) Cherry Lights is Now.
- Raw takes go to `build/video/raw/<device>/<take>.mov`; the edit lives in `Tools/video/` (ffmpeg, with a cut list generated from `tempo.json` and the beat map above, so a change of tempo re-cuts everything). Nothing in `build/` is committed. The finished files go to `docs/marketing/store/video/` once I've passed them.

## The gate

I check the previews at full size and the trailer at half size:
- Every action lands on its beat's frame (I step through the frames around each downbeat), and every caption change is on a downbeat.
- The drop: Mixed In's arc starts 2 frames before bar 7 and Now reads Cherry Lights by the end of beat 1.
- With the sound off, every caption reads, and the story still makes sense.
- Only the demo library, the status bar at 9:41, no Apple Music, no debug flash in any used frame, no system blue.
- Nick has passed both songs by ear before the final cut.

## The social cut, made (2026-11-30)

`build/video/social/starhop-social.mp4`: 1080 × 1920, 30 fps, 24.9 s, H.264 high (CRF 16, BT.709), AAC 256k. **Held for Nick**; nothing is posted, and the file isn't in git.

### The second cut, on Nick's notes

Nick on the first render (23.8 s): "Pacing is rushed, so text doesn't get a readable amount of time"; the movement round the stars "is not nearly smooth or intentional enough, and it actually doesn't move enough to get close to the path when that lights up"; "2 or so more seconds before the drop, to establish"; and, the sky apart, the motion design read as "default claude", short of the app. So the cut was rebuilt, not retimed:

- **Room before the drop.** The music opens one beat before bar 11, on the sync take, and joins the approved edit at bar 12 (`Tools/video/music.py`): the drop moves from 1.90 s to 4.29 s. The camera glides in over the disc for that time, and the build is the app's own: the Jot sheet rises on bar 11's third beat, a flame is set on each beat of bar 12, Save on the beat of air before the drop.
- **Four captions, each up 3.5 to 5.3 s**, where there were six at about 1.9: "Never lose a mix that worked", "Your transitions, mapped", "Your next mix, mid-set", "Find the way to any request". Try Next's line went; the end card's "Know what to play next" says it. One size for all four (the widest fits on one line), straight on the picture with a faint shadow.
- **One camera move, never a cut** until the end card. Each stage takes over from the last with an ease that starts and lands. The view never moves faster than about two of its own widths a second (measured off the camera's path; the first cut's glide into Booth was three, its cuts infinite). Where nothing happens, on the sheet and on Booth while you read, the camera all but holds: "Nothing moves when nothing happened" (art-bar.md).
- **The camera rides the route.** When the path is found it dives to Glasshouse and follows the light hop by hop, close behind and above it, on a path smoothed over 0.3 s each way so it surges and settles with each hop instead of jolting; then it cranes up over the whole route into the sign-off.
- **The app's pieces move as the app moves them.** The Jot sheet is the demo capture itself (`Tools/video/sprites.py` lifts its flames and Save's word out so they can animate): each flame set with FlameRating's replace and the symbol's bounce, Save pressed to 97% and replaced by a checkmark. Booth is drawn to its redesign (booth.md): type on black, songs led by their key-coloured stars, no card, rail, chip or pill, the out cue gold because Now is within 30 s of it. Mixed In draws its arc in 0.3 s, then Glasshouse rises into Now on Booth's spring (0.4 s, damping 0.85) and "Pick what's next" takes its place, the arc resting at 40% with no Up Next. Request types "Velvet" on the sixteenths, finds Velvet Static, and shows "Path to Velvet Static, 3 hops". The springs and eases are the app's (Motion.swift, Booth's).
- **The lens is the one transition.** Words and pieces come into focus and go out of it, as the sky does behind them: soft behind the sheet; almost black behind Booth, the one place the night goes black because the room is; back in focus as the path is found; out of focus again for A5.
- **The map is traced, not shown.** On the drop the gold hop draws Velvet Static to Dovetail, and the map's lines draw outward from it across the galaxy, each from its nearer star, as the camera pulls back; names come up as the wave reaches them, in the quiet half of the frame. The route lights in its keys' colours with its lane of cloud (nebula-moments.md).
- **Gone:** the glass cards, tinted key chips and pills, overshooting pops, twinkling, and every star pulsing on every kick. The sky answers three hits only: the drop, Mixed In and the button.

### The third cut: rendered, and flying forward

Nick on the second cut: "still just... fine". The galaxy "doesn't look like it was made in Blender. It looks like it was just made out of plain code"; Booth's frame "looks pretty AI, especially the Mixed In part at the bottom and the caption under Glasshouse"; and the camera should have momentum: "don't backtrack the camera… keep moving forward", like "an FPV drone… much more cinematic and smooth… as if we're actually flying along this disc of stars." He chose a Booth redesign for the app and the video, and Cycles overnight for the final, with a low-res preview first.

- **The galaxy is rendered in Blender** (`Tools/video/blender/sky.py`, Nick's Steam Blender 5.3, headless). One procedural volume makes the disc: two log-spiral arms, warped twice, banks of gas cut into ridged filaments, voids, dust lanes on the arms' inner edges, hot patches and a warm core, coloured round the key wheel so the flight runs blue, violet, pink, then the warm core. About 30,000 dust points, 141 song stars with white-hot cores, key-coloured halos and their own light, the map's lines as lit tubes that draw on, Cycles' depth of field and motion blur, AgX and a bloom.
- **One forward flight** (`Tools/video/flight.py`): in along arm 0's inner edge from r 11.8 to past r 1.7. Speed, height, a gimbal tilt and a bank from the turn rate (11° at most); the eye holds the story's stars, but never more than 38° off the travel, so it only ever looks ahead. To go down the camera pitches down and follows; it never reverses, orbits back or pulls out to where it was. `flight.py --probe` checks it: 0 reversals, 0 frames looking more than 60° off the travel.
- **The story's stars are placed on the way**, each where the camera finds it in open sky: Velvet Static and Dovetail for the drop, Tidewater and Glasshouse above Booth's type (upper left and upper right, 10 to 12 s), and the route's Night Ferry, Ferris Wheel and Satellite Hearts each mid-frame as its hop's light lands. Satellite Hearts stays under the logo through the sign-off.
- **Booth is Booth v3.1** (booth.md): the sky above is its map; a cue sheet with a time column; Mixed In a crossfader that works as a springy two-state toggle. On Mixed In the hop draws gold in the sky and the camera takes it toward Glasshouse. The ratings are the tally (rating-mark.md), not flames.
- **Request** now types "Satellite" and finds Satellite Hearts, "Path to Satellite Hearts, 3 hops", by Night Ferry and Ferris Wheel.
- The map's lines step back to 30% while Booth's type is up, and a gold hop settles to a quarter of its light a second after it lands, so no beam is left across the type.

### The fourth pass: steadier, with more drive (2026-11-30, night)

Nick on the third cut's preview: the camera is "not energetic enough. It's a fine line", and should be "less wobbly"; the fader and other UI "happen way too fast to be perceptible as what they're meant to be"; the sky is "missing a little full-height energy and pizazz".

- **Steadier.** The look used to cut between seven holds, each swinging off the travel and back. Now there are four long ones, and the subject glides from star to star inside them. Half a second of smoothing on every axis, and the sign-off's last star tilts the look without turning it, because looking steeply down, a turn spins the frame. Measured: direction reversals in the look went from 8 to 2 (pitch 9 to 3), and the fastest turn from 95°/s (the end's spin) to 22°/s.
- **More drive.** Lower (0.46 over the disc for the open, was 0.62) and faster where it was slowest: the open, Booth and Request. The path is the arm, rim to core, so speed is a budget. The sign-off gives some back, because the path curls tighter near the core. The bank commits to the arm's turn: up to 14°, was 11°.
- **Full height.** A sparser, thicker layer of dust (16,000 points, 0.6 deep) that the camera flies inside, so specks pass above it as well as below. And the gas billows up in places, to 2.2 times its depth. Taller gas everywhere, and high veils, were tried and turned the sky to haze.
- **Readable UI.** Mixed In takes a beat to pull, snaps on the hook, and holds lit for half a second before Up Next rises; the cap springs home after it. Tally strokes draw in 0.26 s (was 0.16). Mixed In's gold hop in the sky settles half a second after it lands (the drop's still holds for the map), so it isn't left bright behind Glasshouse's title.

### The fifth pass: the hops on the drop (2026-12-01)

Nick on the fourth pass's preview: "The most visually impressive part is the hopping between songs, and it's saved til the end for some reason. It needs to be right during/after the drop, synced to the beat." And for the logo: "let's not do the A5 with motion. Let's just do the static logo, and ensure that it doesn't get smaller and shift up."

- **The drop is the run.** The saved hop lights on the drop, Velvet Static to Dovetail, and the light runs on through the demo library's saved mixes: Dovetail to Iron Bloom, Iron Bloom to Overpass, Overpass to Signal Fire. That's a real chain (make_demo.py's links, part of the Friday at Kiln set) that steps one key round the wheel each hop, 12A, 12B, 1A, 2A, 3A, so the light changes colour as it goes. A hop every two beats, each leaving on a beat and landing on the next, the star flashing as it lands and its name and key coming up beside it. The camera chases it low over the arm, its fastest stretch (1.5 a second at 0.5 over the disc); each star is about 1.3 ahead as the light leaves it, on alternate sides, so every hop crosses the frame. The gimbal's smoothing takes out the side to side, so the camera holds its line while the light zigzags. Then the camera lifts over the map on bar 15 as its lines trace out.
- **The request's route is lit from above.** It used to be the chase. Now the camera rises from Booth through Request, and the route lights below it, Glasshouse to Night Ferry, Ferris Wheel and Satellite Hearts. It keeps the same beat, one hop per two beats, each landing on the next beat. Glasshouse sits further on, so the route leaves it in frame.
- **The logo stays put.** On the button, the lockup with its line comes into focus where it stays, at the size the sign-off had; Apple's badge comes in a beat later, then the price line. Nothing grows, shrinks or shifts, and there's no cut to a second card. A5's flight is out of the videos. Since 2026-12-01 the lockup carries round 5b's wordmark, and its one motion is the comet's shot (below).
- Measured: no reversal of travel, look reversals 2 (pitch 3), the fastest turn 22°/s.

### The beat map

| Time (s) | Bar | What happens |
|---|---|---|
| 0.00 | 10, beat 4 | The kick. Low over a spiral arm, flying in toward the run's five stars. "Never lose a mix that worked". |
| 1.43 | 11, beat 3 | Jot a Transition rises; the lens pulls to it and the sky goes to soft discs. |
| 2.38 to 3.57 | 12 | The rating's star lights a point on beats 1, 2, 3 and the and of 3. |
| 3.81 | 12, beat 4 | Save. |
| 4.29 | 13 | The drop. The sheet goes as the camera flies through it, and the saved hop lights, Velvet Static to Dovetail. "Your transitions, mapped". |
| 5.24, 6.19, 7.14 | 13 to 14 | The light runs on through the saved mixes, each hop on the beat: Iron Bloom, Overpass, Signal Fire. The camera chases it. |
| 8.10 | 15 | The camera lifts over the map as its lines trace out; a few of the library's names. |
| 10.00 | 16 | Down over Tidewater and Glasshouse; Booth comes into focus under them. "Your next mix, mid-set". |
| 11.43 | 16, beat 4 | The thumb pulls Mixed In's fader for a beat, slowing against its detent. |
| 11.90 | 17 | The vocal hook: it snaps over to Mixed In. The hop draws gold and the camera takes it; Mixed In holds lit, then Glasshouse rises into Now (12.45) and the cap springs home. |
| 13.81 | 18 | Request: "Satellite", Satellite Hearts, a path of 3 hops. "Find the way to any request". |
| 15.71, 16.67, 17.62 | 19 to 20 | The route lights hop by hop below the rising camera. |
| 19.52 | 21 | The button: up over Satellite Hearts, the sky soft. The lockup comes into focus where it stays, and 0.28 s later the comet's star leaves the r and brakes to a stop; the badge on the next beat, then the price line. |
| 21.43 to 24.9 | 22 | The end card held, unchanged, through the ring-out; black by 24.9. |

### How it's made

`Tools/video/build.sh` (`PREVIEW=1` for 540 × 960 at 20 samples, about 2 hours; the final is 1080 × 1920 at 32 samples, about 10 hours, and resumes where it stopped):
- `flight.py` lays out the galaxy and the flight: `build/video/flight.json` (cameras, stars, dust, lines, beats) and `flight-scene.json` (the same stars in the storyboards' shape, for the compositor).
- `blender/sky.py` renders the sky to `build/video/sky/`, film frame n as Blender frame n + 1.
- `sprites.py` cuts the Jot sheet from the demo capture; `music.py` makes the 24.9 s mix from the music v3 stems.
- `film/` draws the app's pieces, the names on the stars, the captions and the logo over the sky, on the flight's own cameras, so every name sits on its star. Then the encode, 1 dB under the mix.

The second cut's checks still apply: every point of the star, press and hop on its beat, no caption up less than 3.4 s, only demo songs and artists, no box, chip or plate on the app's pieces.

## The end card's shot (2026-12-01)

The end card draws the wordmark Nick picked (docs/design/wordmark.md, round 5b) and puts it in motion, at his ask: "the star shooting off the R and settling into its final position with a speed ramp down akin to a sort of time stop effect ... to have a bit of dynamic energy whilst still freezing mid-air". Tools/video/film main.swift, `shot`:
- **19.52, the button.** The logo comes into focus as before, the word with the r's arm in plain white.
- **19.65 to 19.80.** The gold comes up the r's arm to the h.
- **19.80.** The star leaves from behind the h, streaked along its way, and brakes on an exponential: half its way in the first 0.1 s and nine tenths by 0.35 s. It creeps to rest by 20.90.
- **From 20.90.** It's sharp and still for the rest of the card, the mark exactly as the sheets draw it (Tools/promo/identity/comet.swift, which the film compiles).

## The rating star (2026-12-01)

Nick, on the preview: the tally "doesn't read as much of anything except weird little vertical lines". The rating is now one star, lit a point at a time (docs/design/rating-mark.md, D), and the app takes the same mark with 1.0.1:
- **The Jot sheet.** One 50 pt star where the flames' row started. A point lights from the star's middle out to its tip on each beat of the build, 0.26 s each, and the star gives a 6% bounce as it takes it. By Save it's four points of five.
- **Booth.** Up Next's "Blend, 32 bars" is followed by the star with four points lit, 19.5 pt.
- `ratingStar` in `Tools/video/film/ui.swift` draws both. The seams are cut, so the sheet and the sky show through.

The App Previews and the trailer (above) are captures of the app itself, so they show whatever the app ships with: flames in 1.0, the star from 1.0.1.

## The PC render (2026-12-01)

The sky is the only long step. The Mac takes about 60 s a frame at the final's 1080 × 1920 and 32 samples, about 12½ hours for 747 frames, and Nick needs the Mac during the day. So it can render on Nick's home PC instead: an RTX 3090 on OptiX, with the same Steam Blender 5.3, which should take about 4 to 6 hours. The compositor and the encode stay on the Mac (CoreGraphics), a few minutes.
- **The kit:** `Tools/video/pc/make-kit.sh` packs `build/video/starhop-sky-pc.zip` (0.7 MB): `sky.py`, `flight.json`, "Render Starhop sky.bat", `render.ps1` and a README for whoever runs it.
- **What the .bat does:**
  - finds Steam's Blender in any Steam library and checks it's 5.3;
  - checks the drive has room and keeps the PC awake;
  - renders into `frames\`, restarting Blender after a crash at the first missing frame;
  - stops with a plain message if Blender sees no GPU;
  - packs `starhop-sky-frames.zip` (about 1.6 GB) for the trip back.
- **sky.py picks the GPU itself** (`--device auto`): Metal on a Mac, else OptiX, then CUDA, HIP or oneAPI. It stops with `NO_GPU` rather than render on the CPU.
- **Back on the Mac:** unzip the frames to `build/video/sky-pc`, then run `SKY=build/video/sky-pc COMP_ONLY=1 Tools/video/build.sh`. `flight.py` rebuilds the same `flight.json` byte for byte, so the app's pieces land where the PC's stars are.
- **Checked on the Mac:**
  - `render.ps1` parses in PowerShell 7.7;
  - its loop ran against a stand-in Blender that crashed at frame 120 and picked up there;
  - its no-GPU stop works;
  - `sky.py`'s device choice works on the Mac (Metal) and stops cleanly when none is found.
- **Not checked:** the Windows-only parts (the registry, the keep-awake call, `tar.exe`). They fail safe or fall back.
