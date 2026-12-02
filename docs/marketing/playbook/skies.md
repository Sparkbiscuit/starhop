# Famous sets as skies

A series Nick said yes to on Dec 2, 2026 ("the famous sets idea is so good... let's get right on that"). Each post is one famous DJ set lit as a route through that DJ's crate: every track from several of their documented sets around the same time, each a star coloured by its key, every transition they played a line. A set alone draws as a single line (Nick, Dec 2: "a typical artist's set is only what we hear, so we would only have one line... there obviously was picking going on"), so the crate shows what they were picking from, using only tracks and transitions they actually played. Never pad the crate with other artists' tracks or made-up transitions: that would be a claim about a real DJ we can't back.

Real names: Nick, Dec 2, "I wouldn't put real artist names in app review stuff, but anywhere else is fine." So real artists and titles in social posts, never in the app, the store or anything for App Review. It came from looking at @textrnr on X: a daily image account whose audience came for the look, so its app announcement landed. Ours uses the app's own output instead of generated art.

## Why it works for us

- It's the social cut's own galaxy, rendered in Blender from the set's real data, so it fits Nick's rule: no AI art, no stock. Nick on the first test from the app's 2D map export (Dec 2): "I wish it looked more like the sky map in the promo video... This one is a bit too simplified and cartoony." So skies are rendered like the promo, not exported from the app.
- DJs recognise the set, argue about the transitions, and ask "what app is that". That question is the funnel.
- People search for artist names on X, Instagram and Reddit, so a set by a known DJ gets found.
- It needs no time from Nick on camera, and an agent can make one a day.

## The post

- **The image:** the art director's Blender galaxy (Tools/promo/sets/set_sky.py, reusing Tools/video/flight.py and blender/sky.py): the crate's songs as stars round the disc by key (minor keys on an arm's inner band, major on its outer), keyless songs as white stars in the core's haze, every crate transition a dim tube, and the famous set's route lit in its keys' colours. A still, 2160×2700 cut to 4:5, the camera low along the disc looking down the route; names drawn after the render (the first and last songs, then stops in clear sky; never overlapping or cut); no logo. An EEVEE preview goes to Nick first, then a Cycles still (8 to 12 minutes on his Mac). A 10 to 15 second flight along the route can follow for Reels and TikTok.
- **The caption is the facts, plainly:** "[DJ] at [event or venue], [year], lit through [n] tracks from [m] of their [year] sets." One line of observation can follow if it's true and interesting ("Nine of the first ten stay within one step of 8A"). No pitch in the caption, no "AI", no exclamation marks.
- **Every post's first reply or comment** (X, Instagram) or the post body (Reddit) says what it is, honestly, since the image is our render of the set and not an app screen: "[DJ]'s [set] as a Starhop sky. Keys from Spotify's analysis." plus the short link. Never "made in the app".
- **Accuracy:** each key and BPM comes from a named source, noted in the CSV. Research on Dec 2 used SongBPM (Spotify's analysis; Tunebat, Beatport, Musicstax and 1001tracklists all block automated reading), checked against AcousticBrainz where it had the song, with disagreements marked DISPUTED. Leave a song keyless rather than guess. Never claim the DJ used Starhop or endorses it. No album art (the sky has none).

## Where and how often

| Where | How often | Who posts | Notes |
|---|---|---|---|
| X | Daily or every other day | Agents, from Nick's Chrome | Image plus the caption; the link goes in a reply |
| Instagram | Same | Agents | Single image or a 2-slide carousel (sky, then share card); link in bio |
| TikTok | Same, in photo mode | Agents | Search line instead of a link until the bio allows one |
| Reddit | At most twice a week, never the same sub twice in a row | Nick pastes (agents can't open Reddit) | Disclose in the first line ("I made this with the app I'm building"). Fits: r/dataisbeautiful as [OC] (their rules want the data source and tool in a comment), the DJ's or genre's own subreddit, r/DJs only with the mods' yes. A ban sticks to Nick's name, so slower is safer |

Nick approves the format once, on the first sky. After that, skies ride in the batch like any approved series.

## How one is made

1. **Research:** the famous set and 2 to 4 other sets by the same DJ from the same year or tour, each with nearly every track identified and each song's key (as 1A to 12B) and BPM with its source. Saved as `build/marketing/sets/<slug>.csv` and `<slug>-crate-<n>.csv` (git-ignored); header comment: the set's name, event, date and tracklist source. Sets that share tracks with the famous one connect the web best.
2. **Library:** `python3 Tools/promo/sets/make_set.py build/marketing/sets/<slug>.csv build/marketing/sets/<slug>-crate-*.csv` writes `build/marketing/sets/<slug>/Starhop Demo.segue.json` (every track once, a transition for each step of each set, each set in order) and `route.txt` (the famous set's titles for the route flag). The route flag finds a stop by the first song, in ID order, whose title contains the text, so the tool numbers shorter titles first and checks every stop by that same rule (`route-check.txt`). A stop it can't find, like two same-titled songs both on the route, writes `route-FLAGGED.txt` instead and exits with an error: that set goes back to research before it reaches the art director.
3. **Render (the art director):** set_sky.py reads `build/marketing/sets/<slug>/Starhop Demo.segue.json` and the route, lays the galaxy out with flight.py and renders with sky.py: EEVEE preview, then Cycles after Nick's yes on the format. The art director gates every image at phone size. (The app's own export, `-StarhopSkyBanner` with `-StarhopSkyBannerRoute`, still works for quick checks, but it isn't the series' look.)
4. **Post and log:** agents post approved skies and log each one in log.md with its short link (`x`, `ig`, or a Reddit code from site/links.txt).

## The first sets

Picked by research on Dec 2; CSVs in build/marketing/sets/ (git-ignored). The first sky goes to Nick for his yes on the format; then one a day or every other day.

| Set | Crate | Songs, transitions | Route | Notes |
|---|---|---|---|---|
| Fred again.., Boiler Room London, 2022 | Electric Forest, Montreux, All Points East (2022) | 45, 59 | 23 stops, 7 shared with the crate | Three unidentified tracks, starred as ID, ID 2, ID 3, keyless. One track by an artist whose name is all glyphs: check it renders. |
| Swedish House Mafia, Ultra Miami, 2013 (the One Last Tour finale) | Ultra weekend 1, the LA live album (2013) | 47, 70 | 36 stops, 33 shared | The richest web. Raise Your Hands (artist unknown) and the Silhouettes remix are keyless. |
| Daft Punk, Alive 2007, Bercy | Coachella 2006, Lollapalooza 2007 | 29, 32 | 31 stops, 28 shared | Every tour date played nearly the same set, so the crate adds little: likely a Keys-view picture of the route round the wheel. Keys are the studio versions; the live medleys' own keys are in the CSV's notes. |

Disputed keys (SongBPM vs AcousticBrainz, SongBPM kept): Greyhound, Heart Is King, Robot Rock, Together, Resurrection, Teenage Crime. Some BPMs look like detection errors (Oh Yeah 177, Superheroes 141, Human After All 136, Steam Machine 92); they don't change a sky, but don't quote them.
