# Famous sets as skies

A series Nick said yes to on Dec 2, 2026 ("the famous sets idea is so good... let's get right on that"). Each post is one famous DJ set's tracklist drawn as a Starhop sky: every song a star coloured by its key, every transition a line. It came from looking at @textrnr on X: a daily image account whose audience came for the look, so its app announcement landed. Ours uses the app's own output instead of generated art.

## Why it works for us

- It's real app output, so it fits Nick's rule: app footage and real DJ footage only, never AI art or stock.
- DJs recognise the set, argue about the transitions, and ask "what app is that". That question is the funnel.
- People search for artist names on X, Instagram and Reddit, so a set by a known DJ gets found.
- It needs no time from Nick on camera, and an agent can make one a day.

## The post

- **The image:** the set's sky from the Star Map (Links or Keys view, whichever reads better for that set), 4:5 for Instagram and X, plus the set's share card when the route is the story. No logo on the sky itself; the share card already carries "Made with Starhop".
- **The caption is the facts, plainly:** "[DJ] at [event or venue], [year]. [n] songs." One line of observation can follow if it's true and interesting ("Nine of the first ten stay within one step of 8A"). No pitch in the caption, no "AI", no exclamation marks.
- **Every post's first reply or comment** (X, Instagram) or the post body (Reddit) says what it is: "Made with Starhop, the app I'm building. Keys from Beatport." plus the short link.
- **Accuracy:** each key and BPM comes from a named source (Beatport, Tunebat or similar), noted in the CSV. Leave a song keyless rather than guess. Never claim the DJ used Starhop or endorses it. No album art (the sky has none).

## Where and how often

| Where | How often | Who posts | Notes |
|---|---|---|---|
| X | Daily or every other day | Agents, from Nick's Chrome | Image plus the caption; the link goes in a reply |
| Instagram | Same | Agents | Single image or a 2-slide carousel (sky, then share card); link in bio |
| TikTok | Same, in photo mode | Agents | Search line instead of a link until the bio allows one |
| Reddit | At most twice a week, never the same sub twice in a row | Nick pastes (agents can't open Reddit) | Disclose in the first line ("I made this with the app I'm building"). Fits: r/dataisbeautiful as [OC] (their rules want the data source and tool in a comment), the DJ's or genre's own subreddit, r/DJs only with the mods' yes. A ban sticks to Nick's name, so slower is safer |

Nick approves the format once, on the first sky. After that, skies ride in the batch like any approved series.

## How one is made

1. **Research:** a tracklist with nearly every track identified, each song's key (as 1A to 12B) and BPM with its source, saved as `build/marketing/sets/<slug>.csv` (git-ignored). Header comment: the set's name, event, date and tracklist source.
2. **Library:** `python3 Tools/promo/sets/make_set.py build/marketing/sets/<slug>.csv` writes `build/marketing/sets/<slug>/Starhop Demo.segue.json`: the songs, a transition for each step of the set, and the set itself in order.
3. **Render (the art director):** launch the app's debug build in the simulator with `-StarhopDemoStore YES -StarhopDemoStoreDir build/marketing/sets/<slug>` and `-StarhopSkyBanner <png>` for the sky, or `-StarhopShareCard <png>` with the set flags for the card (App/Debug/DebugLaunch.swift lists both). The art director gates every image at phone size.
4. **Post and log:** agents post approved skies and log each one in log.md with its short link (`x`, `ig`, or a Reddit code from site/links.txt).

## The first sets

Picked by research on Dec 2 (CSV paths in build/marketing/sets/). The first sky goes to Nick for his yes on the format; then one a day or every other day.
