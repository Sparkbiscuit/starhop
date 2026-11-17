# The app icon

The working record for Starhop's icon. The pictures live on the design canvas, **Starhop Design** (https://claude.ai/artifact/RnPL5CD8f1tFrBAi444Rs2, private to Nick): its "App icon" row has round 2 and the process. That canvas is also the standing home of the design language (principles, colour and type, Star Map anatomy) and grows as features land.

## Where it stands (2026-11-17, evening)

Nick turned down round 1 ("very generic and AI... I really need this to look passionate and gorgeous in a human way"). Round 2 is three directions, each from a human craft, rendered by `Tools/icon/directions.py` into `build/icon/`:

| | Craft | Source | Says |
|---|---|---|---|
| **Rose Window** (my pick) | Stained glass | The rose windows of Chartres and Notre-Dame | The Camelot wheel as a window: 12 major and 12 minor panes in the key colours, leaded, with a gold star at the heart |
| **Gilded Sky** | Gilding on ultramarine | Giotto's Scrovegni Chapel vault (1305) | A painted night strewn with gilded stars; three are joined, which is the hop |
| **Finder Chart** | Chart making, as a cyanotype | Star-hopping finder charts; Anna Atkins's cyanotypes | α to β to the faint target in an eyepiece field, stamped in gold foil |

Waiting on Nick's pick. Then: finish the chosen one at 1024 (its fine detail), port it into `make-icon.py`, rebuild `App/Resources/AppIcon.icon` (three layers, so iOS 26 derives dark, clear and tinted), and check it at 29pt.

## What the process taught (keep this)

- **Glow is the tell.** Lens flares, fog blooms, perfect gradients and gradient comets read as generated art. Round 1 had all four.
- **The four-point sparkle means "AI feature" now.** Don't draw stars that way anywhere in Starhop.
- **Start from a craft with a source, then draw its material:** glass that light passes through, leaf that catches it, ink on paper. A direction with no source is decoration.
- **Code is honest at geometry and at light on a surface, and dishonest at imitating a hand.** One Stroke, a brushed circle, failed for that reason. Its open circle with a star in the gap also read as a crescent and star, which a mark must never echo. It stays in the script (`directions.py stroke`) as a record.
- **Test the silhouette at 29pt** before the detail. A ring of colour, a gold star or a blue field each has to stand alone.
