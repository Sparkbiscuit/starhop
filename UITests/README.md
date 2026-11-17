# StarhopUITests

Accessibility and editing checked by machine, and the art director's shots, on starhop-phone and starhop-ipad. iOS Simulator only, in its own scheme, so the Starhop scheme and the release archives never build it.

```
Tools/uitests/run.sh phone      # or ipad; --no-build reuses the last build
Tools/uitests/run.sh ipad -only-testing:StarhopUITests/VoiceOverTests
Tools/uitests/run.sh phone -only-testing:StarhopUITests/GateShots
Tools/uitests/extract-shots.sh build/uitests/phone-<stamp>.xcresult shots/m1-gate
```

On iPad every launch turns the simulator to landscape first, as the shots are: in portrait the Library beside the inspector is a compact table with no column header, and the table's known issues aren't matched. A fresh boot can still come up in portrait, so iPad shots need it turned first (Tools/shots/routes/map.txt). `run.sh` builds, takes the shots lock that `Tools/shots/shoot.sh` uses, boots and holds the simulator, runs the tests (14 minutes at most), then shuts down what it booted. The log and the result bundle land in `build/uitests/`. The tests need Nick's library, `DJ notes.enriched.segue.json`, at the root of this checkout or the main one (or `SEED=path`); without it they skip. `Fixtures/made-up-library.json` is a three-song library with a song that has no key.

Each test is one launch with the `-Starhop*` debug flags and one screen.

| Suite | Checks |
|---|---|
| AuditTests | Apple's accessibility audit on first launch, the map around Wasted, the Library (dark and light), Song for Wasted (dark and light), the import done sheet and Go to Song |
| VoiceOverTests | The map reads before, focus, after, each card with its line's facts; sharps as words; "Key unknown" and "Length unknown"; Song's transition rows read the same way, and its length credits Apple Music; each Library row's art names the song it plays |
| HitTargetTests | Every button on those screens, and the player, is 44pt or more |
| DynamicTypeTests | The Library and Song at AX5: the audit, plus no two pieces of text overlap |
| KeyboardTests | iPad: ⌘1, ⌘2, ⌘K, ⌘F (map and Library), ⌘O (and ⌘O with the cursor in search), Space on a selected row, Down and Up from a tapped row (one row a press, the last row holding), a space typed in search |
| SmokeTests | M1: launch and import (the map after the import, its cards drawn), open a Song from the Library, a set's page (`-StarhopDemoSet`), Ideas (the Library's Ideas row on iPhone, the sidebar's on iPad) and the Network; each passes the audit |
| EditingTests | M1, through the real screens. A transition added from a Song page through the picker, rated, starred and deleted (asked once); a set made, two songs added through the picker, one removed; iPad: ⌘Z puts the transition back with its flames and star, and the song back in the set. New Set's name is selected so typing replaces it; the set page's title menu renames. Space, N and the digits type in the notes field. iPad: Wasted to Ritual rated in the inspector beside the map while Wasted plays (the app answers, the map is whole). iPhone: a transition edited from a Song page pushed over the map, closed, and the map whole after going back |
| GateShots | Not checks: the art director's shots (below). Every new screen and state, attached as full-screen PNGs |
| ShowOnMapTests | TestFlight build 40's freeze and blank map, the iPad's camera beside the inspector, and the camera after an off-screen focus change. Show on Map on Wayside while its preview plays: iPhone's Song tile (and the tile after scrolling the Song page a little), the row's context menu and leading swipe (from the top of the Library, and from a Library scrolled down so the tab bar has minimized), iPad's inspector; and the map opened on Wayside as it starts playing. iPhone also: the hop to Wasted from a Library scrolled until the tab bar has minimized (asserted) while Wayside plays; Show on Map from a Song page pushed on the Map tab, playing and not; and the map coming back after the focus moved under the Library tab, and under a pushed Song page. The app goes idle after the tap and answers a snapshot, the map comes up around the song within 5 seconds with its focus card drawn (read from its own pixels), whole on screen and where the camera puts it (within 30pt of the map's middle, or of where the tree, centred, has it), and it keeps answering |

## What the audit leaves alone, and why

`Audit.swift` names each one where it's filtered:

- Map card text: fixed type scaled by zoom, as the spec says; each card's VoiceOver label has every word.
- A map card's other stats row: each card carries both the node's and the focus's key and tempo, so it can morph from one to the other through a hop. The row it isn't showing sits at opacity 0 and VoiceOver reads the card as one element, so only key, tempo or "BPM" text that isn't drawn at all is let off.
- Text in a navigation bar: the bar caps its size and offers the Large Content Viewer.
- The system's search field placeholder, the keyboard's QuickType bar, its key caps, and the iPad table's column headers.
- Text seen through a bar's glass, or behind a sheet or popover: VoiceOver stays in the sheet on purpose.
- Map card text under the iPad sidebar or the inspector: the map fades out under a panel's edge on purpose.
- Contrast the audit misreads on Liquid Glass and selection pills: each element it names is measured again from its pixels, and an unnamed one only passes when every piece of text on screen measures 4.5:1 or better.

## Known issues

Real, and left to the screens' owners. They're recorded as expected failures, so a run says "with N failures (0 unexpected)"; the log prints `KNOWN ISSUE NOT SEEN` once one is fixed, and its entry can go.

- The iPad Library table: its rows, columns and header grow with the text and nothing overlaps at AX5 (gate round 3), but the audit still predicts clipping and partial Dynamic Type for cells at the default size, where names keep to one line, and for a few unnamed cells at AX5.
- The iPad sidebar: the count is `ink2` and the selected label a deeper gold now, and the column widens at accessibility sizes so "Map" and "Library" stay whole on screen; the audit still reports those two words as clipped at every size.
- The iPhone import sheet at the default size: the audit predicts its fitted detent clips a few unnamed elements at larger sizes. At accessibility sizes the tiles and buttons stack and the sheet scrolls; the iPad's sheet passes.

## Not covered here

- The Mac: Mac UI tests can't run while its screen is locked. Check by hand: a space typed in search stays a space; Space on a selected row plays; ⌘O, ⌘F, ⌘K, ⌘0, ⌘1, ⌘2; arrow keys move the gold ring on the map and Return refocuses; after a click on a Library row, Up and Down move the selection (the row in the accent colour) and Return shows the song on the map.
- A real VoiceOver walk: XCUITest's VoiceOver service needs iOS 27, and the simulators run 26.5, so these tests read the accessibility tree VoiceOver walks.
