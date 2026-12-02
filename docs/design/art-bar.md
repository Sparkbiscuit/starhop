# The art bar

Kept by the art director (from 2026-11-16, [art-director.md](art-director.md)). This is what "finished" means for everything a user sees in Starhop, and how a change proves it. The gate checks every visual change against this page, and the walk checks the whole app against it before each TestFlight cut. Tokens, components and per-screen sizes live in the screens docs ([m0-screens.md](m0-screens.md), [m1-screens.md](m1-screens.md)); the brand is [docs/spec/design.md](../spec/design.md). Where this page and those disagree on a visual point, this page wins and the other gets fixed.

## Nick's words

From [docs/decisions.md](../decisions.md) and HANDOFF.md:

- The bar: "really high quality, not look like slop", and "magical and beautiful and ultra-functional".
- The four words, 2026-11-16, keeping the one-line artists on the iPad focus card: "I like the one line look. It's cleaner. It feels a lot nicer and more intentional than the multi-line thing, which is what we should strive for in our designs: beautiful, magical, intentional, functional."
- What it is: "We're not trying to make a DJ app... this is a companion to any other DJ app." So no decks, waveforms-as-mixers or crossfaders anywhere in the look.
- On the ten changes the M0 gates made to the spec: "Whatever you'd like, go for it." On the Network view: "I liked that view."
- BPM and key: "No matter how one gets their music... it needs to be incredibly good." On screen, that means every song shows both, always in the same place.

## The bar in one line

Any screen, on iPhone, iPad or Mac, at any moment, could sit in Apple's own App Store screenshots next to Music and Maps and look like it belongs, and still be unmistakably Starhop: a night sky, star gold, key colours and the constellation map.

## The four words, made checkable

- **Beautiful.** Colour comes only from artwork, the key colours and gold. The map is always night. One type family (SF Pro, SF Mono digits). Every edge is crisp, every artwork sharp.
- **Magical.** The hop: the tapped card grows into the focus, lines trace outward, the sky takes the song's colour. Motion shows where you went. Nothing moves when nothing happened: no particles, parallax, twinkle, glows or idle loops (the playing `waveform` is the one loop).
- **Intentional.** One line over a wrap. A clean edge over a squeeze. Siblings share a line. Nothing default-looking is left in: no system blue on iOS, no placeholder, no stray web habit.
- **Functional.** 44pt targets on touch, the keyboard and menus on Mac and iPad, VoiceOver, Dynamic Type to AX5, 4.5:1 text contrast, play one tap from any artwork with the Apple Music link beside it.

## Rules for everything

