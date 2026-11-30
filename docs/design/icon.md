# The app icon

The working record for Starhop's icon. The pictures live on the design canvas, **Starhop Design** (https://claude.ai/artifact/RnPL5CD8f1tFrBAi444Rs2, private to Nick): its "App icon" row has round 2 and the process. That canvas is also the standing home of the design language (principles, colour and type, Star Map anatomy) and grows as features land.

**Now (2026-11-29):** Nick picked round 4's One hop ("Round 4 icon 2 is my favorite"). The finished icon is [icon-round4/final/](icon-round4/final/) ("Round 4 final" below), waiting on Nick's look before it goes into the app. Until then the app ships the Rose Window.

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

## Round 2, 2026-11-29: research first, and still plain

Nick on the alternatives above: the Rose Window "looks religious" and Three Stars and One Hop "look like low effort ai slop", with background texture that "sucks". He asked for the first round's method back: research real crafts and art that suit Starhop and spin them, not "simple star elements".

Six directions, each from one checked reference, drawn as thumbnails (`Tools/icon/round2.py`, [icon-round2/thumbs.png](icon-round2/thumbs.png)):

| | Source | Verdict |
|---|---|---|
| Interaction of Keys | Josef Albers, *Homage to the Square* (1950 to 1976) | Taken to a final |
| Tonnetz | Euler's lattice of harmony, *Tentamen novae theoriae musicae* (1739) | Taken to a final |
| Line Change | Harry Beck's Underground diagram (1933) | Taken to a final |
| The Floor | The lit dance floor of *Saturday Night Fever* (1977) | Dropped: a pad controller, a DJ cliché (N10) |
| The Fifth | Lissajous figures (1857) | Dropped: an atom, or a Celtic knot |
| Up Next | Solari split-flap boards (1950s) | Dropped: a folder |

The three went to layered Icon Composer files, glass on each pane (`Tools/icon/round2_finals.py`, [icon-round2/finals-sketch.png](icon-round2/finals-sketch.png)). Nick, before they were finished: they "look very generic and plain", and he "lowkey liked" the Celtic-knot one. He asked for concepts before any more crafting.

## Round 3, 2026-11-29: concepts first

[icon-round3/concepts.png](icon-round3/concepts.png) (`Tools/icon/round3_concepts.py`). Sketches of the idea and the shape only; no material until Nick picks. Every concept is built of many parts that cross over and under, with colour moving through them.

1. **The Fifth, tied** (my pick). Round 2's knot tied as mizuhiki ties a gift: a flat bundle of cords, each a key colour, with the gold cord (the song that's playing) between its neighbours. The knot is the figure of a fifth, 3:2, the step between neighbours on the key wheel. It holds its shape at 29pt, and each cord can be its own pane of glass.
2. **The Fifth, drawn.** The harmonograph: pendulums tuned to a fifth draw its figure again and again as they slow, so the lines weave. The pen starts on gold and walks the wheel inward. The most magical large, the most delicate small; it belongs in the promo whichever icon wins.
3. **Woven.** Anni Albers and the Bauhaus weaving workshop: the warp walks through neighbouring keys, and one gold thread is brocaded over it a step higher every row.

Sketched and not shown as concepts: Strung (Naum Gabo's string constructions; a radar sweep), Cloisonné (Meiji enamel on black; the drawing became a progress bar on waves), Sound figure (Chladni's sand plates; cells under a microscope).

One fix to the harmonograph before it went on the board: with the gold drawn last, the last and smallest figure was the open 3:2 curve, shaped like a fish, the church read again. The gold now draws the outside lines, and the drift is shorter, so the drawing ends on a closed figure.

The credits on this board were checked against museum and library records on 2026-11-29, and all of them hold. Two caveats for later use: Blackburn's pendulum (about 1844) is one bob on a Y-shaped cord, not a double pendulum, and the harmonograph's invention is only "attributed" to him. Wright's Coonley Playhouse windows are his "kinder-symphony" (MoMA's spelling).

Nick's answer: "Something between tied fifth and the sound figure, with stunning liquid glass compatible nebula/glow elements." That became **The Fifth, sounded**: the knot lit like a sand figure, with three takes ([icon-round3/takes.png](icon-round3/takes.png), `Tools/icon/round3_icon.py`). On those, he liked the sand figure on its own more than the knot, said the icon "could actually be asymmetric", and that it "needs to communicate purpose just a bit better maybe? Nothing intense".

## Round 4, 2026-11-29: the sand figure

[icon-round4/concepts.png](icon-round4/concepts.png) (`Tools/icon/round4_sand.py`, `board` for the sheet). Chladni (1787): sand on a sounding plate gathers on the lines that stay still and heaps where they cross, so a sand figure is already a star map: heaps joined by the lines the sand found.

The asymmetry comes from the framing, not from distorting the figure. The plate is bowed off-centre, so a mode and its mirror sound unequally (weights 1 and 0.9), and the tile is a turned window onto a larger plate.

Three ways to say what it's for, on one figure, from least to most:

