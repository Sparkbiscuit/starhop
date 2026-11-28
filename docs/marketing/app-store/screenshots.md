# Store screenshots, custom product pages and the App Preview

The captions for every store frame. The screens, the order, the look and the demo library are the art director's ([../store/visual-system.md](../store/visual-system.md)); this file fills its caption slots, frame for frame, and the visual system says these words win. Copy comes from [../strategy.md](../strategy.md), the message hierarchy.

## Rules for every caption

1. **The first three tell the whole story** on their own, because search results show only them: (1) your transitions, mapped; (2) it gets you to any request; (3) every song has its BPM and key. Everything after is one benefit per frame.
2. **One caption, no subline.** The visual system allows no smaller second line and no other text in the frame, so each caption is the whole message: at most about 34 characters, so it fits two balanced lines in New York Bold. Sentence case, no closing period.
3. **Pro features say "(Pro)" in the caption** (App Review 2.3.2), since there's no room for a separate tag. Frames 2 and 4 carry it everywhere, and the preview's Pro beats too.
4. **No prices** anywhere in a frame (App Review 2.3.7).
5. **No third-party names in captions:** no djay, rekordbox, Spotify or Shazam. No Apple Music in the pictures either (the visual system keeps it out of frame).
6. **Real UI only,** from the demo library (`Tools/storeshots/demo/`: 44 fictional songs, fictional artists, generated covers). Never Nick's own library. Because every song and cover is made up, these frames carry no artwork rights problem anywhere, so the same shots can go on the website and Product Hunt (strategy.md, rule 4).
7. **App labels as the app says them:** the Song page's predicted list is **Try Next** (`song.section.tryNext`), not "Could Work Next" (an older spec name the visual system still uses).

Sizes, canvases and the pipeline are in the visual system.

## iPhone (ten)

| # | Screen (visual-system.md) | Caption | Characters |
|---|---|---|---|
| 1 | Star Map, Links, the whole sky in view | Your transitions, mapped | 24 |
| 2 | Star Map, Links, the route from Tidewater to Velvet Static lit gold | Find the way to any request (Pro) | 33 |
| 3 | Song page, Glasshouse: BPM, key, energy, Mixes Into, Try Next | Every song gets its BPM and key | 31 |
| 4 | Booth mid-night: Now is Low Orbit, three proven options with notes and cues | Know your next mix, mid-set (Pro) | 33 |
| 5 | One Song on Glasshouse, four steps each way | See where every song leads | 26 |
| 6 | The set "Friday at Kiln" with its flow chart | Plan the set, check every mix | 29 |
| 7 | Jot with "Velvet Static > Dovetail" typed, both ends picked | Save a transition in seconds | 28 |
| 8 | Star Map, Keys, the wheel full | Your library, round the key wheel | 33 |
| 9 | Paste Notes with five lines read into transitions | Paste the notes you already have | 32 |
| 10 | The Library sorted by BPM | Your library, sorted your way | 29 |

Why this order works for the search thumbnail: frame 1 is the picture nobody else has, frame 2 is the reason to pay, and frame 3 answers the first question every DJ asks of a music app (does it know BPM and key?).

## iPad (eight, portrait)

| # | Screen | Caption |
|---|---|---|
| 1 | Star Map, Links, inspector on Glasshouse | Your transitions, mapped |
| 2 | Find a Path in the sky, route lit, inspector on the route | Find the way to any request (Pro) |
| 3 | The set page, flow chart, inspector on a transition | Plan the set, check every mix |
| 4 | Booth, portrait | Know your next mix, mid-set (Pro) |
| 5 | One Song | See where every song leads |
| 6 | Keys with the inspector | Your library, round the key wheel |
| 7 | The Library table with the inspector | Every song gets its BPM and key |
| 8 | Paste Notes over the Star Map | Paste the notes you already have |

## Mac (six)

| # | Screen | Caption |
|---|---|---|
| 1 | Star Map, Links, sidebar and inspector open | Your transitions, mapped |
| 2 | The route | Find the way to any request (Pro) |
| 3 | The Library table with every column | Your library, read for you |
| 4 | The set page with the flow chart | Plan the set, check every mix |
| 5 | Keys | Your library, round the key wheel |
| 6 | Booth in its own window | Know your next mix, mid-set (Pro) |

