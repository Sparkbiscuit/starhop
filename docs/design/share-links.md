# Share links

**For 1.1** (Nick, 2026-12-01: 1.1 submits Thursday, Dec 4). Written 2026-12-01, late night, by the art director, for the lead and Codex. Art director's calls throughout; Nick may overrule.

A shared share card (share-card.md) carries a link. Tapped by someone with Starhop, it opens the set or path in the app, ready to add. Tapped by someone without it, it opens a page that draws the same sky and offers the App Store. The whole set travels inside the link, after the `#`, so it never reaches a server: the App Store's "Data Not Collected" stands, and the site stays static.

## The link

`https://christoforakis.com/starhop/s#v1.<payload>`

- **The payload** is JSON, deflated (raw DEFLATE, no header), then base64url without padding. `v1.` versions it; a reader that meets another version says the link is from a newer Starhop (below).
- **The JSON:**

```json
{
  "k": "set",                 // "set" or "path" (a chain is a set; a path is Find a Path's route)
  "n": "Friday at Kiln",      // the name: a set's or chain's own; a path's route.chainName ("Velvet Static to Tidewater")
  "r": 0.5625,                // the map band's height over its width, so `p` frames at its true shape (0.5625 if absent)
  "s": [                      // the songs, in order
    { "t": "Lemonade Lido", "a": "Pablo Serrat", "k": "7B", "b": 115, "am": "1599999999", "p": [0.18, 0.12] }
  ],
  "l": [[0, 1, "blend"], [1, 2, null]]   // links: from index, to index, technique or null
}
```

- `k` is the Camelot code whatever notation the sender uses; the reader shows it in the reader's notation. A key that's unknown is left out; so is a BPM. `am` is the Apple Music catalog ID when the song has one.
- `p` is the star's place on the sender's card, 0 to 1 across and down the band its stars were framed into, so the app's preview and the web page draw the same sky without a layout pass of their own. That's the card's map band (share-card.md, The map band) for a path, and for a set the map band grown 24 pt at each end (`CardCamera.namelessBand`), since a set's stars take the band's whole height; `r` is that band's shape. Either way the stars sit 30 pt from its sides and 24 pt from its ends.
- **Never in the link:** notes, ratings, play counts, dates, file names, anything about the sender. Links carry the technique only, since it's the shape of the mix, not an opinion of it.
- **Size:** a 12-song set is about 900 bytes of fragment; 100 songs about 6 KB. Past 100 songs the link carries the first 100 and `"m": <how many more>`.
- **What the app reads** (the 1.1 review): 100 songs, `m` up to 10,000, 300 distinct links, and each name, title and artist cut to 200 characters and 1,024 bytes of UTF-8. A link given twice comes in once and a song linked to itself is dropped. More songs, a bigger `m` or more links and the link is broken. The app writes within the same bounds.

**The message** with the card becomes `shareCard.message` "Made with Starhop: " and the link. Stories and TikTok drop the text, as before; Messages, AirDrop and Mail keep it. The campaign link (pt=129157358) moves to the web page's badge, with `ct=sharelink`.

**Universal link:** christoforakis.com's `apple-app-site-association` claims `/starhop/s` (and anything under it) for the app; the lead's part, with the site deploy.

## In the app: the shared sheet

Opening the link (or tapping it in Messages with Starhop installed) opens a sheet over wherever the person is. It never moves the Star Map, the Library or a set.

