# The share card

**For 1.0.1 (docs/milestones.md).** A path or a set as one picture in the Star Map's own look: the lit stars on the night with their nebula, the songs in type under them, and "Made with Starhop" at the foot. It goes out through the system share sheet, to Instagram Stories, TikTok, Messages and AirDrop. Free for everyone, since every share is marketing (docs/marketing/archive/playbook-strategy.md, 9).

| A path (Find a Path, or a chain) | A set |
|---|---|
| ![The path card](share-card/route.png) | ![The set card](share-card/set.png) |

The mocks are the app's own Star Map, rendered from the demo store by SkyBanner with the path lit, and the type set over it by `Tools/promo/share-card/main.swift`. They are the picture the build matches. One difference: the mock darkens the whole render over the type, sky included; the build fades the chart only, so the nebula carries on behind the words.

**Revised 2026-12-01, night** (the new art director, before the gate): the lane draws at three times the Star Map's strength, as the mocks do; no line of type is `ink3`; and everything the chart draws scales with the card's zoom. Art director's call; Nick may overrule.

## Why it looks like this

- **It is the Star Map, not a poster of it.** The card draws with the app's own views, so it's as good as the sky is, and it changes when the sky does. Nothing is drawn for the card that the app doesn't already draw.
- **The path keeps its keys' colours.** The milestone said a gold path. Gold is Starhop's colour for actions and ratings; on the sky a lit path is drawn in its songs' key colours, and that rainbow from key to key is the thing a DJ shares. The card shows it as the app does.
- **Type on the night, nothing behind it** (art-bar.md; Nick on captions, twice). No plates, cards, rails or pills. The chart fades back under the words instead.
- **No album art and no artist names.** Clear of Apple Music's artwork rules, and the titles are enough at this size. The set sheet export still carries the artists.
- **The link travels in the message, not on the image.** No QR code. Stories and TikTok drop the text; Messages and AirDrop keep it.

## Format

- **360 × 640 pt, drawn at 3x: a 1080 × 1920 PNG.** The Stories and TikTok frame. The same card on every device and the Mac.
- **Always the night.** It never follows the app's appearance or text size; it's a picture for other people.
- **Safe zones.** Stories cover about the top and bottom 83 pt with their own controls. The title's cap top sits at 83 pt and the footer's last baseline at 554 pt, so both stay clear.
- **File name:** the card's title, `Velvet Static to Tidewater.png`.

## Layers, back to front

