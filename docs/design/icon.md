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

## What the process taught (keep this)

- **Glow is the tell.** Lens flares, fog blooms, perfect gradients and gradient comets read as generated art. Round 1 had all four.
- **The four-point sparkle means "AI feature" now.** Don't draw stars that way anywhere in Starhop.
- **Start from a craft with a source, then draw its material:** glass that light passes through, leaf that catches it, ink on paper. A direction with no source is decoration.
- **Code is honest at geometry and at light on a surface, and dishonest at imitating a hand.** One Stroke, a brushed circle, failed for that reason. Its open circle with a star in the gap also read as a crescent and star, which a mark must never echo. It stays in the script (`directions.py stroke`) as a record.
- **Test the silhouette at 29pt** before the detail. A ring of colour, a gold star or a blue field each has to stand alone.
