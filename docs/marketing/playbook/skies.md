# Famous sets as skies

A series Nick said yes to on Dec 2, 2026 ("the famous sets idea is so good... let's get right on that"). Each post is one famous DJ set lit as a route through that DJ's crate: every track from several of their documented sets around the same time, each a star coloured by its key, every transition they played a line. A set alone draws as a single line (Nick, Dec 2: "a typical artist's set is only what we hear, so we would only have one line... there obviously was picking going on"), so the crate shows what they were picking from, using only tracks and transitions they actually played. Never pad the crate with other artists' tracks or made-up transitions: that would be a claim about a real DJ we can't back.

Real names: Nick, Dec 2, "I wouldn't put real artist names in app review stuff, but anywhere else is fine." So real artists and titles in social posts, never in the app, the store or anything for App Review. It came from looking at @textrnr on X: a daily image account whose audience came for the look, so its app announcement landed. Ours uses the app's own output instead of generated art.

**Dec 3:** skies are now an occasional set piece, not a daily series, and in social stills they look like the app's own Star Map. Each sky's caption is a proposed line for Nick's yes. voice.md has the rules; the sections below were updated to match.

## Why it works for us

- It's the social cut's own galaxy, rendered in Blender from the set's real data, so it fits Nick's rule: no AI art, no stock. Nick on the first test from the app's 2D map export (Dec 2): "I wish it looked more like the sky map in the promo video... This one is a bit too simplified and cartoony." So skies are rendered like the promo, not exported from the app. On Dec 3 that changed for social stills (voice.md): the app's own Star Map renderer at the app's strength, with only the faint nebula the app draws, and no painted clouds or extra glow. The cartoony part of the Dec 2 export was its proportions, not the renderer. At the phone's scale, the app's lines went fat and the lit route's labels piled up. At the iPad's scale it looks like the app's own lit-route screen, and Nick said yes to that with sky #2, Swedish House Mafia at Ultra 2013 (Dec 3: "Yes, as proposed").
- DJs recognise the set, argue about the transitions, and ask "what app is that". That question is the funnel.
- People search for artist names on X, Instagram and Reddit, so a set by a known DJ gets found.
- It needs no time from Nick on camera. An agent could make one a day, but they go up occasionally (voice.md).

## The story: same song, different night

Nick on the first Alexandra Palace preview (Dec 2): "okay, cool. Yeah, that was his set. Great. Like, why does it matter? What are we bringing to the table?" A set drawn alone only retells the tracklist. What Starhop adds is the choices: every crate is the same act's other nights, so the sky shows where they went from the same song on different nights. Two things carry the post:

- **Forks:** a song from the famous set that was also played on other nights, each time going into a different next song. This is the app's own pitch (know what to play next) shown on someone famous.
- **Go-to moves:** the same transition on two or more nights.

`Tools/promo/sets/forks.py` finds both (step 3 below). Pick the forks that tell one story. At Alexandra Palace that's the four where London went into Bangalter's own music while Dublin and Mexico City went somewhere else from the same songs. An unidentified next song (an "ID") makes a weak fork, so skip it.

Nick on Dec 2: "People on social platforms have notoriously short attention spans, so the more information we can communicate on the first slide, the better." So the story goes on slide 1, not behind a swipe.

## The post