**Layout, iPhone** (a `.large` sheet, the night as its ground, as every sheet over the map):
- **The toolbar:** Cancel at the leading edge; at the trailing edge **Add**, the sheet's one gold word (toolbar tint, not a filled button), off until the songs are matched.
- **The sky, 220 pt tall, full width:** the shared stars at their `p` places, drawn by the share card's own still renderer (StarMapSnapshot) on its own small night: key-coloured stars, the links between them lit as a path in their keys' colours, the lane at 3 times, no names. The stars are framed into the sky with 24 pt top and bottom and 30 pt at the sides, as the card's band. It fades to the night over its last 24 pt so the type below sits on plain ground.
- **The title** under the sky, 20 pt from the screen's leading edge: the shared name, 24 pt bold `ink1`, two lines at most, a path broken after " to " as the card does.
- **The summary:** `shareCard.pathSummary` or `setSummary` (the card's own words, "12 songs, 115 to 130 BPM"), 15 pt `ink2`.
- **What adding does,** one line 15 pt `ink2`, 12 pt under: `shared.adds` "Adds %1$lld new songs and %2$lld transitions as ideas." With nothing new: `shared.allHere` "Every song's already in your library." (Add still adds the transitions, as ideas, and the set.)
- **The rows,** as Paste Notes' review draws them (PasteNotesSheet): the key code in its colour, the title 17 pt semibold, the artist 15 pt `ink2` under it, the BPM at the trailing edge in monospaced digits, and under the artist the row's state in 13 pt:
  - **In your library:** `checkmark` and `shared.inLibrary` "In your library", `ink2`. Matched by Apple Music ID, else by title and artist as Paste Notes matches.
  - **New:** nothing under the artist. It's added with what the link carries, and the catalog fills the rest (artwork, a preview, the analysis) as an Apple Music add does.
  - **Not in Apple Music:** `shared.notInCatalog` "Not in Apple Music", `ink2`. It's added as typed, with its key and BPM from the link, as Paste Notes' "Keep as Typed".
- No row is tappable but the artwork's play button (the catalog's preview), as in the review.

**iPad and the Mac:** the same, as a form sheet 540 pt wide, its sky 240 pt tall; on the Mac, Add is the default button (Return) and Cancel answers Escape.

**Adding:**
- Songs always come in, on every plan.
- The transitions come in as **ideas** (dashed on the map until tried): the person hasn't played them yet.
- A set comes in as a set, named as shared; a second "Friday at Kiln" becomes "Friday at Kiln 2", as a duplicated set is named. A path comes in as its songs and its transitions, no chain.
- **Over Free's limits** (one set, 20 transitions; `plans.reassurance`): Add opens the Plans sheet first, with the matching headline (`plans.headline.setLimit` "Make your second set." or `transitionLimit`). Continue Free adds the songs and the transitions that fit, and leaves the set out; the sheet's line says so before the tap: `shared.overLimit` "Free holds one set, so this adds its songs and transitions." Viewing is always free.
- **After Add:** the sheet goes, and the Star Map shows the first shared song, selected, as Show in Star Map does (N14), with the new dashed ideas in view. A set also lands in Sets.

