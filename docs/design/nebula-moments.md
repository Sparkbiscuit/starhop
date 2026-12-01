# Nebula, a little more: four places in the app

> **Cleared 2026-12-01:** the pictures of superseded rounds that this page names were removed to declutter the repo. Each is still in git: `git show dcaf0f2:<its path>` brings one back.

Written 2026-11-28 by the art director for Nick's ruling at 20:50 ("lean a little harder on nebula in the app and marketing, no overhaul"). **For the 04:00 wave: 1 (the map) and 2 (Find a Path) only.** 3 (Plans) and 4 (Mixed In) are held for a rework after the lead's review: Plans waits for group A's sheet changes and needs batch 1's fine structure, not two soft blobs; Mixed In needs to be a bloom of light from the new star that fades, kept off Now's title, or nothing. The lead's batch-2 note says the same thing from the other side: the marketing has nebula all round the phone and the app is flat black inside it. These four places close that gap without making a tool look like a screensaver.

The rule for picking them: **the nebula goes where the app is showing you the sky or a moment, never where you're working.** The Library, the Song page, lists, Jot, Paste Notes, settings and every sheet stay as they are. Nothing here adds motion except Mixed In, which already animates.

The mocks are real screens with the app's own nebula renderer composited under them (`Tools/promo/run.sh mock`, in `look.swift`). Before on the left, after on the right, in `docs/design/nebula-mocks/`. In the mocks the cloud shows faintly through glass controls (Restore Purchases, the song card) because it's composited after the fact. In the app the clouds sit under the materials, as the Star Map's do now.

## 1. The Star Map in Links: the constellations' clouds, twice as strong

*(picture removed: `nebula-mocks/map.png`)*

- **Why:** the map is the app's main picture and every piece of marketing's. Today the constellation clouds are at 4%, which on a phone at normal brightness is nearly nothing; the map reads as dots and lines on black. At about 8% each constellation gets the sky of its own that `constellationNebulaRecipe` was written to give it.
- **Change:** `NetworkModel.constellationNebulaRecipe()`, the keyed peak from 0.04 to 0.08 (the unkeyed 0.015 to 0.03). Sigma stays at 46. Nothing else.
- **Check:** in light appearance the map's nebula is already off or scaled; keep it as it is there. Increase Contrast keeps its current rule.

## 2. Find a Path: a lane of cloud along the lit route

*(picture removed: `nebula-mocks/path.png`)*

- **Why:** the route is the reason to pay. Today it lights in its keys' colours and the rest dims, which is right; a thin lane of cloud along it makes it read as a way through the sky, the picture the store's frame 2 and the trailer's "hop" frame sell.
- **Change:** while a route is lit, add a cloud recipe of blobs along each hop's curve, one every 40pt, in the blended colour of its two ends, sigma 18pt, peak 0.03 each (they sum to about 0.09 along the line). It fades in with the route's draw (0.6s) and out when the route clears. Reduce Motion: it appears without the fade.
- **Where it's drawn:** the same additive nebula layer as the constellations, under the route's halo.

## 3. Plans: a cloud bank behind the header (held)

*(picture removed: `nebula-mocks/plans.png`)*

- **Why:** buying Pro is the moment the app should look its best, and the store shows the purchase art (the wheel, the road, the hop on their nebula) right beside this page. Today the header is the gold mark on flat navy.
- **Change:** a static nebula behind the top 36% of the page only: four clouds in the cool keys (9A at 22% across and 16% down, 11A at 80% and 13%, 10A at 55% and 22%, 12A at 40% and 8%), sigma 11% of the width, peak 0.28 (it's drawn once, not over a map, so it needs more than the map's clouds to read on navy). None under the list, the prices or the button. It scrolls with the header.
- **Same on the onboarding Plans page and the iPad and Mac sheets**, scaled to the header's width.

## 4. Booth's Mixed In: the new song's cloud, for two seconds (held)

*(picture removed: `nebula-mocks/mixed.png`)*

- **Why:** Mixed In is Booth's one celebratory beat, and the redesign already makes it the hop. A cloud in the new song's key rising behind Now says "you're in 2B now" in the app's own language, then gets out of the way. The booth is dark and stays dark: this is the top third only, and brief.
- **Change:** on Mixed In, a cloud bank in the new Now's key (and its relative's colour beside it) behind Now's title: two centres, sigma 13% of the width, peak 0.18 at its brightest. It rises over 0.4s with Mixed In's hop, holds 1s, and fades over 1.2s to black. The mock shows it at its brightest.
- **Reduce Motion:** no cloud. **Increase Contrast:** no cloud.

## Not doing

- **Empty states and Add Songs:** a cloud on an empty screen reads as decoration with nothing to attach to; the Add Songs spec (path-and-add.md) already gives it a purpose. Revisit after 1.0.
- **Keys and One Song:** they already carry the wheel's nebula. They stay as they are.
- **Anything moving all the time:** no drifting clouds anywhere. Battery, and Booth is a dark room.