## iPhone Duo (five)

| # | Screen | Caption |
|---|---|---|
| 1 | The open inner screen, Star Map and inspector | Your transitions, mapped |
| 2 | The route | Find the way to any request (Pro) |
| 3 | The set page | Plan the set, check every mix |
| 4 | One Song | See where every song leads |
| 5 | Tabletop Booth, half open (if track B builds it) | Know your next mix, mid-set (Pro) |

## Custom product pages

Two, for iPhone and iPad (Apple offers custom pages there, not on the Mac). Each gets its own URL for posts, bios and emails, and its own keywords from our keyword field, so it can show in search in place of the default page. Each keyword goes to one page only.

### 1. Transitions

- **For:** DJs who keep transition notes in their phone, coming from short videos, Reddit, DJ clubs and creators. The pitch is capture and the request.
- **Where to link it:** the TikTok and Instagram bio, every short video's caption, the club and creator emails.
- **Promotional text (170):**

  ```text
  Jot a transition in seconds, or Listen and let Shazam name both songs. Starhop maps every mix you trust and finds the way to any request.
  ```

  **137 of 170.**
- **Frames, in the visual system's order:** 7 Save a transition in seconds; 1 Your transitions, mapped; 5 See where every song leads; 9 Paste the notes you already have; 4 Know your next mix, mid-set (Pro); 6 Plan the set, check every mix.
- **Keywords to assign:** notes, mashup, tracklist, setlist, gig, cue.
- **Deep link:** none for 1.0, so onboarding runs first. Later, `starhop://jot`.

### 2. Harmonic mixing

- **For:** DJs searching key and Camelot terms, and beginners learning to mix in key. The pitch is BPM and key you can trust, and the key wheel.
- **Where to link it:** harmonic-mixing videos (short-videos.md, 4 and 5), r/Beatmatch answers, the support page's BPM and key section.
- **Promotional text (170):**

  ```text
  Every song with its BPM and key, read for you or set in a tap. See your library round the key wheel and check any pair before you play it.
  ```

  **138 of 170.**
- **Frames, in the visual system's order:**

  | # | Screen | Caption |
  |---|---|---|
  | 1 | Keys, the wheel full | Your library, round the key wheel |
  | 2 | Song page, Glasshouse | Every song gets its BPM and key |
  | 3 | Try Next close up, the bands and reasons (a new shot) | Know if two songs will mix |
  | 4 | The set with the key line on the chart | Keys and BPM across the whole set |
  | 5 | The route | Find the way to any request (Pro) |

- **Keywords to assign:** camelot, harmonic, mixing, key, bpm, tempo, finder, song, tap.
- **Deep link:** none for 1.0.

Apple's own numbers: sending people to a custom page lifts conversion 2.5 points on average over the default page's 1.6% (sources.md). Measure each page in App Analytics, Acquisition, and swap the weaker page's first frame after a month.

## App Preview (iPhone first)

The art director's cut: 25 seconds, silent, app footage only, with a caption band changing at each beat. These are the words for each beat. Same rules as the screenshots: no prices, Pro marked, no dated or seasonal words.

| Time | Footage (visual-system.md) | Caption |
|---|---|---|
| 0 to 4s | The sky in Links arriving, stars then lines | Your transitions, mapped |
| 4 to 9s | Tap Tidewater, double tap into One Song, tap a card and the Star Map refocuses | See where every song leads |
| 9 to 15s | Find a Path from Tidewater to Velvet Static, lit hop by hop | Find the way to any request (Pro) |
| 15 to 20s | Glasshouse's Song page: BPM, key, energy, Try Next | Every song gets its BPM and key |
| 20 to 25s | Booth: Mixed In on Low Orbit, Up Next changes | Know your next mix, mid-set (Pro) |

- **Poster frame:** 12s, the route lit (the visual system's pick). Its caption, "Find the way to any request (Pro)", stands alone as the still.
- **iPad and Mac previews:** the iPad needs its own (Apple doesn't fall back to the iPhone preview on iPad); the same five beats and captions serve. A Mac preview can wait for the first update.