- **Slide 1, the sky:** the crate as the app itself draws it, from the Debug build's own sky export (step 4). The famous night is lit as the app lights a route, with the app's own name on every star of it. The other nights' songs and transitions stay dimmed, as the app dims everything off a route. On top goes the title block, with the act, venue and date and nothing else. The forks show as the dimmed lines leaving the lit route, and they aren't labelled: the app lights one route and names every stop on it, so there's no room for another night's names or cities. The story goes in Nick's line instead.
- **Slide 2, one fork close up:** no longer made, now that the forks aren't labelled (Dec 3).
- **Slides 3 and 4, the tracklist:** the famous set in order.
- 2160×2700 (4:5), captions on the picture, no logo, no "visualized with Starhop", no availability line, no em dashes, plain register. The layout changes from sky to sky. On-image text goes to Nick as a string table with the slides, for his yes.
- **The caption (Dec 3, voice.md):** one proposed line for Nick's yes, reacting to the sky the way he'd text a friend about it. The forks story is what the picture shows, so the caption doesn't retell it. The act, venue and date can lead if that reads naturally. No "visualized with Starhop", no "Try it today", no link line; the profile link does that. Zero to three hashtags on Instagram and TikTok, none on X. This replaces the Dec 2 caption ("[act] at [venue], visualized with Starhop.", a story line and "Try it today"), Nick's own wording, which he overruled on Dec 3.
- **Accuracy:** each key and BPM comes from a named source, noted in the CSV. Research on Dec 2 used SongBPM (Spotify's analysis; Tunebat, Beatport, Musicstax and 1001tracklists all block automated reading), checked against AcousticBrainz where it had the song, with disagreements marked DISPUTED. Leave a song keyless rather than guess. Never claim the DJ used Starhop or endorses it. No album art. Reddit posts still name the data source in the body or the first comment, because subs like r/dataisbeautiful require it.

## Where and how often

| Where | How often | Who posts | Notes |
|---|---|---|---|
| X | Occasionally, never right after another designed post (voice.md) | Agents, from Nick's Chrome | The four slides (X's limit) and Nick's line; no link line |
| Instagram | Same | Agents | The 4-slide carousel; the bio carries the link |
| TikTok | Same, in photo mode | Nick, from his phone, until a web post is seen to work (two web posts silently failed Dec 3) | No link line |
| Reddit | At most twice a week, never the same sub twice in a row | Nick writes and posts (agents can't open Reddit; Dec 3, voice.md) | Disclose in the first line ("I made this with the app I'm building"). Fits: r/dataisbeautiful as [OC] (their rules want the data source and tool in a comment), the DJ's or genre's own subreddit, r/DJs only with the mods' yes. A ban sticks to Nick's name, so slower is safer |

Nick approved the format with sky #1 (Dec 3). Each later sky's line still gets his yes (voice.md).

## How one is made

1. **Research:** the famous set and 2 to 4 other sets by the same DJ from the same year or tour, each with nearly every track identified and each song's key (as 1A to 12B) and BPM with its source. Saved as `build/marketing/sets/<slug>.csv` and `<slug>-crate-<n>.csv` (git-ignored); header comment: the set's name, event, date and tracklist source. Sets that share tracks with the famous one connect the web best.
2. **Library:** `python3 Tools/promo/sets/make_set.py build/marketing/sets/<slug>.csv build/marketing/sets/<slug>-crate-*.csv` writes `build/marketing/sets/<slug>/Starhop Demo.segue.json` (every track once, a transition for each step of each set, each set in order) and `route.txt` (the famous set's titles for the route flag). The route flag finds a stop by the first song, in ID order, whose title contains the text, so the tool numbers shorter titles first and checks every stop by that same rule (`route-check.txt`). A stop it can't find, like two same-titled songs both on the route, writes `route-FLAGGED.txt` instead and exits with an error: that set goes back to research before it reaches the art director.
3. **Story:** `python3 Tools/promo/sets/forks.py build/marketing/sets/<slug> --nights "<famous night>,<crate 1>,<crate 2>"` writes `forks.txt` (to read) and `forks.json` (song IDs for the art director). Give the nights short labels, usually the city: the default is each set's event, which can repeat (both Ultra 2013 sets say "Ultra Music Festival Miami"). The forks aren't labelled on the sky, so they're what Nick's line can react to.
4. **Render (the art director):**
   1. `CHECKOUT=<a checkout with an iOS Debug build> Tools/promo/sets/app_sky.sh build/marketing/sets/<slug> <sky.png>` loads the crate as the demo library on the phone simulator. It lights route.txt and writes the app's own sky at 2160×2700.
   2. The default scale is 3, the iPad's proportions. At 5, the phone's, the lines go fat and the route's labels pile up (Dec 2). On Ultra 2013, 3.5 and 4 already collided. For a bigger crate, go lower, never higher.
   3. The fourth argument moves the rectangle the stars fill, to leave the title its room somewhere else.
   4. Then `Tools/promo/sets/title.swift` puts the act, venue and date on in SF Pro (its header has the flags). Put the block where the chart leaves room, and somewhere other than the last sky's. Alexandra Palace had it centred at the top. Ultra 2013 had it left-aligned at the upper right, `X=0.52 Y=0.055 WIDTH=0.44 SIZE=92`.
   5. The art director gates every image at phone size, including the app's labels: no two run into each other.
   6. The tracklist slides come from `tracklist.swift`, as before.
   7. `set_sky.py`, the Blender render with painted gas, is retired for social stills.
5. **Post and log:** agents post approved skies and log each one in log.md with its short link (`x`, `ig`, or a Reddit code from site/links.txt).

## The first sets

Picked by research on Dec 2; CSVs in build/marketing/sets/ (git-ignored). Alexandra Palace goes first, at Nick's word on Dec 2 ("we should start with his Alexandra park USB set"); then occasionally (voice.md). Sky #1 went up Dec 3.

| Set | Crate | Songs, transitions | Route | Notes |
|---|---|---|---|---|
| Fred again.. b2b Thomas Bangalter, Alexandra Palace, 27 Feb 2026 (USB002's last night) | USB002 in Dublin (Nov 2025) and Mexico City (Dec 2025) | 122, 151 | 56 stops | 9 forks. At 4 of them London went into Bangalter's music (Billie into Digital Love, Turn On The Lights again.. into Harder, Better, Faster, Stronger, Victory Lap Five into Starboy, leavemealone into Mythologies: V. Les Amazones); Dublin and Mexico City went elsewhere. Close-up: Billie. |
| Fred again.., Boiler Room London, 2022 | Electric Forest, Montreux, All Points East (2022) | 45, 59 | 23 stops, 7 shared with the crate | Forks: Lights Out went four ways in four nights. Go-to: Turn On The Lights again.. into Jungle on all four. Three unidentified tracks, starred as ID, ID 2, ID 3, keyless. One track by an artist whose name is all glyphs: check it renders. |
| Swedish House Mafia, Ultra Miami, 2013 (the One Last Tour finale) | Ultra weekend 1, the LA live album (2013) | 47, 70 | 36 stops, 33 shared | The richest web. Raise Your Hands (artist unknown) and the Silhouettes remix are keyless. |
| Daft Punk, Alive 2007, Bercy | Coachella 2006, Lollapalooza 2007 | 29, 32 | 31 stops, 28 shared | Every tour date played nearly the same set, so the crate adds little and the forks are weak: the story is that it barely changed (30 go-to moves across the three nights). Keys are the studio versions; the live medleys' own keys are in the CSV's notes. |

Disputed keys (SongBPM vs AcousticBrainz, SongBPM kept): Greyhound, Heart Is King, Robot Rock, Together, Resurrection, Teenage Crime. Some BPMs look like detection errors (Oh Yeah 177, Superheroes 141, Human After All 136, Steam Machine 92); they don't change a sky, but don't quote them.
