# M3 copy pass

M3 step 3: one sweep of every user-facing string for consistency in Nick's style, 2026-11-28. Per the sprint (docs/plans/sprint-2026-11-28.md) the art director decides and edits; Nick doesn't approve. Read against `App/Resources/Localizable.xcstrings` at main ed39a0d (704 keys), before onboarding's and the plans screen's strings landed. Those were written in this pass's terms (onboarding.md, plans-screen.md).

**704 strings: 690 kept, 14 changed, 2 new (Mac "Click" versions).** No em or en dashes anywhere; that held already.

It's applied on a branch from main once A2 (onboarding and the plans screen) and B (the Duo and the touch Mac) have merged, so the catalog takes one change at a time.

## The rules this pass holds

These were already mostly true; the changes below are where they weren't.
- **One word per thing.** The feature is Find a Path, so the thing it finds is a path, in Booth too (Booth said "route"). The place is the Star Map, never "the map" on a button. The DJ's software is "your DJ app" (one footer said "DJ software").
- **Ellipsis only when more input follows.** Every Add and Import item that opens a picker or a sheet ends in "…".
- **Sentence case for sentences, title case for names and buttons.** An alert title that's a sentence ("Couldn't load your playlists") is sentence case; a button or a noun-phrase title ("Different iCloud Account") is title case.
- **The Mac says Click.** Any line that tells the DJ to tap has a Mac version that says click (as `stat.nothingToRead.click` and `inspector.*.click` already do).
- **US spelling.** The listing is US English first: color, not colour.
- **No serial comma** in plain lists ("Songs, BPM and key"), as almost every string already has it; a list of whole actions keeps its "or".

## The changes

| # | Key | Where | Now | New | Why |
|---|---|---|---|---|---|
| 1 | `add.fromDjay` | The empty state's djay row (Mac) | Import from djay | **Import from djay…** | It opens a review, as the File menu's Import from djay… says; every other row there has its ellipsis. |
| 2 | `map.empty.message` | The Star Map's empty state | Jot a transition, bring in songs from Apple Music, or paste your notes. | **Jot a transition, add songs from Apple Music, or paste your notes.** | The Library's empty state says "add songs"; the two said the same thing two ways. |
| 3 | `import.showMap` | The import sheet's gold button | Show Map | **Show in Star Map** | The command's name everywhere else (Song ▸ Show in Star Map, the Paste Notes button). |
| 4 | `mixcheck.trick.keyShift` | Could Work's trick line | Needs a trick: key shift | **Needs a trick: a key shift** | "Needs a trick: a cut" has its article; the three now read alike. |
| 5 | `mixcheck.trick.pitch` | Could Work's trick line | Needs a trick: pitch | **Needs a trick: ride the pitch** | "Pitch" alone is unclear. Booth's own line already reads "Needs a trick: ride the pitch" (the Duo shots), so the set page and the Song page now say the same. |
| 6 | `playlistExport.failed.title` | The alert when Apple Music won't take a playlist | Couldn't Save to Apple Music | **Couldn't save to Apple Music** | A sentence, so sentence case, as "Couldn't load your playlists" is. |
| 7 | `route.none` | Find a Path, no path found | No path between these yet. Try more songs between, or add a few songs. | **No path between these yet. Allow more songs between, or jot a transition that joins them.** | "Add a few songs" didn't say what would help. A path needs a transition, and Songs Between is a setting to allow more. |
| 8 | `booth.route` | Booth's path line | Route to %1$@ · %2$@ | **Path to %1$@ · %2$@** | One word: Find a Path finds paths. |
| 9 | `booth.route.finding` | Booth, while it looks | Route to %@ | **Path to %@** | As row 8. |
| 10 | `booth.route.clear` | Booth's button to stop following it | Stop Routing | **Clear Path** | The same action is Clear Path in Find a Path. |
| 11 | `booth.route.mark` | Booth's tag on an option that's on the path | On the route | **On the path** | As row 8. |
| 12 | `settings.tempoRange.footer` | Tempo Range's footer | …BPM from your DJ software and your own edits stay as they are. | **…BPM from your DJ app and your own edits stay as they are.** | The BPM tile's source says "From your DJ app". |
| 13 | `tip.stars.message` | The Star Map's first tip | …Colour is the song's key. Tap a star to see where it leads. | **…Color is the song's key. Tap a star to see where it leads.** | US spelling; the only British one in the app. |
| 14 | `undo.addSongs` | Edit ▸ Undo after adding songs | Add Song | **Add Songs** | The action can add several; "Undo Add Songs" covers one too, as Apple's own undo names do. |

## New

| Key | Text | Where |
|---|---|---|
| `tip.stars.message.click` | Lines are transitions: solid once you've tried them, dashed if not yet. Color is the song's key. Click a star to see where it leads. | The Mac's first Star Map tip (`StarMapTip`, `#if os(macOS)`). |
| `file.noTempo.click` | No steady beat in this file, so there's no BPM. Click BPM to set one. | The Mac's no-beat line for a file (`FileStateViews`, `.noTempo`). Reported for later on 2026-11-25; it goes in now. |

## Applied, 2026-11-28 evening

Applied on main at 1ce9119 (786 keys, after onboarding, the plans screen and the Duo and touch Mac landed). The 14 changes above, the Mac's `tip.stars.message.click` (`StarMapTip`, `#if os(macOS)`; `file.noTempo.click` had already gone in), and these from the strings that landed since:

| Key | Now | New | Why |
|---|---|---|---|
| `about.ack.grdb` | …MIT licence. | **…MIT License.** | US spelling; the license's own name. |
| `about.ack.keyModel.body` | …Creative Commons licences… | **…Creative Commons licenses…** | US spelling. |
| `about.ack.licences` | Licences | **Licenses** | US spelling. |
| `about.acknowledgements` | Acknowledgements | **Acknowledgments** | US spelling. |
| `about.panel.settings` | Acknowledgements are in Settings. | **Acknowledgments are in Settings.** | As above. |
| `onboarding.tip.jot.message` | …the line appears on the map. | **…the line appears on the Star Map.** | The place is the Star Map. |
| `onboarding.sky.path` | A gold path of four mixes… | **A path of four mixes…** | The path draws in key colours, not gold (the store shot gate). |

The new onboarding and plans strings otherwise read right and stay. Two UI tests that waited for the import sheet's "Show Map" now wait for "Show in Star Map".

## Kept, on purpose

- **"Check this one"** (`pasteNotes.row.check`): its words are fine; the problem is that it flags nearly everything. That's matching (next sprint's item 3, desk/2026-11-24-first-use-walk.md).
- **Real song titles in hints** (`jot.hint`, `pasteNotes.example`: Ritual, Saving Up, Wasted…): a title isn't anyone's property, and real ones tell a DJ what to type faster than made-up ones. The store shots never show them (the demo library's text is typed in).
- **Booth's "Could Work"** (`booth.label.couldWork`) beside the Song page's **Try Next**: different jobs. Try Next suggests what to jot; at the decks, Could Work labels the predicted options under Proven, as booth.md names them.
- **"Back to Here"** (`booth.backHere`): odd out of context, clear where it sits: a button on each earlier song in the End sheet's list of the night, which takes Now back to that song.
- **`booth.mix.*` beside `mixcheck.*`:** the same words, kept as separate keys because Booth's are shorter forms in places; they agree.
- **"Gflat"** in the Paste Notes example: it shows what the parser accepts.
