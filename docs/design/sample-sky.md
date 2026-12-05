# The sample sky

**For 1.1.** Written 2026-12-01, late night, by the art director. Art director's calls; Nick may overrule, the Pro one especially (below). Marketing's second ask: someone arriving from a video expects the map they just watched, and an empty sky loses them before their first transition. So first launch offers the demo library as a whole, working Starhop, clearly a sample, gone in one step or by itself once their own songs arrive.

## Where it's offered

Twice, both at first launch, never in Add Songs (that place is for their songs):
1. **Onboarding's page 4** ("Bring your songs."), as the last of the ways in (WayInRow, the same row shape as the others), only while the sample can come in (`SampleSky.canExplore`): Show Welcome over a library with songs leaves it off (2026-12-05):
   - **Title:** `sample.explore` "Explore a Sample Sky"
   - **Line:** `sample.explore.line` "44 made-up songs, to try everything first."
   - **Glyph:** the Star Map's own tab glyph (the hop), since it opens the map.
2. **The empty Star Map's welcome** ("Your transitions, mapped."), as the last of its ways in, the same title, line and glyph.

## The sample

- **The store's demo library,** whole: 44 songs, 53 transitions, the set Friday at Kiln and its 2 ideas, from `Tools/storeshots/demo` (the shortened titles, 2026-12-01). It ships as `App/Resources/Sample/sample.segue.json` with its covers at 512 px as HEIC (about 1 MB for 44; the PNGs are 3.3 MB). Onboarding's own 18-song sky is unchanged.
- **Its own library,** in memory, as onboarding's (`StarhopDatabase.inMemory()`, restored with BackupImporter). It never touches the person's database or iCloud, and the backfill, the analyzer and the catalog never see it (its songs don't exist; they'd go looking).
- **Nothing plays:** the songs have no previews, so the play buttons aren't drawn in the sample (a play button that can't play is a dead control).
- **It survives a relaunch:** while it's showing, it comes back at the next launch, until it's left or replaced.

## How it's marked

Everywhere the sample shows, it says so, in Starhop's own parts (no banner, chip or bar):
- **Every root's subtitle** (the Star Map, the Library, Sets; `navigationSubtitle` on iPhone, iPad and the Mac): `sample.subtitle` "Sample sky", in `ink2`, in place of the counts the iPad and Mac show there.
- **One gold word in every root's toolbar,** trailing, before the other glyphs: `sample.useMine` "Use My Songs". It opens Add Songs. It's the toolbar's one gold word while the sample shows; the glyphs (Jot, search, …, +) keep the toolbar's tint, as everywhere.
- **Nothing shares from it.** The share card, the pair card, share links, the set's Share menu and its exports aren't drawn in the sample: a sample is never sent anywhere as someone's own.
- **No Live Activity or widget** reads the sample.

## How it goes

- **In one step:** the roots' … menu (and the Mac's File menu) has `sample.leave` "Leave the Sample". It goes at once, with no question (nothing of theirs is in it), back to the empty Star Map's welcome. The map crossfades (0.6 s, Motion.wash) to the empty night.
- **By itself:** the moment their first song of their own lands, by any way in (Apple Music, Paste Notes, Read Screenshots, a file, djay, or a Jot with a song from Apple Music), the sample goes and their library takes its place, and the map shows their first song as Show in Star Map does (N14). The crossfade is the same.
- **Use My Songs** opens Add Songs; the sample stays behind it until their songs arrive (or they come back without adding any).

## What happens to what they do in it

