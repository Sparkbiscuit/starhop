# Famous sets as skies

A series Nick said yes to on Dec 2, 2026 ("the famous sets idea is so good... let's get right on that"). Each post is one famous DJ set lit as a route through that DJ's crate: every track from several of their documented sets around the same time, each a star coloured by its key, every transition they played a line. A set alone draws as a single line (Nick, Dec 2: "a typical artist's set is only what we hear, so we would only have one line... there obviously was picking going on"), so the crate shows what they were picking from, using only tracks and transitions they actually played. Never pad the crate with other artists' tracks or made-up transitions: that would be a claim about a real DJ we can't back.

Real names: Nick, Dec 2, "I wouldn't put real artist names in app review stuff, but anywhere else is fine." So real artists and titles in social posts, never in the app, the store or anything for App Review. It came from looking at @textrnr on X: a daily image account whose audience came for the look, so its app announcement landed. Ours uses the app's own output instead of generated art.

## Why it works for us

- It's the social cut's own galaxy, rendered in Blender from the set's real data, so it fits Nick's rule: no AI art, no stock. Nick on the first test from the app's 2D map export (Dec 2): "I wish it looked more like the sky map in the promo video... This one is a bit too simplified and cartoony." So skies are rendered like the promo, not exported from the app.
- DJs recognise the set, argue about the transitions, and ask "what app is that". That question is the funnel.
- People search for artist names on X, Instagram and Reddit, so a set by a known DJ gets found.
- It needs no time from Nick on camera, and an agent can make one a day.

## The story: same song, different night

Nick on the first Alexandra Palace preview (Dec 2): "okay, cool. Yeah, that was his set. Great. Like, why does it matter? What are we bringing to the table?" A set drawn alone only retells the tracklist. What Starhop adds is the choices: every crate is the same act's other nights, so the sky shows where they went from the same song on different nights. Two things carry the post:

- **Forks:** a song from the famous set that was also played on other nights, each time going into a different next song. This is the app's own pitch (know what to play next) shown on someone famous.
- **Go-to moves:** the same transition on two or more nights.

`Tools/promo/sets/forks.py` finds both (step 3 below). Pick the forks that tell one story. At Alexandra Palace that's the four where London went into Bangalter's own music while Dublin and Mexico City went somewhere else from the same songs. An unidentified next song (an "ID") makes a weak fork, so skip it.

Nick on Dec 2: "People on social platforms have notoriously short attention spans, so the more information we can communicate on the first slide, the better." So the story goes on slide 1, not behind a swipe.

## The post

