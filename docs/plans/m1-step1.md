# M1 step 1: Editing everywhere (plan for the night of 2026-11-16)

Written by Fable 5.2 for the overnight sprint; saved by the lead. P0 is done: the Mac fixes are on main (cfd6269), and the string catalog's union merge driver is set in `.git/info/attributes`.

Summary: ten packets in two waves, about 5.5 hours of building, then regression, the design gate and the release run. No database migration (v1 already has every table and column step 1 needs). Undo is in memory, the web's semantics, built on tombstones. None of the Network view tonight.

## 1. What's in and what's not

**In, finished on iPhone, iPad and Mac**
- **Transition editor:** flames, technique, status, cue points (out and in), notes, star, and delete with undo. A pushed page on iPhone; the inspector on iPad and Mac.
- **Add a transition:** "next" or "what leads in", from a Song page, the inspector, or a map card's context menu. A song picker over the library, best key and tempo matches first, with search.
- **Sets and chains:** the list, new set or chain, rename, delete (undo), the set page with the transition between each pair (saved, or "Save Transition"), add songs, reorder, remove (undo), and the flow chart.
- **Shell:** the iPhone Sets tab; Sets, Ideas and Import in the iPad and Mac sidebar. Ideas is a list. Import is a page with Open Backup and the drop hint.
- **Map:** four steps each way.
- **Undo:** ⌘Z through each window's `UndoManager`, plus an Undo banner after every delete, since iPhone has no visible ⌘Z.
- **Tests:** the XCUITest smoke test on phone and iPad.