- **Their own songs and mixes are always theirs.** Anything that brings a real song in (above) makes their library and ends the sample. Jot in the sample searches Apple Music only, not the sample, so a Jot is always their own first transition.
- **Changes to the sample's own songs, mixes and set** (a rating, a note, a technique, a reordered set, a star dragged in Links) stay in the sample and go with it. The subtitle already says whose sky it is; nothing else interrupts.
- **Pro in the sample** (art director's call, for Nick to overrule): Booth and Find a Path work on the sample for everyone, so a free person can try the night itself on 44 songs before deciding. On their own library the plans hold as they do. The sample has no limits of its own; it's never theirs.

## Words (new)

| Key | English | Comment |
|---|---|---|
| sample.explore | Explore a Sample Sky | Onboarding's page 4 and the empty Star Map's welcome: open a sample library to try Starhop first. |
| sample.explore.line | 44 made-up songs, to try everything first. | Under Explore a Sample Sky. |
| sample.subtitle | Sample sky | Every root's subtitle while the sample shows. |
| sample.useMine | Use My Songs | The roots' toolbar while the sample shows: opens Add Songs. |
| sample.leave | Leave the Sample | The roots' … menu and the Mac's File menu: back to the empty Star Map. |

## Checking it

- Shots on the phone, the iPad and the Mac: page 4 and the empty welcome with the new row; the Star Map, the Library, Sets and a Song page in the sample (the subtitle, Use My Songs, no play or share); Booth and Find a Path on it as a free person; Leave the Sample, as a recording (the crossfade); and their first Apple Music song arriving, as a recording, the sample gone and their star shown.
- Unit tests: the sample never writes to the person's database; nothing in it reaches iCloud, the backfill or the analyzer; their first song replaces it.

## The gate (2026-12-01, night): passes

At main b5748e6, on Free (ad-m3/build/gate-11/n/ss-*, mac-ss-*):
- **The marks:** "Sample sky" and the gold Use My Songs on every root, on the iPhone, the iPad and the Mac.
- **Booth** opens free on the sample.
- **The welcome** offers Explore a Sample Sky last; Add Songs doesn't.
- **One call, then reversed (b24d1fd):** Sets' "+" briefly took `ink1`. The rule is one gold word in the toolbar, Use My Songs; the glyphs keep the tint, so the "+" went back. The empty Sets screen's New Set stays gold in the sample: it's that screen's own action.
- **Still to see:** the Song page and Find a Path on the sample, in the lead's UI test.
- **The re-gate at main 13549ff: passes.**
  - The 13" iPad keeps the title and "Sample sky" beside the open sidebar.
  - The flags that open a song or a transition look in the sample, and the inspector has no empty row.
  - Sets' "+" keeps the toolbar's tint.
  - One wording fix: while the sample shows, a song's value-source captions ("From your backup", "All estimates from the preview") are left out; a made-up song has neither.
- **The wording fix, verified at main 7202dde:** a sample song's stat strip carries no source captions.


**The 11-inch iPad's bar (2026-12-02, at main f0fa36b6): passes, with one word.** On iPadOS 26.5, upright beside the sidebar, the bar keeps Star Map with "Sample sky", Use My Songs, More and the capsule; Go to Song and the view control give way into More, in the order this spec set. The 13-inch on 27.2 and every landscape keep the whole bar.
- **Accepted:** the views stay one tap away with their checkmark, and on ⌥⌘1 to ⌥⌘3. Knowing you're in the sample matters more on a first-run screen than seeing the views at a glance. Use My Songs stays in the bar, since it's the way out.
- **The word:** More's first item reads "Go to Song…" (`command.goToSong`, the menu command's own string), not "Go to Song". It opens a search, as "Find a Path…" under it opens a sheet, and an item that asks for more gets the ellipsis. No new string.

## The bar when it's short of room (2026-12-02, evening, from the Nick pass on 81ae3383)

This replaces the 11-inch ruling above, which let the view control go into More against Nick's N15 ("The map's views are one control with words, always in view"). That was my miss: N15 is Nick's rule and the view control never leaves the bar. The iPhone's "Star M…" (N4, N8) is the same problem. One order on every iPhone and iPad, measured from the bar's room (`MapToolbarRoom.sampleGivesWay`):

**Never leave:** the view control (iPad; on iPhone it's below the map), Use My Songs (the sample's gold mark and its way out), Jot, and More.

**Give way, in this order, each whole:**
1. **Go to Song** goes into More as its first item, "Go to Song…", with ⌘K and ⌘F, as now.
2. **"Star Map"** leaves the title. "Sample sky" stays as the bar's one line, in its subtitle style. The tab bar or the sidebar's selected row names the place, and the app's own bar already leaves the title out on this iPad outside the sample.
3. **"Sample sky"** leaves too. Use My Songs still marks the sample.
4. **iPad only: the inspector button** goes into More, as "Show Inspector" / "Hide Inspector" (`command.showInspector`, `command.hideInspector`).

Nothing is ever cut with "…".

**The gate:**
- iPhone 17 Pro at the default size, xLarge and AX1: the title whole or left out, never "Star M…".
- The 11-inch iPad on 26.5, upright beside the sidebar: Keys, Links and One Song in view with Use My Songs.
- The 13-inch on 27.2 upright, and landscape: unchanged, the whole bar.

**The gate (2026-12-02, nickfix-a): passes.**
- **iPhone 17 Pro:** at the default size, xLarge and AX1, the bar reads Jot, "Star Map / Sample sky" whole, Use My Songs, More. Go to Song is More's first item, "Go to Song…". No "Star M…".
- **The 11-inch upright beside the sidebar:** Keys, Links and One Song stay in view (N15), with Use My Songs, More and Jot. Go to Song, both title lines and the inspector are in More, in this spec's order. Use My Songs marks the sample there.
- **The 13-inch on 27.2, and landscape:** the whole bar.
- Step 2 ("Sample sky" alone), forced with `-StarhopSampleGivesWay`, reads right on both devices.
