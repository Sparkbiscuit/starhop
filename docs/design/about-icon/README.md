# About's icon

Nick, 2026-12-01, on About's header: "the three star thing above it is a relic, replace with some version of the app's icon please (consult art director)". The art director's call: **the icon itself**, the tile as the system draws it, over the wordmark. It's the shape people tap on the home screen and see in the store, and the lockup everywhere else is the icon beside the mark, so About stacks the same two.

**The files** (made by Icon Composer's `ictool` from `App/Resources/AppIcon.icon`, the Default rendition; the icon has no separate dark rendition):
- `about-icon-ios@2x.png`, `@3x`: iPhone and iPad, the iOS tile.
- `about-icon-mac@1x.png`, `@2x`: the Mac, the macOS tile.

Each is exported at 80 pt, full-bleed (the tile fills the image; only its corners are clear), so it can grow with the text. They are bitmaps because the icon's art is.

**The layout**, at the wordmark's 20 pt of cap height:
- The tile is **60 × 60 pt**, centred over the wordmark's file.
- **18 pt** from the tile's bottom edge to the wordmark's cap top. The comet's star rises about 4 pt above the cap top, its light about 8, right under the tile's lower right corner. 18 keeps that light clear. At 14 it nearly touches.
- Both scale with the wordmark (the same @ScaledMetric factor): the tile is 3 times the cap height up to 80 pt, and the gap 0.9 times the cap height with no cap, so the star's light stays clear at the largest sizes.
- No shadow, border or glow of our own. It's decorative to VoiceOver; the wordmark already says "Starhop".

`about-header-mock.png` compares 60 at 18, 60 at 14, 72 at 18 and 52 at 16, night over day. The first is the pick.

## The hop's other places (2026-12-01)

About was the first of six places that drew `StarhopMark`, the three gold stars on a rising line, the old icon's heart. Nick called it "a relic", and the icon it came from is gone. So it goes from the other five as well (the art director's call; Nick sees it on TestFlight):

**Built in 831e0b9 (main, for 1.0.1); gated by the art director the same day, passing on every shot** (phone at the default size and AX5, iPad, Mac). About and the five places share one view, `AppIconTile`. `StarhopMark.swift` is gone.

| Where | Now | Becomes |
|---|---|---|
| Plans, the header (`PlansSheet.marketingWords`) | the hop, 64 pt, drawing on | the icon tile (`AboutIcon`), 64 pt, still |
| Plans, a lifetime owner (`lifetimeOwned`) | the hop, 64 pt | the icon tile, 64 pt |
| The Map with no library (`MapEmptyState`), the first screen a new user sees | the hop, 132 pt, drawing on | the icon tile, 80 pt (the files' own size), still, 22 pt over the title as now |
| The Library with no songs (`LibraryEmptyState`) | the hop, unlit, 56 pt | `music.note.list`, the Library's own symbol, as ContentUnavailableView draws an icon (the Song Picker's empty state already does this) |
| A set with no songs (`SetPage.emptyState`) | the hop, unlit, 56 pt | `list.number`, the Sets symbol, the same way |
| The inspector with nothing to show (`InspectorEmpty`, iPad and Mac) | the hop, unlit, 40 pt | nothing: the title and its line alone, as Apple's inspectors do |

- **Why the tile in three places and a symbol in the rest.** The tile is the brand: About, Plans and the welcome are where Starhop introduces itself. An empty list is a working screen, and every other empty state in the app already shows its section's symbol in ink3.
- **The tile** is the same as About's: the full-bleed `AboutIcon` image with its own corners, and no shadow, border or glow. It's decorative to VoiceOver, since the title beside it speaks.
- **No motion replaces the hop's draw-on.** The sheet's own presentation is the motion.
- **The Star Map's symbol** (the `Hop` template image in the tab bar, the sidebar and menus) stays. It's the section's symbol, not a logo, and it says "map of stars" at 17 pt.
- **Once nothing uses it,** `StarhopMark.swift` and `HopGeometry` can go.
- **No strings change.**
- **Shots:**
  - starhop-phone: Plans (free), Plans (lifetime), the Map with no library, the Library empty, an empty set, each at the default size and AX5.
  - starhop-ipad: the inspector with nothing selected.
  - The Mac: Plans and the inspector.
