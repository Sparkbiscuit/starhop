# Find a Path and Add Songs, without the template (2026-11-28)

The whole-app audit's findings 1 and 2 (desk/2026-11-28-app-audit.md). Both screens were built from a kit: stacked filled buttons, boxed fields, chips, a dashed drop box. Same rule as Booth and the rows (art-bar.md rule 16): stars in key colours, hop lines, type and space on the night. Mocks in `path-and-add/` (`mocks.swift`, `after-*.png`, `before-after-*.png`); the words here win where they differ.

Agents: B builds Find a Path, C builds Add Songs. Each ends with the template test on its own shots (iPhone, iPad portrait and landscape, the Mac, AX5, Increase Contrast), then `Tools/verify.sh --quick`. New strings go in `Tools/strings/approved.txt`.

## Find a Path (`App/Features/Routes/RouteSheet.swift`)

### The look, in one paragraph

The sheet is the path. From is its first star and To its last, and the suggestion fills the stars between, so there are no separate From and To boxes: one vertical line of stars in a 26pt gutter, each in its key colour, joined by the hop line from key colour into key colour, solid where the link is already yours and dashed where it's new. Each song is type beside its star. Between two stars, the hop in words. One action at the foot, in words: Save as Chain. Show in Star Map is the toolbar's.

### The parts, top to bottom