- **Slide 1, the sky:** the art director's render: the app's own layout with the promo video's atmosphere (Tools/promo/sets/set_sky.py). The route is lit, and the chosen forks are labeled on it: the hub song, the famous night's line lit to its next song, and each other night's line fainter, ending at its song with the city underneath. Plus the title (act, venue, date) and one line of fact that states the story. Fork labels win over other route names when space is tight; those names are all in the tracklist.
- **Slide 2, one fork close up:** one star, a line per night, each ending at a named song with its city.
- **Slides 3 and 4, the tracklist:** the famous set in order.
- 2160×2700 (4:5), captions on the picture, no logo, no em dashes, plain register. On-image text goes to Nick as a string table with the slides, for his yes.
- **The caption, Nick's style (Dec 2):** he found the earlier copy "a bit too disclaimery" and suggested "Fred again.. b2b Thomas Bangalter at Alexandra Palace, visualized with Starhop. Try it today at christoforakis.com/starhop/x". So: "[act] at [venue], visualized with Starhop." then one line of the story, then the link: X "Try it today: christoforakis.com/starhop/x"; Instagram and TikTok "Try it today, link in bio." plus up to 5 hashtags. No separate disclaimer reply. No "AI", no exclamation marks.
- **Accuracy:** each key and BPM comes from a named source, noted in the CSV. Research on Dec 2 used SongBPM (Spotify's analysis; Tunebat, Beatport, Musicstax and 1001tracklists all block automated reading), checked against AcousticBrainz where it had the song, with disagreements marked DISPUTED. Leave a song keyless rather than guess. Never claim the DJ used Starhop or endorses it. No album art. Reddit posts still name the data source in the body or the first comment, because subs like r/dataisbeautiful require it.

## Where and how often

| Where | How often | Who posts | Notes |
|---|---|---|---|
| X | Daily or every other day | Agents, from Nick's Chrome | The four slides (X's limit) and the caption with the link |
| Instagram | Same | Agents | The 4-slide carousel; link in bio |
| TikTok | Same, in photo mode | Agents | Search line instead of a link until the bio allows one |
| Reddit | At most twice a week, never the same sub twice in a row | Nick pastes (agents can't open Reddit) | Disclose in the first line ("I made this with the app I'm building"). Fits: r/dataisbeautiful as [OC] (their rules want the data source and tool in a comment), the DJ's or genre's own subreddit, r/DJs only with the mods' yes. A ban sticks to Nick's name, so slower is safer |

Nick approves the format once, on the first sky. After that, skies ride in the batch like any approved series.

## How one is made

1. **Research:** the famous set and 2 to 4 other sets by the same DJ from the same year or tour, each with nearly every track identified and each song's key (as 1A to 12B) and BPM with its source. Saved as `build/marketing/sets/<slug>.csv` and `<slug>-crate-<n>.csv` (git-ignored); header comment: the set's name, event, date and tracklist source. Sets that share tracks with the famous one connect the web best.
2. **Library:** `python3 Tools/promo/sets/make_set.py build/marketing/sets/<slug>.csv build/marketing/sets/<slug>-crate-*.csv` writes `build/marketing/sets/<slug>/Starhop Demo.segue.json` (every track once, a transition for each step of each set, each set in order) and `route.txt` (the famous set's titles for the route flag). The route flag finds a stop by the first song, in ID order, whose title contains the text, so the tool numbers shorter titles first and checks every stop by that same rule (`route-check.txt`). A stop it can't find, like two same-titled songs both on the route, writes `route-FLAGGED.txt` instead and exits with an error: that set goes back to research before it reaches the art director.
3. **Story:** `python3 Tools/promo/sets/forks.py build/marketing/sets/<slug> --nights "<famous night>,<crate 1>,<crate 2>"` writes `forks.txt` (to read) and `forks.json` (song IDs for the art director). Give the nights short labels, usually the city: the default is each set's event, which can repeat (both Ultra 2013 sets say "Ultra Music Festival Miami"). Pick the forks for slide 1 and the close-up for slide 2.
4. **Render (the art director):** set_sky.py renders the sky with the route and the chosen forks, then the close-up and the tracklist slides. The art director gates every image at phone size.
5. **Post and log:** agents post approved skies and log each one in log.md with its short link (`x`, `ig`, or a Reddit code from site/links.txt).

## The first sets

Picked by research on Dec 2; CSVs in build/marketing/sets/ (git-ignored). Alexandra Palace goes first, at Nick's word on Dec 2 ("we should start with his Alexandra park USB set"); then one a day or every other day.

| Set | Crate | Songs, transitions | Route | Notes |
|---|---|---|---|---|
| Fred again.. b2b Thomas Bangalter, Alexandra Palace, 27 Feb 2026 (USB002's last night) | USB002 in Dublin (Nov 2025) and Mexico City (Dec 2025) | 122, 151 | 56 stops | 9 forks. At 4 of them London went into Bangalter's music (Billie into Digital Love, Turn On The Lights again.. into Harder, Better, Faster, Stronger, Victory Lap Five into Starboy, leavemealone into Mythologies: V. Les Amazones); Dublin and Mexico City went elsewhere. Close-up: Billie. |
| Fred again.., Boiler Room London, 2022 | Electric Forest, Montreux, All Points East (2022) | 45, 59 | 23 stops, 7 shared with the crate | Forks: Lights Out went four ways in four nights. Go-to: Turn On The Lights again.. into Jungle on all four. Three unidentified tracks, starred as ID, ID 2, ID 3, keyless. One track by an artist whose name is all glyphs: check it renders. |
| Swedish House Mafia, Ultra Miami, 2013 (the One Last Tour finale) | Ultra weekend 1, the LA live album (2013) | 47, 70 | 36 stops, 33 shared | The richest web. Raise Your Hands (artist unknown) and the Silhouettes remix are keyless. |
| Daft Punk, Alive 2007, Bercy | Coachella 2006, Lollapalooza 2007 | 29, 32 | 31 stops, 28 shared | Every tour date played nearly the same set, so the crate adds little and the forks are weak: the story is that it barely changed (30 go-to moves across the three nights). Keys are the studio versions; the live medleys' own keys are in the CSV's notes. |

Disputed keys (SongBPM vs AcousticBrainz, SongBPM kept): Greyhound, Heart Is King, Robot Rock, Together, Resurrection, Teenage Crime. Some BPMs look like detection errors (Oh Yeah 177, Superheroes 141, Human After All 136, Steam Machine 92); they don't change a sky, but don't quote them.