1. **The night:** `Color.nightNavy`.
2. **The sky:** `StarMapSky`, the nebula and the dust, as the Star Map draws them. Not masked.
3. **The lane:** Find a Path's cloud along the lit path (nebula-moments.md, 2; `routeNebulaRecipe`), at **three times the Star Map's strength**, on the card only. The mocks were made at 3 (`"lane": 3` in their card JSON); at the Star Map's own strength the rainbow reads dim at a share's size. Draw it after the lane's 0.6 s fade-in, or with that fade at 1.
4. **The chart:** `StarMapChart` with the path lit, in the **constellations** arrangement whatever the person's sky is on. Masked top to bottom, so the stars fall back behind the type:
   - **40%** over the title and subtitle,
   - rising to **100%** across the 20 pt above the map band, so every star inside the band is at full strength (Codex's reading, kept at the gate),
   - **100%** through the map band,
   - falling to **18%** over 20 pt below it, and 18% under the list and the footer.
5. **The names:** `StarNameplateLayer`, filtered (below).
6. **The type.**

**The map band** runs from 24 pt under the subtitle's baseline to 24 pt above the list's first cap top. The camera frames the lit stars (not their names) into it with 30 pt at the sides and 24 pt at the top and bottom, so a name above or below its star stays inside the band (the gate, 2026-12-01: with no inset a tall path's lowest name sat 3 pt above the list), as `setRoute` frames a path, between 0.65× and 1.2× the Star Map's usual zoom. A short path stops at 1.2× instead of filling the band; a long set zooms out as far as it needs. In the mocks the path draws at about 1.15× and the set at 0.7×.

**Everything the chart draws scales with that zoom,** as SkyBanner's render does: the star discs, their halos and glints, the line widths, the nameplates and the lane. Placing the stars at the zoom while drawing them at 1× makes a zoomed-out set read as soft discs (bokeh) and a zoomed-in path look thin. The check: the same path through SkyBanner and through the card's band, at the same zoom, gives the same picture apart from the mask.

**The names on the map.**
- A path card shows the nameplates of the path's own stars and no others. The grey names of the stars around it are noise at this size.
- A set card shows none. Twelve names collide, and the numbered list names them.

The chart's label pass takes a filter for this; the card passes the path's songs, or none.

**Its own sky.** The card renders from its own `NetworkModel` and never touches the live Star Map, which mustn't move or lose its selection. It loads the library, places the stars, lights the path and waits for them to rest, as `SkyBanner` does (App/Debug/SkyBanner.swift). Lift the shared part of SkyBanner into the release target; SkyBanner stays Debug and calls it.

## The type

SF Pro throughout, as the app. Margins 22 pt at both sides. No line of type is `ink3`: it measures 4.3:1 on the night and fails art-bar.md rule 15, so the quiet lines are `ink2` and get their quiet from size. Only the unknown-key mark, a glyph, is `ink3`. Every line of type carries the captions' faint shadow: black at 55%, radius 2.5 pt, 1 pt down.

| Line | Type | Ink | Where |
|---|---|---|---|
| Title | 24 pt bold | ink1 | baseline 100 pt |
| Subtitle | 15 pt regular | ink2 | 22 pt under the title's last baseline |
| A path's rows (up to 6 songs) | 17 pt semibold; the BPM regular, monospaced digits | key colour, ink1, ink2 | 28 pt apart; the last baseline 36 pt above the footer's |
| A set's rows (and a path of 7 or more) | 14 pt semibold; the number and BPM monospaced digits | ink2, key colour, ink1, ink2 | 15 pt apart; the last baseline 24 pt above the footer's |
| "Made with" and the wordmark | 14 pt regular; `StarhopWordmark` at cap 11 pt | ink2; the wordmark's night ink | baseline 536 pt |
| "Free on the App Store" | 13 pt regular | ink2 | baseline 554 pt |

**The title.**
- A path is named as Find a Path names it (`route.chainName`): "Velvet Static to Tidewater".
- A set or a chain uses its own name.
- It wraps at words, never inside one. A path breaks after " to ", so the destination reads whole ("Lemonade Lido to / Last Tram Home"), when each half fits its line. **Never "…"** (whole-names.md; 2026-12-02, for 1.1):
  - **A path's title** takes up to three lines. One that needs a fourth becomes "Find a Path" (`route.title`), and the list below names every stop whole.
  - **A set's name** takes the lines it needs.
  - Each line past the first moves the subtitle and the band's top down 28 pt, as a second line did.
- A second line moves the subtitle down 28 pt, and the map band gives up that room.

**The subtitle.**
- A path: "4 mixes, 127 to 124 BPM", the first song's tempo to the last's.
- A set: "12 songs, 115 to 130 BPM", lowest to highest. "12 songs, 124 BPM" when they're all the same.
- With a tempo unknown, the BPM part is left out: "4 mixes".

**A row.**
- **The key:** `Camelot.formatKey` in the notation the person chose ("8A", "1m" or "B♭m"; the column fits the widest), in the key's colour as the app sets key text on the night (StarhopCore's palette, `darkA` for A keys and `darkB` for B). An unknown key shows the app's unknown-key mark in ink3.
- **The title:** the song's display title, whole. **Never "…"** (2026-12-02, for 1.1):
  - A title too wide for its column wraps at words to a second and third line under itself, and the row grows by its pitch for each line.
  - The list grows upward and the map band gives up the room, down to a band of 160 pt.
  - When the rows won't fit above the footer with the band at 160 pt, the list ends after the last whole row with "and N more", as a long set does.
  - The sky still shows every star.
- **The BPM:** a whole number at the trailing margin, or nothing when it's unknown.

**The columns.**
- **Path rows:** the key at the margin and the title 42 pt in.
- **Set rows:** the slot number first ("01", ink2, 11.5 pt), the key 22 pt in and the title 56 pt in.

**Long sets.** A set of up to 12 songs lists them all. Past 12, the card lists the first 11, and the 12th row reads "and 9 more" in ink2, in the title's column with no number.

**The footer.** "Made with" and the wordmark share one baseline, with 4.5 pt between them. The wordmark is the app's own vector (`StarhopWordmark(cap: 11)`), with its comet, in its night ink.

## Sharing it

**Two ways in, both free, never behind Pro.**
1. **Find a Path.**
   - A Share button (`square.and.arrow.up`) in the toolbar's primary group, before the hop glyph. On the Mac it goes in the header row, before Show in Star Map, in the same glass.
   - It's off until a path shows, as the hop glyph is.
   - VoiceOver: "Share". Help: "Share as an image".
2. **A set's Share menu** (`SetShareMenu`), for sets and chains.
   - A first item, **Star Map (Image)**, with the `photo` glyph, then a divider, then the exports as they are. The name follows the menu's pattern, "Set Sheet (Text)" and the rest.
   - A chain gets the path card; a set gets the set card.
   - A set with fewer than two songs leaves the item out.

**The share sheet.**
- `ShareLink` with the card as a PNG (`Transferable`, 1080 × 1920).
- `SharePreview` with the card's title and the card.
- A message: "Made with Starhop. Free on the App Store: " and the campaign link, `https://apps.apple.com/app/apple-store/id6835251078?pt=[PROVIDER_TOKEN]&ct=sharecard&mt=8`. The lead fills the provider token from App Store Connect (playbook/operations.md).

**Speed.** The share sheet opens within half a second of the tap. Render ahead (when a path shows, or the set page opens) or lazily through the `Transferable`, whichever holds that on an older phone.

## Words (new)

| Key | English | Comment |
|---|---|---|
| shareCard.madeWith | Made with | Before the Starhop wordmark at the card's foot. The wordmark follows on the same line. |
| shareCard.store | Free on the App Store | Under "Made with Starhop" on the shared image. |
| shareCard.pathSummary | %lld mixes, %2$@ to %3$@ BPM | Plural on the mixes. The first song's BPM, then the last's. |
| shareCard.pathMixes | %lld mixes | Plural. When a tempo is unknown. |
| shareCard.setSummary | %lld songs, %2$@ to %3$@ BPM | Plural on the songs. Lowest BPM, then highest. |
| shareCard.setSummaryOne | %lld songs, %2$@ BPM | Plural. Every song at one tempo. |
| shareCard.setSongs | %lld songs | Plural. When tempos are unknown. |
| shareCard.more | and %lld more | Plural. The last row of a long set's list. |
| shareCard.message | Made with Starhop. Free on the App Store: | The text sent with the image; the store link follows. |
| share.starMap | Star Map (Image) | The set Share menu's item for the card. |

## In the store's pictures

**Not in 1.0.1's screenshots or App Previews** (art director's call, 2026-12-01; Nick may overrule). They sell what Starhop does for a DJ, the Frame B test needs a stable set, and a frame of the card is a picture of a picture. Revisit once real shares exist: a share made by a DJ would make a better frame than a mock.