1. **One line over a wrap.** Labels, names and facts take one line; a name too long for its box ends in an ellipsis, and the box doesn't grow. A hero's artists may scale to 0.95 to fit first. Two lines are allowed only for a focus card's title and for content the user wrote (notes, ideas).
2. **A clean edge over a squeeze.** Margins are 16pt on iPhone and 20pt on iPad and Mac. Nothing touches an edge or its neighbour. A card that runs off the map's edge fades into the night; it's never sliced (gap 1).
3. **Siblings share a line.** Key badges and BPM sit in fixed columns. Tiles in a row share a top edge and a height. An action added to a group sits in the group's row or below it, never inside one column.
4. **Layout never moves** when a value, the selection or a text's length changes. Reserve room for the longest string at the largest Dynamic Type the screen supports.
5. **Gold means something.** Star gold is for the primary action, the playhead and playing ring, proven transitions and the rating star (rating-mark.md; the flames are gone from 1.0.1). It isn't decoration, and it isn't the Mac's accent colour. A lit route is drawn in its songs' key colours, as the Star Map draws it, not gold (share-card.md).
6. **Never white on gold.** Every gold fill carries `goldInk`.
7. **Glass is for controls over content.** Never on cards, rows, tiles or the stat strip; never glass on glass; neighbours share a `GlassEffectContainer`.
8. **Words swap in sequence.** When a title or label changes, the old one fades out before the new one fades in. No frame shows two texts in one place.
9. **Fade, never pop.** Anything that appears or leaves fades or moves. With Reduce Motion, every motion is a 0.2s crossfade.
10. **Colour never works alone.** Every colour cue has text or a shape.
11. **No stand-ins.** No dashed outline on anything that isn't a button or a drop target. No tab, row or source for a feature that isn't built. No placeholder art where real art exists.
12. **Native first.** System bars, search fields, sheets, menus, context menus, swipe actions and keyboard shortcuts. Nothing painted behind system bars. iPhone feels like iOS, the Mac like a Mac app (menus, a toolbar, dense rows, the user's accent for selection), not a web page in a frame.
13. **No web tells.** No toasts, no hover-only affordances on touch, no accent stripe down anything's side (the exemption this rule once gave "the key rail on map cards and set rows" was withdrawn on 2026-11-28, when Nick called Booth's rails "stereotypically vibecoded"), no chains of three facts joined by " · " (the album and year line is the one approved pair).
14. **Every variant** is shot before it passes: each device, dark (a light-appearance shot only proves it matches dark, N7), AX5 and Increase Contrast where text or contrast changes, empty, one and many, and the longest names in Nick's library.
15. **Text people read is `ink2` or brighter.** `ink3` (#6F7581) measures 4.3:1 on `nightNavy` and under 4:1 on every surface, so it fails 4.5:1 as text. It's for hairlines, outlines and inactive glyphs (3:1 is enough for those), and for disabled labels. Placeholders use the system field's own style. Booth's section labels are the one exception: on Booth's pure black, `ink3` is 4.6:1. (Ruled 2026-11-18, when the preview footnote failed the audit at `ink3`.)
16. **No template furniture.** A screen is built from Starhop's own parts: stars in key colours, hop lines, type and space on the night. Not from a kit's: a bordered rounded card around every row, a coloured rail down a side, a tinted box around every small fact, a filled pill or slab as the default button. A card is allowed where a thing is a physical object you pick up or move (a map node card, the nameplate, a sheet); a list of choices is type on the night, grouped by space. A key reads as its star and its code in the key's colour, not a chip. One filled control per screen at most, and it must look like Starhop's (the hop, the mark), not a template's. (Nick, 2026-11-28 16:35, on Booth: "All of the buttons, all of the boxes, and especially the colored rail on the side.")

## Why the gate passed Booth, and what changed (2026-11-28)

Nick, 16:35, on the store's Booth frames: "it looks incredibly stereotypically vibecoded. All of the buttons, all of the boxes, and especially the colored rail on the side." He was right, and it was my miss.

- **I wrote the template into the spec.** booth.md (my spec, 2026-11-17) asked for a bordered card per option, a solid key-colour rail on proven cards, a dashed band rail on predicted ones, tinted key chips, a capsule per band word, a 72pt gold slab and a filled Request pill. Every gate after that checked the build against the spec, and the build matched it.
- **The bar exempted the worst tell.** Rule 13 banned "an accent stripe down a card's side" and then exempted "the key rail on map cards and set rows" as ours. A rail is a rail; the exemption taught the gate not to see it.
- **The gate looked at details, not the whole.** I checked truncation, key clashes, contrast and gold counts frame by frame. I never asked the one question N10 asks: does this look generic or AI-made? Each piece was "on spec", and the whole was a template.
- **Booth was never shown to Nick before the store frames.** It shipped behind TestFlight flags, so the first time he saw it was as a marketing frame.

**What the gate does now:** rule 16 and the template test above, run first and on the spec as well as the shots. Any screen with a rail, a box per list item, or more than one filled control fails at once. The Look I write for any screen names its parts in Starhop's own terms (stars, hop lines, type, space) before any layout. And every screen that has passed under the old rule 13 is audited again (the audit is in [desk/2026-11-28-template-audit.md](desk/2026-11-28-template-audit.md)).

## The departures Nick kept

The M0 gates changed the spec in ten places, and Nick kept them all (decisions.md, 2026-11-16, M0 review). One was replaced that evening. As they stand:

1. While the Map shows, the whole window is night, sidebar and inspector too. ~~Library and Song follow the system.~~ Replaced 2026-11-17 (build 143): the app is dark everywhere, whatever the system's setting (nick-ledger.md, N7).
2. The iPad map's step gap is 64pt, not 80, so all four cards fit.
3. Fit never zooms out past 0.8, so text stays readable; a busy song's outer cards run off the edge.
4. "N more" sits in its own lane under its row.
5. The artwork wash is 24% on iPad and Mac (18% on iPhone), its brightness capped so a white cover doesn't grey the night.
6. Dropping a file dims the window to the night at 70%, with the arrow and words on a small panel.
7. The iPhone import sheet fits its content instead of the `.medium` detent.
8. The iPad Library table caps Title at 400pt (scaled) and gives Energy the rest.
9. Far jumps and Reduce Motion share one crossfade (old tree out, new one in); a far jump first dims the old map so the tap shows at once.
10. ~~The iPad and Mac focus card shows the artists on up to two lines.~~ **Replaced, 2026-11-16 evening:** artists on one line on the focus card, scaled to fit, on iPad and Mac (the Mac fix is in progress).

Also kept from the M0 calls (m0-screens.md, "Calls for Nick"): the map runs top to bottom on iPhone and left to right on wider screens; no "Nothing playing" bar; gold isn't the Mac's accent, so the Mac's selected rows use the user's accent.

## The brand

From [docs/spec/design.md](../spec/design.md). The idea: stargazers find a faint star by hopping from bright ones they know; your proven transitions are the bright stars.

- **Night navy** `nightNavy` (#060911, oklch 14% .02 265) is the canvas. Surfaces lift from it: `surface1` cards, `surface2` the focus card and chips, `surface3` hover and selection. `hairline` is white at 10%.
- **Star gold** `starGold` (#F7B83D, oklch 82% .15 80) for fills; `goldText` for gold words (deeper in light mode); `goldInk` on gold.
- **Key colours** walk round the Camelot wheel, A deeper and B lighter, so harmonic neighbours look alike (`KeyPalette`, 48 values, each 4.5:1 on its badge). Keys always show as a badge in the key's colour, code in monospaced digits.
- **Mix-check bands:** `bandGood` (Should work), `bandTrick` (Needs a trick), `bandHard` (Hard); a proven pair goes neutral.
- **Type:** SF Pro, system text styles, monospaced digits for BPM, times and counts, monospaced semibold for key codes. Map cards use fixed sizes that scale with zoom.
- **Shape:** a 4pt grid, continuous corners (badge 6, node card 16, focus card 24), artwork concentric with its card.
- **Motion:** one `Motion` enum (refocus spring 0.5s bounce 0.12, drawOn 0.35s with a 50ms stagger per step, wash 0.6s, press 0.2s to 97%, standard 0.25s).
- **The marks:** the icon is One hop, sand on a sounding plate with the hop in gold (icon.md, "Round 4 final"); the wordmark is round 5b, the comet off the r (wordmark.md), in About and as the iPad sidebar's title from 1.0.1. The three-star `StarhopMark` is retired from the app (1.0.1).

The full token table, contrast measurements and key colour values are in [m0-screens.md](m0-screens.md), "Tokens".

## References

The M0 shots that passed the gate. They're local and gitignored under `shots/` in the main checkout; the lead is asked whether to commit reduced copies to `docs/design/art-bar/` so they survive a clean.

**At the bar:**

| Screen | iPhone | iPad | Mac |
|---|---|---|---|
| Map at rest | shots/m0-final/map/phone-wasted.png | shots/m0-mac2/ipad/ipad-wasted.png | shots/m0-mac2/map/mac-wasted.png |
| Busy map, long names | shots/m0-final/map/phone-ritual.png | shots/m0-mac2/ipad/ipad-busy.png (one-line artists, Nick's call) | |
| Long two-line title | | shots/m0-mac2/ipad/ipad-rivers-fit.png | shots/m0-mac2/proof/mac-rivers-fit.png |
| The hop, frame by frame | shots/m0-final/hop/phone-hop-sheet.png, phone-hop-new-lines-sheet.png | | |
| Playing | shots/m0-gate3/map/phone-playing.png | | shots/m0-mac2/map/mac-playing.png |
| Song | shots/m0-gate3/library/phone-song.png | shots/m0-mac2/ipad/ipad-song-inspector.png | shots/m0-mac2/shell/mac-inspector.png |
| Library | shots/m0-gate3/library/phone-library.png | shots/m0-mac2/ipad/ipad-library.png | shots/m0-mac2/library/mac-library.png, mac-library-light.png |
| First launch | shots/m0-gate3/shell/phone-first-launch.png | | shots/m0-mac2/shell/mac-first-launch.png |
| Import done | shots/m0-final/shell/phone-import-done.png | shots/m0-final/shell/ipad-import-done.png | shots/m0-mac2/shell/mac-import-done.png |
| Go to Song | shots/m0-mac2/phone/phone-go-to-song-spring.png | | shots/m0-mac2/map/mac-go-to-song-spring.png |

The iPhone Library, Song, Playing and first-launch shots are from gate 3 (`shots/m0-gate3/`): they passed there and weren't shot again in the final round, so the M1 walk re-shoots them.

**Not at the bar** (each is a gap in [art-gaps.md](art-gaps.md)):
- shots/m0-mac2/map/mac-busy.png: cards sliced at the right edge, lines entering from the sidebar with no card, artists on two lines (the last is being fixed tonight).
- shots/m0-mac2/ipad/ipad-inspector.png: brand new chanel$ sliced in half at the sidebar.
- shots/m0-final/map/phone-busy.png: cards sliced at both sides of the screen.
- shots/m0-mac2/ipad/ipad-go-to-song-spring.png: the search field hidden with the on-screen keyboard up.

As M1 screens pass, their best frames are added here by path.

## The gate

A change that alters what a user sees lands only after the art director passes its shots. The gate:

- **looks at the whole screen,** not only the changed part, and at every screen the change can reach;
- **shoots every device** that shows it: Nick's iPhone size (starhop-phone or starhop-shots, iPhone 17 Pro, portrait), the 6.9" (starhop-shots-max) where width matters, the Duo (starhop-duo) closed, flat and half open where the layout changes, the 11-inch iPad in landscape (starhop-ipad, 26.5) and the 13-inch (starhop-ipad13, 27.2, the system's own sidebar button), and the Mac in a real window (1280×800, `screencapture` of the window, so glass is real); promo and gate shots that may be shown use the demo store (`Tools/promo/review/gate-shots.sh`);
- **shoots every variant** (rule 14): dark (light only to prove it matches), AX5 and Increase Contrast where text or contrast changes, empty, one and many, the longest names;
- **measures first:** centring, alignment and sizes as numbers (±2pt), from full-size crops, then reads reduced sheets;
- **exercises every control** on the screen with a before and an after shot, so each one is seen doing what it says;
- **shoots motion as frames:** a recording at least for each new hop, sheet or insertion, read as a contact sheet at 20 to 60ms a frame, checking that nothing snaps, doubles or blinks;
- **reaches the screen the way a user does,** by tapping through it, on top of any shots launched straight into it by flags;
- **checks the tells:** system blue on iOS, white on gold, glass on content, a dashed outline that isn't a button, a stripe down a card, a toast, a wrap where one line fits, a slice where a fade belongs;
- **runs the template test (rule 16) before anything else, on the spec as well as the shots:** count the bordered boxes, the side rails, the tinted chips and the filled buttons on the screen. More than one filled control, any rail, or a box around each item of a list fails, whatever the spec says. Then cover the app's name and ask: could this frame come from any AI-built app's template? If yes, it fails. A spec is no defence: the gate judges the screen, and a spec that asks for template furniture gets rewritten;
- **reads for the user, not the code:** a frame that breaks a rule here fails even when a lane note calls it intended;
- **compares protected screens** with SSIM against their last passing shots (0.999 or higher, or the change is explained);
- **passes, or sends back numbered notes** ([art-director.md](art-director.md), "Pass and fail").

## The walk

Before every TestFlight cut, and after each batch of visual landings: the whole app on all three devices, read end to end in the order Nick uses it.

1. First launch (no library), then Open Backup… and the import sheet.
2. The map: rest, a hop, a far jump, a busy song, an empty side, playing.
3. Library: sorted, searched, no results; light mode.
4. Song (page on iPhone, inspector on iPad and Mac).
5. From M1: adding a transition, the transition editor, Sets, a set with its flow chart, Add to Set, Ideas, Import.
6. AX5 on Library, Song and the newest screens; Increase Contrast on the map.

Shots come from `Tools/shots/shoot.sh` with the route files in `Tools/shots/routes/`, plus a recording for each motion. No cut goes out until the walk has been read and its blockers are fixed or waved through by the lead.
