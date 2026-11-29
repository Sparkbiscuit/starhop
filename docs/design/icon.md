# The app icon

The working record for Starhop's icon. The pictures live on the design canvas, **Starhop Design** (https://claude.ai/artifact/RnPL5CD8f1tFrBAi444Rs2, private to Nick): its "App icon" row has round 2 and the process. That canvas is also the standing home of the design language (principles, colour and type, Star Map anatomy) and grows as features land.

## Where it stands (2026-11-17, evening)

Nick turned down round 1 ("very generic and AI... I really need this to look passionate and gorgeous in a human way"). Round 2 is three directions, each from a human craft, rendered by `Tools/icon/directions.py` into `build/icon/`:

| | Craft | Source | Says |
|---|---|---|---|
| **Rose Window** (my pick) | Stained glass | The rose windows of Chartres and Notre-Dame | The Camelot wheel as a window: 12 major and 12 minor panes in the key colours, leaded, with a gold star at the heart |
| **Gilded Sky** | Gilding on ultramarine | Giotto's Scrovegni Chapel vault (1305) | A painted night strewn with gilded stars; three are joined, which is the hop |
| **Finder Chart** | Chart making, as a cyanotype | Star-hopping finder charts; Anna Atkins's cyanotypes | α to β to the faint target in an eyepiece field, stamped in gold foil |

Rounds after that, all Rose Window, all rendered through Xcode's own Icon Composer renderer (`ictool`, every iOS 26 look):
- **Round 3:** cleaner leading; one star at the heart, or the hop (three gold-glass stars on a painted line). The hop wins small: it becomes a rising gold stroke.
- **Round 4, full bleed:** the round wheel grows to the edges, the corners are glazed as spandrels, and the heart is 43% bigger. My pick so far.
- **Round 5, in stone:** a slightly smaller window set in carved limestone voussoirs running out to the corners. More romantic; warm grey is the one colour that isn't night, gold or a key.

The layers for Liquid Glass: Wall (flat), Window (panes and lead, flat), Heart (gold glass, Liquid Glass on). `directions.py rose rosehop rosefull rosestone` writes each as a real `.icon` under build/icon/ and its six looks under build/icon/glass/.

The other crafts become feature art (the canvas's "One craft per feature"): nebulae for the Star Map (Nick's idea), the finder chart for Find a Path, gilding for first launch and empty states.

**Chosen: round 4, full bleed** (Nick, 2026-11-17: "Let's go with full bleed"). `Tools/icon/make-icon.py` renders it from `directions.py` into `App/Resources/AppIcon.icon` (Heart with Liquid Glass, Window and Wall flat); `--preview DIR` renders all six looks for iOS and macOS with ictool. Checked at 29pt: a ring of key colours with a rising gold hop.

Follow-ups this choice makes:
- `StarhopMark` (first launch, the about screen) still draws build 143's three four-point sparkles. It should become the icon's heart: three eight-point gold stars on a painted line.
- The star button and the Star Map tab use the `sparkles` symbol, which is the four-point sparkle. Nick loves the button, so keep the button and change its glyph: a custom SF Symbol of the hop (three eight-point stars rising), when there's time.

## The final pick (2026-11-28, for Nick at 10:00)

M3 step 5 asks for the icon "with Nick's eye". Three finished directions, each rendered by Xcode's own Icon Composer renderer (`ictool`, design generation 27) and shown where it will live: an iPhone Home Screen in dark and light, and the Mac's Dock. The other apps in the mockups are blank tiles, so nobody else's icon is drawn. `python3 -I Tools/icon/finals.py` rebuilds them all.

| | Sheet | What it is |
|---|---|---|
| **1. Rose Window** (the shipping icon) | [icon-finals/rosefull.png](icon-finals/rosefull.png) | Nick's pick from round 4, finished. The key wheel as stained glass, the hop at its heart. |
| **2. Rose Window in stone** | [icon-finals/rosestone.png](icon-finals/rosestone.png) | The same window in carved limestone (round 5). Warmer, more of a place. |
| **3. Gilded Sky** | [icon-finals/gilded.png](icon-finals/gilded.png) | Round 2's other craft: Giotto's blue with gilded stars, the hop in gold leaf. Quieter, and the hop reads first. |

[icon-finals/small.png](icon-finals/small.png) has all three at 29, 40 and 64 points, on dark and light.

