# Store screenshots, custom product pages and the App Preview

The captions for every store frame. The screens, the order, the look and the demo library are the art director's ([../store/visual-system.md](../store/visual-system.md)); this file fills its caption slots, frame for frame, and the visual system says these words win. Copy follows [../plan.md](../plan.md), section 3; the Nov 28 message hierarchy is in [../archive/strategy.md](../archive/strategy.md), history only.

## Rules for every caption

1. **The first three tell the whole story** on their own, because search results show only them: (1) know what to play next; (2) your transitions, mapped; (3) it gets you to any request (1.1.1). Everything after is one benefit per frame.
2. **One caption, no subline.** The visual system allows no smaller second line and no other text in the frame, so each caption is the whole message: at most about 34 characters, so it fits two balanced lines in New York Bold. Sentence case, no closing period.
3. **Pro features say "(Pro)" in the caption** (App Review 2.3.2), since there's no room for a separate tag. Frames 2 and 4 carry it everywhere, and the preview's Pro beats too.
4. **No prices** anywhere in a frame (App Review 2.3.7).
5. **No third-party names in captions:** no djay, rekordbox, Spotify or Shazam. No Apple Music in the pictures either (the visual system keeps it out of frame).
6. **Real UI only,** from the demo library (`Tools/storeshots/demo/`: 44 fictional songs, fictional artists, generated covers). Never Nick's own library. Because every song and cover is made up, these frames carry no artwork rights problem anywhere, so the same shots can go on the website and Product Hunt (archive/strategy.md, rule 4).
7. **App labels as the app says them:** the Song page's predicted list is **Try Next** (`song.section.tryNext`), not "Could Work Next" (an older spec name the visual system still uses).

Sizes, canvases and the pipeline are in the visual system.

## iPhone (ten)

| # | Screen (visual-system.md) | Caption | Characters |
|---|---|---|---|
| 1 | Song page, Golden Mile: key, BPM, energy, two saved Mixes Into, Try Next (1.1.1) | Know what to play next | 22 |
| 2 | Star Map, Links, the whole sky in view | Your transitions, mapped | 24 |
| 3 | Star Map, Links, the route from Tidewater to Velvet Static lit | Find the way to any request (Pro) | 33 |
| 4 | Booth mid-night: Now is Low Orbit, three proven options with notes and cues | Know your next mix, mid-set (Pro) | 33 |
| 5 | One Song on Glasshouse, four steps each way | See where every song leads | 26 |
| 6 | The set "Friday at Kiln" with its flow chart | Plan the set, check every mix | 29 |
| 7 | Jot with "Velvet Static > Dovetail" typed, both ends picked | Save a transition in seconds | 28 |
| 8 | Star Map, Keys, the wheel full | Your library on the key wheel | 29 |
| 9 | Paste Notes with five lines read into transitions | Paste the notes you already have | 32 |
| 10 | Read Screenshots: a notes screenshot and a tracklist read into transitions (1.1; was the Library sorted by BPM until the lead's swap, 2026-12-02) | Read a tracklist from a screenshot | 34 |

Why this order works for the search thumbnail (1.1.1, Nick's yes, 2026-12-05): frame 1 shows a DJ tool at a glance, what to play next from your own saved mixes and Try Next; frame 2 is the picture nobody else has; frame 3 is the reason to pay. Until 1.1.1 the sky led, then the route, then the Song page as "Every song gets its BPM and key", which now stays on iPad's frame 7.

## iPad (eight, portrait)

| # | Screen | Caption |
|---|---|---|
| 1 | Star Map, Links, inspector on Glasshouse | Your transitions, mapped |
| 2 | Find a Path in the sky, route lit, inspector on the route | Find the way to any request (Pro) |
| 3 | The set page, flow chart, inspector on a transition | Plan the set, check every mix |
| 4 | Booth, portrait | Know your next mix, mid-set (Pro) |
| 5 | One Song | See where every song leads |
| 6 | Keys with the inspector | Your library on the key wheel |
| 7 | The Library table with the inspector | Every song gets its BPM and key |
| 8 | Paste Notes over the Star Map | Paste the notes you already have |

## Mac (six)

| # | Screen | Caption |
|---|---|---|
| 1 | Star Map, Links, sidebar and inspector open | Your transitions, mapped |
| 2 | The route | Find the way to any request (Pro) |
| 3 | The Library table with every column | Your library, read for you |
| 4 | The set page with the flow chart | Plan the set, check every mix |
| 5 | Keys | Your library on the key wheel |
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

Three for 1.1, one per video series (docs/plans/1.1.md), for iPhone and iPad (Apple offers custom pages there, not on the Mac). Each has its own URL for that series' posts and bios: the campaign link plus `&ppid=` with the page's ID (the lead made the shells on Dec 1). Each also has its own keywords, so it can show in search in place of the default page; each keyword goes to one page only. Three frames each, one moment per frame, in the order the series tells it. The frames are made by `Tools/storeshots/pages.sh` (pages.txt and pages.json, from the demo store), and the captions follow the rules above.

The IDs below are the pages' own, the `ppid` in a link (each page's URL in App Store Connect ends with it). Until 2026-12-02 these docs carried each page's first version's ID instead, which App Store Connect doesn't take as a `ppid`. The frames are uploaded with `Tools/release/asc.py screenshots --page <page ID>`.

### 1. Requests: The Route (`ct=series-route`, page 34a7a5cd-9870-48be-9ff9-8c7ea935dcb9)

- **For:** working DJs who get requests and plan gigs.
- **Keywords:** gig, set, cue, planner.

| # | Screen | Caption |
|---|---|---|
| 1 | Booth mid-set, a request three hops away ("Path to Velvet Static, 3 hops, 2 untried") | Take any request mid-set (Pro) |
| 2 | The Star Map, the route lit from Tidewater to Velvet Static | Find the way to any request (Pro) |
| 3 | The set "Friday at Kiln" with its flow chart | Plan the set, check every mix |

### 2. Notes: Notes to Night Sky (`ct=series-notes`, page 93b341d1-93d0-4503-90d5-8c29f0f1dfe2)

- **For:** DJs whose transitions live in a notes app.
- **Keywords:** notes, tracklist, setlist, mashup.

| # | Screen | Caption |
|---|---|---|
| 1 | Paste Notes, five lines read into transitions | Paste the notes you already have |
| 2 | Read Screenshots: a screenshot of a notes page of mixes, read into transitions (a plain picture drawn from the demo library, never another app's look) | Read a tracklist from a screenshot |
| 3 | The Star Map in Links | Your transitions, mapped |

Frame 2 waits on Read Screenshots passing a "A > B" line to Paste Notes as a transition (asked of the lead, 2026-12-02).

### 3. Beginners: Will These Mix? and Learning in Public (`ct=series-mix`, page 3e7a627e-ed52-484d-b359-aa3c894345ea)

- **For:** DJs learning to mix in key.
- **Keywords:** harmonic, mixing, key, bpm, wheel, tempo.

| # | Screen | Caption |
|---|---|---|
| 1 | A song's Try Next, the bands and their reasons | Will these two mix? Here's why |
| 2 | The Song page, Glasshouse (iPhone); the Library with the inspector (iPad) | Every song gets its BPM and key |
| 3 | The Star Map in Keys | Your library on the key wheel |

Frame 1 waits on Try Next's reasons reading whole: built from whole clauses like the pair card's, never "…" (asked of the lead, 2026-12-02).

Apple's own numbers: sending people to a custom page lifts conversion 2.5 points on average over the default page's 1.6% (sources.md). Measure each page in App Analytics, Acquisition, and swap the weakest page's first frame after a month.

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