## Checking it

- **A Debug flag writes the card:** `-StarhopShareCard <png>` with `-StarhopShareCardRoute "<title>|<title>|..."` or `-StarhopShareCardSet "<set name>"`, through the demo store, then quits, as SkyBanner does. The art director checks the build's cards against the mocks with it.
- **Cases to shoot:**
  - The demo path (Velvet Static to Tidewater).
  - Friday at Kiln.
  - A path of 7 songs.
  - A set of 20.
  - A title that takes two lines.
  - A song with no key and no BPM.
  - The phone, the iPad and the Mac each producing the same 1080 × 1920 picture.

## The gate (2026-12-01, late night)

**Passes.** Its two fixes (the band's 24 pt top and bottom, the path title's break; both above) landed at 0004344 and pass: on the 7-song path the lowest name's baseline sits 32 pt above the list's first cap top, and the title reads "Lemonade Lido to / Last Tram Home". Shot through the flag on 08fa667's build, demo store, in the art director's worktree `build/gate-101/share/out/` (routes `build/gate-101/share/cards.txt`, `cards-edge.txt` with `DEMO_JSON`): the route and Friday at Kiln on the phone and the iPad, the same picture (SSIM 1.000); a 7-song path; a 20-song set with a two-line name; a path with a song that has no key or BPM. The route and the set match the mocks; the template test passes; 4x crops are sharp at k 1.20 and 0.645. The Mac's card is the same renderer and wasn't shot (the Mac was Nick's).

## Later (1.1)

- Universal links, so a shared path opens in Starhop or the App Store.
- A share from the Star Map's own lit path.
- The Wheel arrangement as a choice.

**The card-names gate (2026-12-02, at main 6ad4b04c): passes, with one change to the path rows' leading.**
- A path's title wraps after " to " (the 44 at the end takes three lines); the 44 to the 50 reads "Find a Path".
- Rows wrap under themselves, and a long set ends after its last whole row with "and 5 more".
- The lead's three calls, all accepted:
  - **The 160 pt floor** only limits the room wrapped rows take. A long set under a two-line name keeps its 139 pt band and its rows, as before.
  - **A chain** (a path saved under its own name) wraps like a set's name; only Find a Path's own title falls back to "Find a Path".
  - **A row title past three lines** takes the lines it needs. The floor and "and N more" still bound the list.
- **The change: a path row's own second and third lines sit at 22 pt** (the 17 pt type's leading), not the 28 pt between rows, so a wrapped title reads as one row and not two. Set rows keep 15 pt, already their type's leading. Re-gate: path-44-middle and path-find-a-path.
- **The re-gate (2026-12-02, afternoon): passes.** A path row's own lines sit at 22 pt, so "Riverbank Strobe (Tide / Index Extended Remix)" and "Harbour Lights After Dark / (Saltmarsh Extended Mix)" each read as one row, with 28 pt to the next song. With this, every 1.1 item has passed the art director's gate; the candidate's final look is Thursday's reshoot (Tools/storeshots/run.sh and pages.sh).
- **The candidate review's long-name fix (2026-12-02, review-11c): passes.** The band never goes under 139 pt, so a set's sky stays a picture whatever its name. Past that, the list gives up rows ("and N more").
  - **The builder's call stands:** a name that can't keep 139 pt over even one row (past 7 lines, about 175 characters) isn't drawn, and the subtitle takes the title's place. A name reads whole or isn't drawn, and the card still says what it is ("20 songs, 98 to 128 BPM"). Names that long only come from an unlimited rename or playlist; shared links already cut names at 200 characters.
  - Friday at Kiln, the two-line set, the path and a 4-song set under a 150-character name are pixel-identical. A 20-song set under a three-line name now shows 9 rows on a 141 pt band, where it was 11 on 111, and that's the better picture.
