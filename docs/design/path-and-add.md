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

### The gate (group B, 2026-11-29, 00:15)

**Send back three fixes (two in the sheet, one in KeyBadge), then it passes.** Shot from main at 88de08d (routes-redesign, b32bb0e and aa0e24a): `shots/routes-redesign/path/`, phone (Any and 3 between, contrast, AX5, From only, the same song twice), Tap Tempo (empty, at 128, contrast, AX5), iPad both ways and the Mac. Nick's real library: a gate only.

The whole frame passes. The sheet is the path: one line of stars in key colour with the hop line between, the songs as type, the hop in words, Jot in gold on each new link, Save as Chain in words at the foot with the path fading under it. From only and the same song read as specified, and AX5 stacks the controls onto three lines. Tap Tempo is the pad: the prompt, then 128 at its size over BPM and the eight dots, Cancel and Use 128 as words, stacked at AX5 with the song's title no longer overprinted. The Mac's sheet holds a 3-between path whole, with Close leading and Save as Chain trailing.

1. **Fix: on iPad the To row is under the fade** (`ipad-path-3.png`, `-landscape.png`): the form sheet is about 647pt, so a 3-between path ends below the foot and its destination takes a scroll. The sheet is as tall as its path, up to the window less its margins: 540pt wide, the height fitted to the content (a 3-between path is about 720pt), so To shows without scrolling up to 3 between in both orientations. Longer paths scroll, as on the phone.
2. **Fix: an idea doesn't say it's an idea.** Wasted to Ritual is jotted as an idea: the line is dashed and there's no Jot, but the words ("Clash, ≈+2.7%") read like a proven link's, so the dashed line is the only clue and it reads as new. An idea's hop reads as the set page's relation line does (rows.md 3): the relation, then the `lightbulb` glyph and "Idea" in `ink2`, and its flames if it has any.
3. **Fix, everywhere a key shows: the code isn't SF Mono** (the lead's catch: "10B" on From looks like another face). KeyBadge sets the code in SF Mono (`.monospaced()`), whose slashed zero and seriffed 1 show only on 10, 11 and 12, so those codes read as a different face from 2B or 8A and from every BPM beside them. The code is SF Pro semibold with monospaced digits (`.monospacedDigit()`); the fixed minimum widths keep the columns' right edges. One change in `KeyBadge` (and RelationWords' code, line 60), so it reaches every screen; group B's agent can take it in this pass. rows.md 1 now says so.
4. **Polish: Tap Tempo's place on iPad.** In portrait the sheet sits left of centre over the library and inspector, and in landscape low in the window. Present it as Find a Path is: a centred form sheet sized to its content.

Ruled:
- **The hop word follows the mix check** ("Needs a trick" where the mock had "Should work"): right. The sheet says what the check says; the mock was a picture.
- **The cloud lane (§2) waits for the 04:00 wave:** agreed.
- **Fixed along the way** (the search off the main thread, Save as Chain back on iPad, the controls on one line, Jot on the BPM column, `-StarhopRouteNoPicker`): all kept.

Reshoot after 1 to 3: the iPad path both ways, the phone path with Any (the idea hop), and one Library and one set page for the codes.

**Confirmed, 2026-11-29 00:45** (dd58d09, routes-gate b9133df; `shots/routes-gate/gate/`): **passes.** The iPad sheet is 540pt and as tall as its path: To shows at 3 between both ways and at 4 in portrait, and 4 between scrolls in landscape, as ruled. The idea hop reads "Clash, ≈+2.7%" then the lightbulb and "Idea". The codes are SF Pro with monospaced digits in the sheet, the Library and the set page (10B has no slashed zero). Tap Tempo on iPad is a centred 420 by 460 sheet both ways. Still in SF Mono outside KeyBadge, and queued for the 04:00 wave: the codes in Booth, the Star Map, the map's song cards and Jot's played-in key.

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

### The gate (group C, 2026-11-29, 00:00)

**Send back one fix, then it passes.** Shot from main at f78c6f1 (import-redesign, 77852a0): `shots/import-redesign/import-redesign/` and `import-review/`, on phone (default, AX5, contrast), iPad (both orientations) and Mac.

The whole frame passes. One list of ways in everywhere it appears, type on the night with gold glyphs, no capsules or dashed box: Add Songs, the Map's and Library's empty states and page 4 now read as the same thing, which was the point. File review wraps at words at AX5 with the longest seed names; the rekordbox review keeps its non-affiliation line. Paste Notes' toolbar reads right (Read Notes as the confirm word, gold only when there's text).

1. **Fix: the empty states' drop line.** On iPad and the Mac the Map's and Library's empty messages still end "Or drop the file here." (`DropHint`, `empty.dropHint`): a second way of saying what Add Songs now says under its list, and "the file" reads as if one were expected. Take `DropHint` out of the message and put Add Songs' own drop line under the empty state's list, 36pt below it, centred: the `tray.and.arrow.down` glyph and "Or drop a file anywhere in this window." 14 `ink2` (`importHome.dropAnywhere`), shown where `DropHint` showed (the Mac, and iPad regular width). Retire `empty.dropHint` from the catalogue and from Tools/strings/approved.txt. Reshoot `ipad-map-empty-landscape` and `mac-map-empty`.
2. **Polish: Paste's colour, one rule.** Paste is `ink1` (glyph and word) when there's something to paste and `ink3` when not, as on iPad; on the Mac it's gold. Read Notes stays the sheet's one gold.
3. **Polish: page 4's djay row on the Mac** carries the same non-affiliation line as Add Songs ("Starhop isn't affiliated with djay or Algoriddim.", 12 `ink2`, aligned with the titles). It's the same row; the line goes where the row goes.

Rulings on the lead's three:

- **The Mac's page 4 Back** goes plain, like Not Now: the word in `ink2`, no fill (neither is the page's action; the rows are). To group E with the Plans fades and the Mac Plans footer, as the lead proposed.
- **The iPad Paste Notes portrait shot** predates the alignment fix; landscape shows it fixed. Reshoot portrait with fix 1's reshoots.
- **The phone list sitting above centre with night below:** keep it. The block's middle sits at about 43% of the screen, the optical centre, and the Map's and Library's empty states put their title and message above the same list, so the three line up as you move between them. Moving the list down would leave Add Songs alone at a different height; top-aligning it under the title would read as a settings list, not a choice.

Not this change's: the Mac sidebar's selection is blue where iPad's is gold. macOS uses the app's accent there only when the system accent is Multicolor, so it may be this Mac's setting; worth one check that the Mac target gets the asset catalogue's AccentColor, with group E.

**Rechecked with group E** (onboarding.md, "The group E recheck", 2026-11-29 11:10): fix 1 and polish 3 pass; the Mac's Paste Notes reshoot is owed, and the sidebar's accent is still unchecked.