**States:**
- **Matching** (under 300 ms, nothing shows; longer, the summary line reads `pasteNotes.matching` "Matching 3 of 12" and Add waits).
- **A broken link** (it doesn't decode): the sheet shows only the night, a 22 pt bold title `shared.broken.title` "This link didn't come through whole" and 15 pt `ink2` `shared.broken.line` "Ask for it again, or for the picture." Cancel only.
- **A link from a newer Starhop** (`v2.` and up): `shared.newer.title` "This link is from a newer Starhop" and `import.error.newer.message` "Update Starhop, then try again."

## Without the app: the shared page

`christoforakis.com/starhop/s/` (index.html, static). Its script reads `location.hash`; nothing is sent anywhere. Built from the site's own parts (site.md, site-sky.md): the header with the wordmark, the hero's sky behind everything, the system face for text.

**Desktop (wider than 700 px):**
- The sky full bleed, as the hero's.
- **The map,** left 58% of the site's 1120 px column (`.wrap`, so the map starts under the logo and the rows end under the nav): starmap.js draws the shared stars at their `p` places with the path lit, in a box 4:3, the stars framed with 6% at every side. starmap.js gains `StarMap.draw(canvas, chart)`, taking a chart object in its own shape (stars with place and colour, links), so the page builds the chart from the payload and the hero keeps fetching starmap.json. The pointer light works as on the hero.
- **The words,** right 42%, top-aligned with the map: the name 40 px semibold, the summary 18 px at 70% white, then the rows as the card's (key in its colour, title, BPM), 16 px, 28 px apart, 12 at most with "and 9 more" after. A long title wraps under itself, never cut with an ellipsis. Each title links to its song on Apple Music (`music.apple.com/song/<am>`) when the link carries an ID; no underline until hover, and on touch the whole row is the link.
- **Under the rows,** 32 px down: "Open this in Starhop to add it to your library." 16 px, and under it Apple's "Download on the App Store" badge (site/img/app-store-badge.svg, unaltered, 40 px tall) linking to the store with `pt=129157358&ct=sharelink&mt=8`.

**Phone (700 px and under):** one column, 20 px margins: the name, the summary, the map 4:3 full width, the rows, the line and the badge. The badge sits above the fold at 390 × 844 only if the set is short; it isn't pinned.

**States:**
- **No fragment, or one that doesn't decode:** the map isn't drawn; the words read "This link didn't come through whole." and "Ask for it again, or download Starhop and make your own." with the badge.
- **No script:** a `<noscript>` line, "This page needs JavaScript to show the shared set.", and the badge.
- **A newer version:** "This link is from a newer Starhop." and the badge.
- `<title>` is "A set on Starhop" (the page can't read the fragment for link previews; Messages shows the site's og.png). `noindex`.

**The gate:** gate-map.mjs at 1440, 1024, 390 wide with a 12-song set, a 2-song path, a 100-song set, a broken link and no script.

## Words (new)

| Key | English | Comment |
|---|---|---|
| shared.adds | Adds %1$lld new songs and %2$lld transitions as ideas. | Shared sheet, under the summary. Plural on both. |
| shared.allHere | Every song's already in your library. | Shared sheet, when no song is new. |
| shared.inLibrary | In your library | Shared sheet, under a row's artist. |
| shared.notInCatalog | Not in Apple Music | Shared sheet, under a row's artist: it comes in as typed. |
| shared.overLimit | Free holds one set, so this adds its songs and transitions. | Shared sheet, for a set when Free holds one already. |
| shared.broken.title | This link didn't come through whole | Shared sheet, a link that doesn't decode. |
| shared.broken.line | Ask for it again, or for the picture. | Under the broken link's title. |
| shared.newer.title | This link is from a newer Starhop | Shared sheet, a link of a later version. |
| shareCard.message | Made with Starhop: | Changed: the text with a shared card; the link follows. |

The page's words are the site's (site/s/index.html), not the app's catalog.

## Checking it

- A round trip in a unit test: a set to a link and back, every field, 1, 12, 100 and 101 songs; notes and ratings never in the JSON.
- The sheet shot on the phone, the iPad and the Mac with the demo store: a set all new, a set all in the library, a mix of new, in library and not in Apple Music, a path, Free over its set limit, a broken link.
- Open a link from Messages on a device with Starhop and without.

## The page's gate (2026-12-01, night)

The live page (christoforakis-site 2098de3), checked at 1440, 1024 and 390, with these cases:
- a 12-song set and a 5-song path;
- 101 songs ("101 songs", 12 rows, "and 89 more");
- a long name and title, a missing key ("–", spoken "Key unknown") and a missing BPM;
- broken, newer and no script.

The head (`noindex`, "A set on Starhop", og.png) and the association file (`/starhop/s` and `/starhop/s/*`) are right. It passes with two fixes, in site/styles.css:
- **The column.** The grid was 1200 px, so at 1440 the map started 40 px left of the logo and the BPMs ended 40 px past the nav. It now takes `.wrap`'s 1120.
- **Long titles.** They were cut with an ellipsis; now they wrap.

"r" is the builder's addition, agreed with the lead.

## The sheet's gate (2026-12-01, night): passes

At main b5748e6: the iPhone 17 Pro in all seven cases (set, path, mix, new, long, broken, newer) and Free over its limit, and the iPad 13" (ad-m3/build/gate-11/n/sh-*).
- The over-limit plans sheet's Continue Free (the art director's call): it takes the close's place on every device, the Mac's Not Now included, in this flow only, and a swipe down or Escape backs out with nothing written.
