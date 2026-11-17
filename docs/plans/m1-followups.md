# M1 follow-ups after build 143

From Fable's look before the cut (2026-11-17, GO), the art director's gates and the final UI run. Ranked.

## Fix next

1. **The three failing UI tests** (docs/status.md, build 143): the set page's and the Network's accessibility audits (hide the decorative key rails from VoiceOver, 44pt hit regions, text that scales, star label contrast on iPhone), and `EditingTests/testTypingInNotesTypesSpacesAndDigits` on iPhone.
2. **Shake to undo on iPhone** may not reach the app's undo manager (iPad's ⌘Z didn't until StarhopCommands sent it directly). Check on a device; if it fails, give the window a first responder that vends the app's undo manager.
3. **Delete, re-add, undo, undo loses the old transition** (`Packages/StarhopStore/Sources/StarhopStore/EditStep.swift`, `saveTransition`): re-adding a tombstoned pair writes a fresh row, so the first undo deletes the new row and the second restores nothing. When the existing row is tombstoned, the add's undo should restore the prior row's fields.
4. **Undoing a notes step while the notes field has focus is redone on blur** (`App/Features/Transition/TransitionNotes.swift`): `text` isn't refreshed while focused, so `commit` writes the old text back. Skip the commit when nothing was typed since focus.
5. **`isEditingText` has no owner** outside the transition editor: if the Library search has focus when a picker or Go to Song opens, the search's blur can clear it after the sheet set it, so Space and 0 to 5 reach the menus while typing (a digit could rate the transition in the inspector). Use a counter or per-owner tokens.
6. **Mac: the tree may not get the keyboard back after Network** (`MapCanvas` sets focus only in `onAppear`).
7. **`MapModel.liveOffset` is observed and written every scroll frame**; nothing reads it in a body. Mark it `@ObservationIgnored`, as `NetworkModel` does.
8. **Adding a transition on a fitted map re-fits with no animation** (`MapModel.reframe`), so the map jumps.
9. **The Mac's pushed-page inspector** (`RegularRoot.PushedPageInspector`) was applied unseen; if the Mac shows two inspectors on a set page, take it off the Mac.

## From the Mac check (2026-11-17 morning, Debug build of 143's code on a scratch library)

Passed: the set page's inspector on the Mac (one, not two); typing n, 3 and space in the notes and the picker search; 3 rates the transition; ⌘Z and ⇧⌘Z; Space plays and pauses once from the Library table; N opens Add Next; ⌥⌘2 shows the Network; Return on a star lands in the tree, with the whole tree crisp at Fit; Import from djay end to end (252 new songs, 25 matched, 277 with BPM and key). Fixed this morning: the tree's arrow keys after Network, and an empty inspector column beside Import and Ideas.

Still open:
1. **One ⌘Z undid the rating and the note together** (the note's commit on leaving the field landed in the same undo group as the next rating). Each should be its own step.
2. **The status control is the Mac's blue accent** in the transition editor (Idea, Heard, Tested, Played), not the app's colours. For the art director.
3. **Songs that came only from djay** have no artwork, no preview and no energy ("?") until Apple Music (M1 step 2) resolves them; the Library's default sort puts all 252 above Nick's own. Worth a look before Nick imports into his real library at scale.
4. **djay's keys against the preview estimates:** 21 of 28 shared songs match exactly, 4 differ only between relative major and minor (Wayside 6A to 6B), 3 differ more. djay reads the whole song, so it's probably the better key; the provisional table looks right.
5. **The djay import sheet** shows "0 transitions" and "0 ideas" tiles, since suggestions wait for their review screen.

## Build next (M1)

1. The export screens: the set page's share menu (set sheet, CSV, M3U8, rekordbox XML) and File > Export Backup, from `StarhopCore/Exports` and `App/Model/ExportFiles.swift`. The art director writes the look first. rekordbox's XML hasn't been opened in rekordbox.
2. djay: the suggested-transitions review screen (Nick's history gave 267 suggestions; none are saved without review), the key table's calibration with Nick (`Tools/djay/key-check.py`), the remote kill switch, and the Settings non-affiliation line.
3. The art gaps (docs/design/art-gaps.md): tappable map lines and the focus card's Add buttons first (both deferred from tonight for risk next to the freeze fix).
4. Apple Music (M1 step 2), which needs Nick's devices.