**My pick stays 1.** At Home Screen size it's the most colourful thing on the page without a glow, and the ring of key colours is Starhop's own (nobody else's wheel has 24 panes). 3 is the strongest alternative if Nick wants the hop to be the first thing seen; on a light Home Screen it's the calmest of the three. 2 is the most romantic up close and the weakest small: the stone turns grey at 29pt.

Whichever Nick picks, `make-icon.py` (for 1) or a one-line change to its direction (for 2 or 3) writes App/Resources/AppIcon.icon.

## Alternatives, 2026-11-28 night (for Nick's pick at the cut)

Nick, on the first Yearly art: it "reads as almost a religious symbol... (that's my gripe with the current app icon as well. Idk why. Food for thought.)" His instinct is right about the source: the Rose Window is a cathedral's rose window, a radial wheel of glass with a gold star at its heart, and its runner-up, Gilded Sky, is a chapel vault. The three eight-pointed gold stars of the hop add to it: an eight-pointed radiant gold star is the Star of Bethlehem.

Two alternatives keep the icon's identity (the key colours, a hop, the night) and lose the window, the radial panes and the haloed centre. Both are the Star Map's own drawing (the app's nebula renderer, the map's round white-hot stars, Find a Path's route light), so the icon, the promo and the app are one look. Sheets:

- [icon-alternatives/sizes.png](icon-alternatives/sizes.png): now and both alternatives at the 1024 and at 64pt (Home Screen, App Store search), 40pt (Spotlight) and 29pt (Settings), on dark and light.
- [icon-alternatives/alt-three.png](icon-alternatives/alt-three.png) and [alt-one.png](icon-alternatives/alt-one.png): each on an iPhone Home Screen, dark and light, and in the Mac's Dock.

| | What it is |
|---|---|
| **Now: Rose Window** | The shipping icon. |
| **A. Three Stars** (my pick) | The mark's two hops arching between three round stars, a key colour, another, then gold, over a full tile of nebula in the wheel's colours. |
| **B. One Hop** | A key star to the gold, close. The boldest at 29pt. |

**My pick is A.** It's the mark (hop, hop), it reads at every size, and it looks like nothing else on a Home Screen while looking like everything else of ours. The Rose Window is still the most distinctive at 29pt; it's Nick's to keep if the church read doesn't bother him once it's named.

What a pick moves:
- **A or B** changes `StarhopMark` (first launch, About) from three eight-pointed gold stars to the icon's round stars: an App/ change for an agent that may touch it.
- **B** is too close to the Monthly purchase art (one hop to a gold star). Apple won't take the app icon as a purchase image, so Monthly would be redrawn.
- **Either** is written to `App/Resources/AppIcon.icon` from its layers: `Tools/promo/run.sh icon` draws them into build/icon/, `Tools/icon/alternatives.py` builds and renders the bundles; make-icon.py gets a line to copy the picked one.

How it got here (three rounds, all in `Tools/promo/icon.swift`'s header):
1. **Illustration, not icon.** A comet-like hop, three stars on a thin rising line, the ring of stars tipped. Mostly black with thin lines: a scratch on a dark tile at 29pt. The rising line read as a stock chart.
2. **Bold glass.** Glossy balls on thick pipes read as a molecule model; the wheel's rings as tipped glass read as a 3D pie chart, or a roulette wheel with its ball.
3. **The Star Map's own drawing** on a full tile of nebula. A teal-and-violet cloud was every astronomy app's palette, so the nebula now runs across the wheel: greens high left, blues by the first star, violet behind the gold, magentas and reds low right.

## What the process taught (keep this)

- **Glow is the tell.** Lens flares, fog blooms, perfect gradients and gradient comets read as generated art. Round 1 had all four.
- **The four-point sparkle means "AI feature" now.** Don't draw stars that way anywhere in Starhop.
- **Start from a craft with a source, then draw its material:** glass that light passes through, leaf that catches it, ink on paper. A direction with no source is decoration.
- **Code is honest at geometry and at light on a surface, and dishonest at imitating a hand.** One Stroke, a brushed circle, failed for that reason. Its open circle with a star in the gap also read as a crescent and star, which a mark must never echo. It stays in the script (`directions.py stroke`) as a record.
- **Test the silhouette at 29pt** before the detail. A ring of colour, a gold star or a blue field each has to stand alone.
- **An icon fills its tile.** A drawing on black with thin lines is an illustration; at 29pt it's a scratch. Colour has to cover the tile and the shapes have to be bold.
- **No spikes, no eight points.** Four hairline spikes become the AI sparkle at 29pt, and an eight-pointed radiant gold star is the Star of Bethlehem. The Star Map's own round star is ours.
- **Check what a 3D object reads as.** A tipped segmented ring is a pie chart; balls on sticks are a molecule.
