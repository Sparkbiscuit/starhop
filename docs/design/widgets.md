# Home Screen widgets

**Ruling: build them, two sizes, quick actions only, for the 1pm build. One swap: the medium's third action is the Star Map, not Add Songs.** Add Songs is something you do once, when you set up. A Home Screen slot is for what you do every week: capture a transition, play a night, look at the map. With no App Group there's no library data in the extension, so nothing here pretends to know your songs. Each widget is a set of doors, and it never changes, so its timeline is one entry, kept, as with Jot's Lock Screen widget.

Sources: docs/design/navigation.md (Capture outside the app), docs/design/booth.md (Entry points), docs/design/art-bar.md, `Widgets/JotLockScreenWidget.swift`.

## Small: Jot a Transition

```
┌────────────────────┐  nightNavy
│ ( ✎ )              │  44pt gold circle, goldInk glyph
│                    │
│                    │
│ Jot a              │  17pt semibold, white
│ Transition         │
└────────────────────┘
```
- **Background:** `nightNavy` #060911 as the `containerBackground`. Flat: no stars or nebula, since nothing moves at rest and a field behind text costs legibility.
- **Top left:** a 44pt `starGold` circle with `square.and.pencil` at 20pt semibold in `goldInk`. It's the widget's one gold fill, as in the app, because Jot is the primary action (art-bar rule 5). Never white on gold.
- **Bottom left:** "Jot a Transition", 17pt semibold white, up to two lines, leading-aligned, with 16pt insets.
- **Tap:** `starhop://jot`, which opens Jot with From focused, as the Lock Screen widget does.

## Medium: Jot, Booth, Star Map

```
┌──────────────────────────────────────────┐
│ ( ✎ )               ┌──────────────────┐ │
│                     │ 🎧  Booth         │ │  surface1, 14pt corners
│                     └──────────────────┘ │
│ Jot a               ┌──────────────────┐ │
│ Transition          │ ⟡  Star Map       │ │
│                     └──────────────────┘ │
└──────────────────────────────────────────┘
```
- **Left half:** the small widget's Jot, the same glyph, circle, words and link, so the two sizes read as one thing.
- **Right half:** two rows of equal height, 8pt apart, each a `Link`.
  - **Booth:** `headphones` at 17pt in `ink`, then "Booth" at 15pt semibold white. Opens `starhop://booth`, which resumes the night if one is open and otherwise shows Booth's empty state, as the quick action does.
  - **Star Map:** the hop symbol (`Image.hopSymbolName`, the app's own) at 17pt in `ink`, then "Star Map". Opens `starhop://map`, the Star Map as you left it.
  - **Rows:** `surface1` fill, 14pt continuous corners, 1pt `hairline` border, 12pt inner padding.
- **No gold on the right.** One gold fill per widget, and it's Jot's.
- **Glyphs** are white (`ink`), not gold: in the app, gold glyphs mark the current place, and nothing here is current.

## Plumbing the design needs

- **Two new links** in `StarhopLink`: `starhop://booth` and `starhop://map`. They're answered where `jot` is (`RootView`): Booth through `BoothRequests.shared.request()`, the map by setting the section.
- **The hop symbol** is a custom symbol in the app's asset catalog. Give the extension an asset catalog with it, and move `jotGold` there as `starGold` while you're at it. If it can't make 11:15, use `sparkles` and say so in What to Test. Don't ship a different glyph silently.
- **Colours** the extension needs: `nightNavy`, `surface1`, `hairline`, `starGold`, `goldInk`, `ink`. Take them from the app's palette and don't retype them.

## Rendering modes

- **Full colour:** as drawn above.
- **Tinted and clear (iOS 26):**
  - the gold circle is `widgetAccentable()`, so it takes the person's tint;
  - its glyph stays knocked out;
  - the rows' fills drop to the system's material;
  - every glyph and word is primary.

  Nothing may rely on gold alone, and nothing does, since every door has its word.
- **StandBy:** the small Jot. Its black ground and large glyph already suit a night stand.

## Where they appear

- **iPhone and iPad Home Screens and Today View:** small and medium.
- **The Mac desktop and Notification Center:** the same two, at no extra cost, since the extension builds for the Mac. Links open the app's window.
- **Not large or extra large:** with no data there's nothing to fill them with.

## Accessibility

- **Each door is one element:** "Jot a Transition", "Booth", "Star Map", each a link.
- **The small widget** is one element with Jot's label.
- **Text at large sizes:** the system scales widget text within limits. "Jot a Transition" may take its two lines. Row titles stay one line and are short enough.

## Strings (new, DRAFT)

- **Gallery names and descriptions:**
  - Small: "Jot a Transition", "Jot a transition the moment you hear it."
  - Medium: "Starhop", "Jot a transition, open Booth or go to the Star Map."
- **Reused:** "Jot a Transition" (`jot.title`), "Booth" (`booth.title`) and "Star Map" (`section.map`).

## If there's time: a Booth control

Nick asked for more Control Center. A second control beside Jot's: **Booth**, `headphones`, white (not gold, since Jot's control is the gold one), opening `starhop://booth` through an `OpenIntent`. It goes in Control Center, on the Lock Screen's corners and on the Action button: the walk to the booth, phone in hand, one press. It's the same plumbing as `JotControl`. Build it only after both widgets are done.

## What the gate checks

On starhop-phone and starhop-ipad, by hand or with a gallery shot:
1. **Small and medium** on the Home Screen, dark, in full colour and tinted.
2. **Each door** opens what it says: Jot with From focused, Booth's empty state, and the Star Map.
3. **Booth with a night open** opens on that night.
4. **The Mac:** both widgets in the widget gallery.

## Not now

- **Data widgets** (a recent transition, Try Next, a set's next song) wait for an App Group and the library in a shared container.
- **A ShazamKit "what's playing" widget** waits for the ShazamKit service on the App ID and a real microphone.