- **Toolbar.** Close (the system's) leading, "Find a Path" centred, and trailing the hop glyph (`Image.hopSymbolName`) in `goldText`, which is Show in Star Map (its label and help, as now; disabled with no path). The Mac's header row gets the same glyph trailing.
- **Songs Between.** One line: "Songs Between" 13 `ink2`, then the words Any, 1, 2, 3, 4 at 15pt, each with a 44pt target. The chosen one is `ink1` semibold with a 2pt `ink1` underline 5pt under its baseline; the others `ink2`. "Another Path" trails in `goldText` semibold, as now. No segmented control on any platform (`NightSegmented` and the `Picker` go from this sheet). VoiceOver reads the words as one adjustable control ("Songs Between, Any").
- **The path.** Each song a line, at least 62pt tall: its star in the gutter, then the title 17 semibold `ink1` and artists 14 `ink2` (wrapping, never cut), then the key as its code (rows.md 1) and BPM 15 `ink2` monospaced, trailing in fixed columns. No artwork, no card around the path.
  - **The ends** have their word over the title, "FROM" and "TO", 11 semibold `ink2`, 0.8pt tracking; their star is 12pt with a 22pt `ink1` ring. Middle stars are 10pt. Every star has a soft glow in its own colour (radius 5).
  - **Tap an end's words** to change it (Go to Song, as the boxes do now). **Tap any star** to play its preview; while it plays the star breathes (scale 1 to 1.25, 1.2s, ease in-out; none under Reduce Motion). The middle songs' words play the preview too.
  - **Between two songs**, a 40pt line in the title column: a saved link reads its relation in words and its flames ("Key +1, +1.6%" and 🔥🔥🔥), 13 `ink2`; a new link reads "Should work" in `bandGood` semibold, then its relation ("Should work, key +1, +0.8%"), with a "Jot" word trailing in `goldText` semibold (44pt target). The words are RelationChips' words from rows.md 3; the picker's chips, "Saved" and the energy chip go.
  - **Jot** jots that one link as an idea (`proGate(.newTransitions(1))`, its own undo step), and the word becomes "Jotted" in `ink2` with a checkmark. The line stays dashed: an idea isn't proven. "Jot the Links" as a button goes.
- **The foot.** "Save as Chain" with the `link` glyph, 17 semibold `goldText`, centred, and under it "5 songs, Paper Lanterns to Last Tram Home" 13 `ink2`. No fill, no capsule, at least 64pt tall. It stays at the foot over the scrolling path (the safe-area bar as now), with the content fading to `nightNavy` over 24pt above it instead of the hard edge. On the Mac the foot row is Close leading and Save as Chain trailing, in words.
- **No other buttons.** Show in Star Map lives in the toolbar; Jot lives on each new link.

### States

- **From picked, no To:** the From line, then a dashed `ink3` line down to a hollow `ink3` ring with "TO" and "Pick a song" in `ink2`. Tapping it opens Go to Song (as now, which opens it on arrival).
- **No path:** From, the dashed `ink3` line with `route.none`'s words beside it in 14 `ink2`, then To. The foot is hidden. Another Path is disabled at 40%.
- **Same song:** `route.sameSong` in the gap, as above.
- **Everything saved:** no Jot words; the line is solid all the way.

### Sizes and platforms

- **AX sizes:** a song's code and BPM go under its artists, so the words get the full width. "Songs Between" takes its own line, the five words the next (wrapping if they must), Another Path the third. The foot scrolls with the path (as now). The gutter stays 26pt.
- **iPad** (form sheet) and **Mac** (540 × 640): the same column, 16pt margins.

### Strings

New: `route.hop.jot` "Jot", `route.hop.jotted` "Jotted", `route.chainSummary` "%1$lld songs, %2$@ to %3$@" (plural-aware), `route.endFrom` "FROM" and `route.endTo` "TO" (or reuse `jotFrom` and `routeTo` upper-cased with `.textCase(.uppercase)`, which is better: no new strings). `route.jotLinks` and `jot.saved` stop being used here.

### Tests

`UITests/SprintTests.swift` taps `route.saveChain` and `route.another`; keep both identifiers, and `route.showInSky` on the toolbar glyph, `route.from` and `route.to` on the ends' words. Each Jot gets `route.hop.jot.<index>`.

## Add Songs (`App/Components/EmptyStates.swift` `AddChoices`, `App/Features/ImportHome/ImportScreen.swift`)

### The look

The ways in are a list of type on the night, the same rows as onboarding page 4 (rows.md 6): no capsules, no gold fill, no dashed box. Because `AddChoices` is also the Map's and the Library's empty state, those change with it, and that's wanted: one way to show the ways in, everywhere.

### The parts

- **Each way** is one row, at least 64pt: its glyph 20pt medium in `goldText` in a 30pt column, the title 17 semibold `ink1` and the line under it 14 `ink2`, a `chevron.right` 13 semibold `ink3` trailing. The whole row is the button (pressed: `ink1` at 6% behind it, radius 12, as a list row highlights). Order and glyphs as now: Jot a Transition, Add from Apple Music…, Paste Notes…, Import a File…, and on the Mac Import from djay….
- **The lines** are onboarding page 4's (`onboarding.bring.jot`, `.appleMusic`, `.pasteNotes`, `.file`, `.djay`). No new strings for them. Build the row once (a `WayInRow` in `App/Components/`, fed by onboarding's ways enum), and use it in both places.
- **djay** keeps its non-affiliation line under its row, 12 `ink2`, aligned with the titles.
- **The drop zone goes.** On iPad and the Mac, 36pt under the list, centred: the `tray.and.arrow.down` glyph and "Or drop a file anywhere in this window." 14 `ink2` (new string `importHome.dropAnywhere`). A drag still lights the window with the existing drop overlay, and a file still imports from anywhere in it. The iPhone shows no drop line. The zone's in-progress state ("Opening backup…" with a spinner) moves under the list in the same place, replacing the drop line while a read runs.
- **The column** is 420pt wide on iPad and the Mac (it grows with the text to the room there is at accessibility sizes), and sits a third of the way down, as now.
- **The Mac** uses its own sizes: the title `.body` semibold, the line `.subheadline`, rows at least 52pt, the glyph 17pt.

### Sizes

- **AX sizes:** the rows grow, the line wraps, the chevron stays trailing; the column takes the full width less 20pt margins.
- **Empty states** (Map and Library): the same list under their title and message, as wide as the column limit allows (`addColumnLimit`, as now).

### Tests

Keep `empty.jot` on the Jot row (OnboardingTests, AuditTests, HitTargetTests wait for it). `importHome.dropZone` goes with the zone: GateShots and GateShotVariants wait for it as "the Import page", so give the list `importHome.ways` and point both at it. UITests/README.md's table changes to match.

### Who builds it

Agent C, with onboarding page 4's rows from rows.md 6: the same row, so it should be one agent and one view. Agent A (onboarding and plans) stays out of page 4's rows.