**Not tonight**
- **Network view: none of it.** It's step 3, it needs its own layout port and a pinch and pan canvas, and it lands in `MapScreen.swift`, which tonight already takes four steps and new menu items. The Tree/Network switch goes in once this build has been on Nick's phone.
- **Tapping a map line** to open its transition. Hit-testing curves inside the map's scroll view is the riskiest thing to add next to the freeze fix.
- **The focus card's action row** ("Add next", "Set"). It changes the card's height, which feeds layout and Fit.
- **Reverse, Make Mashup and bars.** Transition IDs derive from from, to and kind, so both actions are delete plus create. The store gets them with tests; no UI.
- **Delete song UI.** Store and tests only, because the web's undo test needs it.
- **Undo of "change match".** Nothing calls it until Apple Music (step 2). It's the one web test not ported tonight.
- **Redo.** The web has none.
- **Everything else:** "What fits next" as its own section, extend with longest chain, duplicate, exports, set date, venue and notes, drag from Library into a set, Apple Music search in the picker, free-tier limits (M3), and an iPhone entry for Ideas (art director's call later).

**Cut order if a checkpoint slips** (cut whole features, never halves)
1. Ideas and Import rows. `AppSection.sidebar` is one list, so this is a one-line cut.
2. The flow chart.
3. Cue points.
4. Sets entirely. The build is then transition editing plus four steps.

## 2. Schedule

| Time | What |
|---|---|
| 23:00 to 23:20 | P0, lead |
| 23:20 to 01:30 | Wave 1: A, B, C, F in four worktrees |
| 01:30 to 02:15 | Merge wave 1, full regression, then A2 (serial, on main) |
| 02:15 to 04:45 | Wave 2: D, E1, E2, H; G starts when H ends |
| 03:45 | Checkpoint: apply the cut order to anything not on track for 04:45 |
| 04:45 to 05:30 | Merge wave 2, regression, G's tests run |
| 05:30 to 07:30 | Design gate: shots, art director, at most two fix rounds |
| 07:30 to 07:50 | Fable's pre-cut look; status.md and the copy table committed |
| 07:50 | Freeze. No edits in the checkout after this (docs/lessons.md, build 40) |
| 08:00 to 09:15 | Release run |

## 3. Packets

**P0. Housekeeping (lead).** Done. Rules for every worktree: run `xcodegen generate`; pass `-derivedDataPath <worktree>/build/DerivedData` on every xcodebuild.

**A. Store editing and undo (Opus). Depends on nothing.**
- Owns:
  - `Packages/StarhopCore/Sources/StarhopCore/Editing/SetlistEditing.swift` and `TransitionEditing.swift` (new, pure)
  - `Packages/StarhopStore/Sources/StarhopStore/LibraryEditor.swift` and `UndoEntry.swift` (new)
  - `StarhopDatabase.swift` (adds `var editor`)
  - new test files in both packages
- Goal: the API in section 5.
- Tests: `web/src/lib/state.test.ts` case for case.
  - The three undo cases.
  - "Importing again fills gaps, never overwrites".
  - The fifth (change match) keeps its forward half in `ReplaceSongTests`; its undo is deferred.
  - Native cases: re-adding a deleted pair revives the row; undo after a re-add is a no-op; undo twice is a no-op; a transition isn't restored when either song is gone; a deleted set comes back without slots whose songs are gone; a mashup is found from either side; status never drops through add; move and insert at index.
  - A build 65 (v2) database opens with `migrationIDs == ["v1", "v2"]` and no row changed.
- Done: both packages green with counts quoted; no public API removed.

**B. Map to four steps (Opus). Depends on nothing.**
- Owns:
  - `Packages/StarhopCore/Sources/StarhopCore/MapLayout/MapMetrics.swift`, `MapTree.swift`, `MapLayout.swift`, `MapCamera.swift`
  - `Tests/.../MapLayout/MapLayoutTests.swift`, `MapCameraTests.swift`, `MapFixtures.swift`
  - `App/Features/Map/MapModel.swift`, `SongCard.swift`
- Read-only for everyone tonight: `MapScrollRequests.swift` and its tests.
- Goal:
  - `steps: 4` in all four presets.
  - Limits `[3, 2, 1, 1]` on phone and `[6, 3, 2, 1]` on iPad and Mac (art director may change them).
  - `MapTree` builds with caps. Today it builds every simple path with `[Int.max]`, which is fine at two steps and exponential at four.
  - Hops to a card three or four steps out take the existing jump crossfade, not the morph.
  - `setLibrary` returns early when the graph's edges, their order and the titles are unchanged, so a notes or cue edit never moves the camera.
- Tests: four-step layouts (no overlaps, "N more" lanes); Fit keeps the focus and step 1 at 0.8 or more; a 500-song, 5,000-transition graph lays out inside a stated budget; all 288 existing core tests unchanged.
- Done: all 48 existing UI tests on phone and iPad unchanged, `ShowOnMapTests` above all.

**C. Shell (Sonnet xhigh, Opus reviews the diff before merge). Depends on nothing.**
- Owns:
  - `App/Model/AppSection.swift`, `AppModel.swift`, `LibraryModel.swift`
  - `App/Shell/CompactRoot.swift`, `RegularRoot.swift`, `RootView.swift`, `StarhopCommands.swift`
  - `App/Debug/DebugLaunch.swift`
  - stub files `App/Features/Sets/SetsScreen.swift`, `SetPage.swift`, `App/Features/Transition/TransitionEditor.swift`, `App/Features/Ideas/IdeasScreen.swift`, `App/Features/ImportHome/ImportScreen.swift`
  - its section and command strings
- Goal:
  - `AppSection` gains `sets`, `ideas` and `importing = "import"`, with `compactTabs = [.map, .library, .sets]` and `sidebar`.
  - Going compact while on Ideas or Import moves to Library; the `TabView` has no tab for them.
  - The paths become `[AppRoute]` (`song`, `transition`, `set`), with a `setsPath`.
  - The inspector shows a song or a transition.
  - Intents: `showSong` (unchanged signature), `editTransition(_:)`, `showSet(_:)`, `newSet(kind:)`.
  - `LibraryModel` gains `setlists` and `ideas` from two separate observations that don't bump `revision`.
  - Menus: Transition (New Transition, N) and Set (New Set); ⌘1 to ⌘5 for sections.
  - Debug flags: `-StarhopSection sets|ideas|import`, `-StarhopSet <name>`, `-StarhopDemoSet YES` (the longest chain as a set, through the existing repository), `-StarhopTransition "<from>|<to>"`, and `-StarhopScratch YES`. Scratch opens `Scratch.sqlite`, so Mac Debug runs never touch the library Nick tests with; the TestFlight Mac app shares the container.
- Done: three destinations build with 0 warnings; the existing UI tests pass, `KeyboardTests` included.

**F. Song picker (Sonnet xhigh). Depends on nothing; new files only.**
- Owns: `Packages/StarhopCore/Sources/StarhopCore/Library/NextSongRanking.swift` with tests; `App/Features/Picker/SongPicker.swift`, `SongPickerRequest.swift`; its strings.
- Goal:
  - A request carries a title, the base song, a direction, excluded IDs and an `onPick` closure.
  - With no query it ranks by `TempoRelation.compatScore`, as the web's `LinkPicker` does; with a query it uses the existing library search.
  - It marks songs already linked.
  - A sheet on iPhone, a popover or sheet elsewhere.
- Tests: ranking order both directions, exclusions, missing key or tempo last.

**A2. Undo and actions in the app (Opus). Serial, after A and C merge.**
- Owns: `App/Model/LibraryActions.swift`, `App/Components/UndoBanner.swift`; edits to `RootView.swift` and `AppModel.swift` (their owner is done); the undo strings.
- Goal:
  - One `@MainActor LibraryActions` per window. It wraps `LibraryEditor`, registers each `UndoEntry` with the window's `UndoManager` (40 levels, with an action name), and publishes the latest for the banner.
  - The banner performs its own entry directly, never `undoManager.undo()`: text fields share that manager, and restores are idempotent.
  - Mounts the banner and the `SongPicker` sheet.

**D. Transition editor and entry points (Sonnet xhigh). After A2.**
- Owns: `App/Features/Transition/TransitionEditor.swift` plus new `FlameRating.swift`, `TechniquePicker.swift`, `CuePointField.swift`; `App/Features/Song/SongDetail.swift`, `TransitionRow.swift`; `App/Features/Map/MapCanvas.swift` (context menu items only, no geometry); `transition.*` strings.
- Goal:
  - A row opens the editor; "+" on Mixes Into and Comes From opens the picker.
  - Picking saves and opens the editor.
  - Notes commit on blur or after 400ms, never per keystroke.
  - `app.isEditingText` is set, so Space still types a space.
  - 1 to 5 rate on Mac and iPad.

**E1. Sets list and set page (Sonnet xhigh). After A2.**
- Owns: `App/Features/Sets/SetsScreen.swift`, `SetPage.swift`, new `SetRow.swift`, `SetTransitionRow.swift`; `sets.*` strings.
- Reference: `web/src/views/SetsView.tsx`.
- It mounts `SetFlowChart(songs:)`; E2 fills in the body.

**E2. Flow chart (Sonnet xhigh). After wave 1.**
- Owns: `Packages/StarhopCore/Sources/StarhopCore/Sets/SetFlow.swift` with tests; `App/Features/Sets/SetFlowChart.swift` (Swift Charts); `flow.*` strings.
- Tests: points skip songs with no energy or tempo; the BPM range pads by 4, as the web does; one song and no songs.

**H. Ideas and Import pages (Sonnet xhigh). After wave 1.**
- Owns: `IdeasScreen.swift`, `ImportScreen.swift`; `ideas.*` and `importHome.*` strings.

**G. Smoke test and shots (Sonnet xhigh writes, Haiku runs). After D and E1 merge.**
- Owns: `UITests/SmokeTests.swift`, `UITests/EditingTests.swift`, `UITests/README.md`, `Tools/shots/routes/m1.txt`.
- Tests:
  - Launch, import, open a song, open a set (docs/spec/architecture.md).
  - Add a transition, rate it, delete it, undo.
  - Make a set, add two songs, remove one, undo.
  - Rate a transition in the iPad inspector beside the map while a preview plays; the app stays responsive.
  - iPhone: edit on a Song page pushed over the map, go back, the map is whole.
  - Audits and hit targets on every new screen.
- Identifiers, fixed now so G can write in parallel: `transition.editor`, `transition.flames`, `transition.delete`, `picker.search`, `picker.row.<songID>`, `sets.new`, `sets.row.<id>`, `set.add`, `set.row.<itemID>`, `set.flow`, `undo.banner`.

## 4. Parallel, serial, merge order

- **Wave 1, in parallel worktrees:** A, B, C, F. No shared files. Merge order: A, B, F, C.
- **Serial on main:** A2.
- **Wave 2, in parallel worktrees:** D, E1, E2, H. Merge order: H, E2, E1, D. Then G.
- **The one shared file** is `App/Resources/Localizable.xcstrings`. Each packet adds only keys with its own prefix, and the union merge driver lands them; an identical key from two sides is fine, a differing one stops the merge.
- **After each wave:** `swift test` in all four packages, three builds, `Tools/strings/check.py`, then `Tools/uitests/run.sh phone` and `ipad` (one at a time; they share the lock).

## 5. The store, exactly

**Schema: no v3.** `transition`, `setlist` (with `kind` and JSON `items`) and `idea` have had every column since v1. Nick's library on build 65 opens untouched. If Opus finds a real need, it's an add-only v3 with a test on a v2 fixture.

**API (`database.editor`)**
```swift
func addTransition(from: String, to: String, kind: TransitionKind = .transition,
                   filling: Transition? = nil, at: Date = Date()) throws -> (transition: Transition, existed: Bool)
func updateTransition(id: String, at: Date = Date(), _ change: (inout Transition) -> Void) throws -> Transition?
func deleteTransition(id: String, at: Date = Date()) throws -> UndoEntry?
func deleteSongs(ids: [String], at: Date = Date()) throws -> UndoEntry?
func createSetlist(name: String, kind: Setlist.Kind, songIDs: [String] = [], at: Date = Date()) throws -> Setlist
func updateSetlist(id: String, at: Date = Date(), _ change: (inout Setlist) -> Void) throws -> Setlist?
func addToSetlist(id: String, songIDs: [String], at index: Int? = nil, at: Date = Date()) throws
func moveInSetlist(id: String, from: Int, to: Int, at: Date = Date()) throws
func removeFromSetlist(id: String, itemID: String, at: Date = Date()) throws -> UndoEntry?
func deleteSetlist(id: String, at: Date = Date()) throws -> UndoEntry?
func deleteIdea(id: String, at: Date = Date()) throws
func undo(_ entry: UndoEntry, at: Date = Date()) throws -> Bool
```
Each call is one transaction. Writes are synchronous on the main actor tonight: single rows, on a 32-song library. Revisit with the djay importer.

**Undo, the web's rules on tombstones**
- Only destructive actions make an entry: delete transition, delete songs, remove from set, delete set. Edits don't, as on the web.
- A delete stamps `deletedAt` with one millisecond value for everything it removes. The entry keeps the IDs and that stamp.
- Restore clears `deletedAt` only where it still equals the stamp. A row revived or deleted again since is left alone; that's the web's `putBack` ("never over newer ones"), and it makes a second undo a no-op.
- A transition comes back only if both songs are live.
- Deleted songs come back with their transitions, and their slots return at `min(oldIndex, count)` in each set that still exists, skipping slots already there.
- A removed slot comes back if the set is live, the slot is absent and the song is live.
- A deleted set comes back with only the slots whose songs are live.
- `addTransition` on a live pair fills gaps only and only advances status. On a tombstoned pair it writes a fresh row under the same ID.
- Restores set `updatedAt` to now, so sync will carry them later.

**How the UI observes**
- Three `ValueObservation`s in `LibraryModel`: songs and transitions (builds the graph, bumps `revision`), sets, and ideas.
- Set and idea edits never re-run the graph or touch the map.
- Screens read the model; text fields keep a local draft while focused.

## 6. Risks and checks

**What could break M0's map**
- **Every transition edit bumps `revision`, and `MapScreen` then calls `setLibrary`, which reframes and sends a scroll request.** On iPad and Mac the editor sits beside a visible map. B's early return covers edits that don't change the graph; a rating does reorder cards and must go through the ledger as one request. G's inspector test is the check.
- **Four steps** means up to about 200 cards on iPad and Mac. Check the layout budget test and a hop on the busy `-StarhopDemoLinks` map.
- **The route refactor in C** touches `showOnMap` and the paths the off-screen ledger tests drive. All 12 phone `ShowOnMapTests` must pass unchanged.
- **Nobody edits `MapScrollRequests.swift`.** If a packet thinks it must, stop and ask the lead.

**What only a device or a person can check**
- **iPhone:** drag-to-reorder feel, the keyboard over the notes field, shake and three-finger undo, a far hop at 120Hz.
- **Mac:** everything interactive. Mac UI tests don't run. ⌘Z by menu, N, 1 to 5, and Space in the Library after the focus changes.
- **Mac shots:** if the screen is locked, the Mac gate is a build plus the in-app snapshot (no glass), and the status note says so.
- **Words:** every new string ships DRAFT until Nick approves the table.

## 7. Strings

All in `App/Resources/Localizable.xcstrings`, comment starting `DRAFT:`, state `needs_review`, no dashes; `Tools/strings/check.py` must pass. Words come from docs/design/m1-screens.md; where it's silent, from the web's labels in Nick's plain register.

| Prefix | Owner | Source |
|---|---|---|
| `section.sets`, `.ideas`, `.import`; `menu.transition`, `menu.set`; `command.*` | C | docs/spec/design.md |
| `undo.*` (action names, banner) | A2 | web toasts in `Inspector.tsx`, `SetsView.tsx` |
| `picker.*` | F | `web/src/panels/LinkPicker.tsx` |
| `transition.*` (technique names, status, cue labels, notes prompt, star, delete) | D | `TECHNIQUES`, `STATUS_LABEL` in `web/src/lib/model.ts`; `Inspector.tsx` |
| `sets.*`, `set.*` | E1 | `SetsView.tsx` |
| `flow.*` | E2 | `SetsView.tsx`, FlowChart legend |
| `ideas.*`, `importHome.*` | H | docs/design/m0-screens.md import copy |

About 75 new strings. Before the freeze, Haiku writes `docs/copy/m1-step1-copy.md`, one table of every DRAFT for Nick.

## 8. Release

After the freeze, Haiku runs `Tools/release` per its README: `asc.py check`, archive, upload, wait for processing, Internal group. Never `--all-users`. The status note (what only Nick can do first, the commit, exact counts, what only a device can check) is committed before the run starts.