| | What it adds | Verdict |
|---|---|---|
| 1. Alone | Nothing: sound made visible, in the key colours | The purest; says music, not Starhop |
| **2. One hop** (my pick) | One run of sand between two heaps is gold, rising to the gold heap (the song that's playing) | The Star Map's hop, found by the sand; the gold arc carries it at 29pt |
| 3. Star map | The heaps drawn as the map's stars, the hop glowing, some dust lit as stars | Tells rather than shows |

If 2 is picked, the layers for Liquid Glass: the plate takes the nebula, the sand is flat, the gold hop is the glass layer, and the heaps' light sits on top (plus-lighter).

## Round 4 final, 2026-11-29: One hop

Nick picked 2 ("Round 4 icon 2 is my favorite"). `Tools/icon/sand_icon.py sheets` builds it as an Icon Composer document, [icon-round4/final/AppIcon.icon](icon-round4/final/AppIcon.icon), and renders it with `ictool` into two sheets:

- [home.png](icon-round4/final/home.png): on an iPhone Home Screen in dark and light, and in the Mac's Dock.
- [looks.png](icon-round4/final/looks.png): every iOS 26 look (Light, Dark, Tinted, Clear) and the Mac's two, the four layers apart, and 29pt to 60pt at real pixels.

Same figure, framing and hop as the sketch Nick picked. Four layers, front to back:

| Layer | What | Settings |
|---|---|---|
| Light | A soft round light over the hop's heaps: gold and strong for the song that's playing, quiet and blue where the hop leaves | plus-lighter |
| Hop | The gold sand itself | Liquid Glass, neutral shadow |
| Sand | The rest of the figure, with half the sketch's stray sand (over the nebula, more read as static) | Flat; 25% opacity in the tinted appearance |
| Plate | The nebula: a cloud bank drifting along the rise, magenta to violet to blue to teal, a little brighter where the plate shakes | Flat; 55% opacity in the tinted appearance |

What was tried and dropped:
- A smooth gold glass ribbon along the run, alone or as a thread through the gold sand. It read as paint laid on the figure. The grain is what makes it sand, so the grain is the glass.
- Value noise for the nebula left a grid in the cloud. Twice-warped noise made the marbled swirl that reads as a generated shader. Gradient noise, warped gently, with faint dust lanes, reads as gas.

Tinted and Clear turn every line one colour, and the hop vanished into the figure. The sand layer's tinted opacity (`opacity-specializations`, appearance `tinted`, which covers Clear too) steps it back, so the hop still leads. At 42% with a full plate, Tinted Dark still sank the hop into the paths' dim purple, so the sand is at 25% and the plate at 55% there: the hop is the brightest stroke in every look and the map still shows. Light and Dark render the same: the icon is night on both.

Wiring, once Nick is happy, is the lead's step: `python3 -I Tools/icon/sand_icon.py --app` writes the same document to `App/Resources/AppIcon.icon` (the build is deterministic). That retires `make-icon.py`, which writes the Rose Window there. **Wired 2026-11-29** by the lead, with the Tinted Dark fix (8d01b46); App/Resources/AppIcon.icon is byte-identical to docs/design/icon-round4/final/AppIcon.icon, and make-icon.py is deleted. Nick picked One hop ("Round 4 icon 2 is my favorite") and sees the finished sheets alongside the build.

The website's icons followed on 2026-11-29 (`Tools/site/make-icons.sh`, site.md): Xcode's render at each size, a flat full-square touch icon, and a simplified vector favicon, since at 16px the sand and the stars turn to static.

## What the process taught (keep this)

- **Intricacy is what Nick answers to.** The Rose Window and the knot are many parts crossing over and under with colour moving through them. A few flat shapes read as generic, however good their source.
- **Concepts before craft.** Show a sketch and a credited source per idea, and let Nick pick before any final is built.
- **Break symmetry with the frame, not the figure.** Random unequal mixes of a plate's modes lose the crossings and read as contour maps. A turned window onto a real figure, with its mirror pair slightly unequal, keeps the crossings and still lines up with nothing.
- **Keep the material's grain in the glass.** Liquid Glass on the gold sand kept it sand and gave it an edge; a smooth glass stroke over it read as paint.
- **Check Tinted and Clear for the meaning, not only the shape.** They flatten colour, so a mark carried by colour (gold among blue) disappears. Step the rest back there with a tinted opacity.
- **Watch the double crossing.** Where two crossings nearly meet, the sand heaps into an eight-armed burst. Keep it out of the frame.

- **Glow is the tell.** Lens flares, fog blooms, perfect gradients and gradient comets read as generated art. Round 1 had all four.
- **The four-point sparkle means "AI feature" now.** Don't draw stars that way anywhere in Starhop.
- **Start from a craft with a source, then draw its material:** glass that light passes through, leaf that catches it, ink on paper. A direction with no source is decoration.
- **Code is honest at geometry and at light on a surface, and dishonest at imitating a hand.** One Stroke, a brushed circle, failed for that reason. Its open circle with a star in the gap also read as a crescent and star, which a mark must never echo. It stays in the script (`directions.py stroke`) as a record.
- **Test the silhouette at 29pt** before the detail. A ring of colour, a gold star or a blue field each has to stand alone.
- **An icon fills its tile.** A drawing on black with thin lines is an illustration; at 29pt it's a scratch. Colour has to cover the tile and the shapes have to be bold.
- **No spikes, no eight points.** Four hairline spikes become the AI sparkle at 29pt, and an eight-pointed radiant gold star is the Star of Bethlehem. The Star Map's own round star is ours.
- **Check what a 3D object reads as.** A tipped segmented ring is a pie chart; balls on sticks are a molecule.
