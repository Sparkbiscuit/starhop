# M0 copy pass

Drafted 2026-11-16 for Nick's approval. Every string the app shows, from `App/Resources/Localizable.xcstrings`. A writer drafted it against his writing style, the design spec's copy rules and Apple's style; Fable challenged every row; the writer settled each objection (none rejected). Nothing is edited until Nick says so.

**146 strings: 132 kept, 13 changed, 1 cut.**

**Approved by Nick, 2026-11-16:** "I approve all... although if we can reasonably identify Apple Music as the source then we shouldn't just remove it. Otherwise go for it." So:
- The 13 changes are in the catalog as worded here, and all 146 keys are listed in `Tools/strings/approved.txt`.
- Row 130 isn't cut. The app now records where a length came from (`Song.durationSource`, docs/spec/data-model.md), so Length says Apple Music only for a length recorded as Apple's, and From your backup for any other. It can tell: in a web backup, a length on a song with an Apple Music ID only ever came from Apple's catalog.
- With no length, VoiceOver says "Length unknown", a new string and still a DRAFT, as is the Library's filtered count, which came after this pass.
- Not done: the iPhone focus picker's "Opens Go to Song." hint (its own key, in the map's code).

## The changes

| # | Where | Now | Proposed | Why |
|---|---|---|---|---|
| 2 | Map and Library empty states, gold button; Map and Library toolbar button (icon only) and its tooltip | Open Backup | **Open Backup…** | It opens the file picker, so it takes an ellipsis, as Choose Another File… and the File menu item do; the toolbar shows only the icon. |
| 9 | Edit menu item (⌘F), Mac and iPad: focuses the Library search, or opens Go to Song on the map | Find | **Find…** | It waits for typing, so it takes an ellipsis, as Apple's own Find… item does. |
| 22 | Drop overlay panel, while a file is dragged over the window (iPad and Mac) | Drop to import | **Drop to open** | One verb: everything else says open (Open Backup…, Opening backup…, Backup opened, Or drop the file here.). Shorter too. |
| 33 | Import sheet footnote under the songs, transitions and ideas tiles: the file's songs already in the library (shown only above 0) | %lld already in your library. | **one: %lld song already in your library. / other: %lld songs already in your library.** | Under three tiles, a bare number doesn't say four of what. The count is always songs, and a plural variation is a catalog edit with the same argument. |
| 34 | Import sheet footnote: the file's songs that now have both BPM and key (shown only above 0) | %lld with BPM and key. | **one: %lld song with BPM and key. / other: %lld songs with BPM and key.** | Same as row 33: says what's counted. Always songs, so a plural variation and no new argument. |
| 35 | Import sheet footnote: transitions left out of the import | one: 1 transition skipped. Its songs weren't in the file. / other: %lld transitions skipped. Their songs weren't in the file. | **one: %lld transition skipped for a missing song. / other: %lld transitions skipped for missing songs.** | Question 3: the importer skips a transition when either of its songs isn't in the library after the import (Backup.swift:121), so this is true either way, and shorter; %lld in the one form, like the other plurals. |
| 80 | iPhone Map More menu item; iPad and Mac Map toolbar button (icon) and its tooltip and VoiceOver label | Fit | **Fit Map** | One command, one name: it's the View menu's Fit Map. A menu item and an icon-only button's label have the room, and Fit alone is thin aloud. |
| 81 | Go to Song search field placeholder (sheet on iPhone, popover on iPad and Mac) | Go to a song | **Title, artist, key or BPM** | It repeated the title Go to Song right above it. The search takes a key or a tempo too (MapText.search puts those songs first), so it gets the Library's prompt; the Mac field keeps Go to Song as its VoiceOver label. |
| 105 | VoiceOver hint on the player bar's song | Opens the song | **Opens the song.** | Apple's VoiceOver hint style ends a hint with a period, so it's spoken with the right inflection. |
| 107 | Song page Preview tile, disabled, when there's no preview; VoiceOver for a preview button with none | No preview | **No Preview** | It's a button's title, beside Show on Map and Apple Music, so title-style. |
| 108 | Player bar, one caption line in place of the artist, when a preview can't load offline | You're offline. Previews need a connection. | **You're offline.** | A one-line caption slot (NowPlayingBar.swift, lineLimit 1) where the second sentence likely gets cut on iPhone, and it explains, which the register keeps off the screen. The cut-off is my estimate (about 210pt), not seen on a device. |
| 122 | Song page section heading, with its count, over transitions into the song | Comes from | **Comes From** | A section heading, so title-style. From is the last word, which Apple capitalizes whatever its length. |
| 125 | Song page section heading, with its count, over transitions out of the song | Mixes into | **Mixes Into** | A section heading, so title-style. Into is the last word, which Apple capitalizes whatever its length. |
| 130 | Song stat strip, source line under Length (shown when the song has a length and an Apple Music ID) | Apple Music | **CUT** | Question 1: every length today arrives in a backup, so Length shows From your backup (row 131) instead, a one-line code change in StatStrip.swift. |

## Three questions

1. **The Song page credits Apple Music as the source of Length, but the spec's source list only names Estimate and From your backup. Which credit should Length get?**  
   Recommendation: Use "From your backup" and cut the Apple Music credit. That's a one-line code change so Length shows the existing string. The app doesn't look lengths up itself yet. Every length today arrives in a backup, just like a BPM or key whose source the backup doesn't record, and those already say From your backup. The web app did get its lengths from Apple's catalog, so the credit's very likely true today. But the app infers it from the song having an Apple Music ID, not from a recorded source. In M1, lengths also come from djay, CSV files and music files, and a song matched to Apple Music would then get the wrong credit. If you'd rather keep it, word it "From Apple Music" (it fits, since the slot allows two lines) and add it to the spec's list, knowing it's inferred. It can come back properly once the app looks lengths up in Apple Music itself.

2. **Go to Song is headed "Library" on a fresh launch, before there's anything Recent. Keep that heading?**  
   Recommendation: Keep "Library". It's true, it's the tab's own name, and the list keeps the same shape once Recent shows up above it. Hiding the heading while it's the only section would be a code change, not a copy change, and the string stays the same either way.

3. **"1 transition skipped. Its songs weren't in the file." is a new singular line. Approve it?**  
   Recommendation: Approve a singular, but reword it along with the plural: "1 transition skipped for a missing song." and "2 transitions skipped for missing songs." The importer skips a transition when either of its songs isn't in the library after the import. So "its songs" overstates it when only one is missing, and "weren't in the file" isn't quite the test. The new pair is true either way and shorter. The one form uses %lld like the catalog's other plurals, not a typed 1.

## Notes from the pass

- Rejected: none. Each objection holds on the merits. I took two of them with a difference, in the next two lines.
- Row 81: taken, but not as "Title or artist". Go to Song also takes a key or a tempo and puts those songs first (MapText.search, and GoToSong.swift's own header says so), so it gets the Library's prompt, "Title, artist, key or BPM".
- Row 130 and question 1: taken, though the credit isn't a guess. The web app only ever got lengths from Apple's catalog (iTunes Search and MusicKit), so it's very likely true today. The trouble is that the app infers it from the Apple Music ID, not a recorded source, and that breaks once djay, CSV and file lengths arrive in M1.
- Fourteen changes or cuts, 132 kept. Changed: rows 2, 9, 22, 33, 34, 35, 80, 81, 105, 107, 108, 122 and 125. Cut: row 130. Every proposal keeps its format specifiers. Rows 33 and 34 become plurals (one and other, %lld in both), and row 35 keeps one and other. None has a dash.
- Seven proposals are longer than now: row 2 (one ellipsis; the toolbar shows only the icon), row 9 (a menu item), rows 33 and 34 (a noun, in a footnote that wraps), row 80 (a menu item and an icon-only button's label), row 81 (a placeholder the Library's field already fits) and row 105 (VoiceOver only). Row 22 gets shorter. Nothing in a badge, table header, map card or tab gets longer.
- Term: backup, and open. The file is a backup and the verb is open everywhere now: Open Backup…, Opening backup…, Backup opened, a Starhop or Segue backup, Or drop the file here, and Drop to open. Import stays an internal word. If the drop later takes rekordbox XML or notes text (spec, Mac), its words can change then.
- Term: transitions, and Links. The app says transitions everywhere except the Library's Links column, its sort item and its VoiceOver count ("3 links, 2 in, 1 out"). I kept Links because Transitions won't fit the 44 to 72pt column, and the spoken count matches the header.
- Pairs that differ on purpose: Added (table header) vs Date Added (sort menu), for column width; Go to Song… (Go menu, with ellipsis) vs Go to Song (the sheet title and an icon-only toolbar button, which share one string). Fit and Fit Map are now one name (row 80).
- Ellipses go on controls that open a picker or wait for typing: Open Backup… (menu and now the button), Choose Another File…, Go to Song…, and now Find…. Opening Apple Music needs no more input, so no ellipsis there.
- Capitalization. Controls, menu items, tabs, titles and section headings take title style, so Mixes Into, Comes From and No Preview change. Title style capitalizes the last word whatever its length, which is why Into and From take capitals while Show on Map and Go to Song keep a short preposition lowercase inside. The spec's later section Could work next becomes Could Work Next. Empty-state titles and import-sheet headlines aren't on either list in the brief, so I kept them sentence-style with no closing period, as one group: No songs yet, Your library didn't open, Backup opened, That's not a Starhop backup, and now Drop to open. Your transitions, mapped. keeps its period, since it's the spec's tagline. The only system headline nearby is the search's No Results, which is never on screen with ours.
- Serial comma: the catalog has none ("Title, artist, key or BPM"), which matches Nick's docs. I kept it, though the Apple Style Guide uses one.
- Apostrophes are straight (') in the six strings that have one, as in Nick's docs. Apple's own interface text uses the curly one (’). It's a one-pass swap if he wants it; I didn't propose it.
- Same text under two keys: map.status.idea/heard/mashup and transition.status.idea/heard plus transition.kind.mashup; map.side.nothingBefore/After and song.section.emptyBefore/After. With this pass, action.openBackup and command.openBackup, map.fit and command.fitMap, and map.goTo.prompt and library.search.prompt also become the same. The copy agrees, so merging them is a code tidy-up for later, not a copy change.
- Needs code, not just copy. First, row 130's cut: StatStrip.swift:101 should show From your backup for any song with a length. Second, with no length VoiceOver says just "Length" (StatStrip.swift:103), where its neighbours say BPM unknown, Key unknown and Energy unknown; "Length unknown" needs a new string. Third, iPhone's focus picker uses the title Go to Song as its VoiceOver hint; Apple's hint style would be "Opens Go to Song.", which needs its own key. Rows 33 and 34 should need no code, since the plural keeps the same single count, but nothing was built to check.
- Skipped transitions also include a song mixed into itself (from and to the same song). "For a missing song" doesn't cover that rare data error, and neither did the current line.
- Couldn't tell from the code. First, whether the Sort menu shows Sort and Order as visible group headings on the Mac (both are one word either way). Second, the exact width of the iPhone player bar's subtitle line. It's one line of .caption beside the art, play/pause and the Apple Music button, about 210pt by my estimate, so row 108's cut is an estimate, not checked on a device.
- Once Nick approves, update the matching drafts in docs/design/m0-screens.md (the States table: Open Backup…, No Preview, You're offline., Stat sources) and docs/spec/design.md (Mixes Into, Comes From, Could Work Next). A few DRAFT comments name the Mixes into and Comes from sections, and the doc comments in StatStrip.swift and DropOverlay.swift quote the old words.

## Every string

| # | Key | Where | Now | Proposed |
|---|---|---|---|---|
| 1 | `action.done` | Import sheet, Done button (closes the sheet; the only button when nothing's new) | Done | same |
| 2 | `action.openBackup` | Map and Library empty states, gold button; Map and Library toolbar button (icon only) and its tooltip | Open Backup | **Open Backup…** |
| 3 | `action.tryAgain` | Library failed state, button; VoiceOver for a preview button after a failed load | Try Again | same |
| 4 | `app.name` | iPad sidebar, navigation title | Starhop | same |
| 5 | `bpm.spoken` | VoiceOver, a tempo ("112 BPM") | %@ BPM | same |
| 6 | `bpm.unit` | Unit beside or under a tempo: Library rows, map cards, Song stat strip caption | BPM | same |
| 7 | `bpm.unknown` | VoiceOver, a missing tempo (it shows ?) | BPM unknown | same |
| 8 | `command.back` | Go menu item (⌘[); Map toolbar back button, its VoiceOver label and tooltip | Back | same |
| 9 | `command.find` | Edit menu item (⌘F), Mac and iPad: focuses the Library search, or opens Go to Song on the map | Find | **Find…** |
| 10 | `command.fitMap` | View menu item (⌘0) | Fit Map | same |
| 11 | `command.forward` | Go menu item (⌘]); iPad and Mac Map toolbar button and tooltip | Forward | same |
| 12 | `command.goToSong` | Go menu item (⌘K) | Go to Song… | same |
| 13 | `command.hideInspector` | View menu item (⌥⌘I), toolbar button and tooltip while the inspector is open | Hide Inspector | same |
| 14 | `command.openBackup` | File menu item (⌘O), Mac and iPad | Open Backup… | same |
| 15 | `command.openInAppleMusic` | Song menu item; Library row and map card context menus; VoiceOver label and tooltip for the Apple Music buttons (Song page tile, player bar) | Open in Apple Music | same |
| 16 | `command.pausePreview` | Song menu item (Space) while playing; row and card context menus; VoiceOver for pause buttons; map card tooltip | Pause Preview | same |
| 17 | `command.playPreview` | Song menu item (Space); row and card context menus; VoiceOver for play buttons; map card tooltip | Play Preview | same |
| 18 | `command.showInspector` | View menu item (⌥⌘I), toolbar button and tooltip, iPad and Mac | Show Inspector | same |
| 19 | `command.showOnMap` | Song menu item (⌘L); Library row context menu, swipe action and VoiceOver action; Song page action tile | Show on Map | same |
| 20 | `command.zoomIn` | View menu item (⌘+) | Zoom In | same |
| 21 | `command.zoomOut` | View menu item (⌘−) | Zoom Out | same |
| 22 | `drop.title` | Drop overlay panel, while a file is dragged over the window (iPad and Mac) | Drop to import | **Drop to open** |
| 23 | `empty.dropHint` | Map and Library empty states, extra line on iPad and Mac | Or drop the file here. | same |
| 24 | `energy.spoken` | VoiceOver, the energy meter | Energy %lld of 10 | same |
| 25 | `energy.unknown` | VoiceOver, an energy meter with no value | Energy unknown | same |
| 26 | `import.chooseAnother` | Import sheet after a failure, gold button (opens the file picker) | Choose Another File… | same |
| 27 | `import.done.title` | Import sheet headline after an import, over the file name | Backup opened | same |
| 28 | `import.error.newer.message` | Import sheet, line under the newer-version headline | Update Starhop, then try again. | same |
| 29 | `import.error.newer.title` | Import sheet headline, backup from a newer Starhop | This backup's from a newer Starhop | same |
| 30 | `import.error.notBackup.message` | Import sheet, line under That's not a Starhop backup | Starhop opens .starhop.json and .segue.json files. | same |
| 31 | `import.error.notBackup.title` | Import sheet headline, the file isn't a Starhop or Segue library | That's not a Starhop backup | same |
| 32 | `import.error.unreadable.title` | Import sheet headline, the file couldn't be read or imported (no line under it) | Couldn't open that file | same |
| 33 | `import.fact.alreadyHere` | Import sheet footnote under the songs, transitions and ideas tiles: the file's songs already in the library (shown only above 0) | %lld already in your library. | **one: %lld song already in your library. / other: %lld songs already in your library.** |
| 34 | `import.fact.bpmKey` | Import sheet footnote: the file's songs that now have both BPM and key (shown only above 0) | %lld with BPM and key. | **one: %lld song with BPM and key. / other: %lld songs with BPM and key.** |
| 35 | `import.fact.skipped` | Import sheet footnote: transitions left out of the import | one: 1 transition skipped. Its songs weren't in the file. / other: %lld transitions skipped. Their songs weren't in the file. | **one: %lld transition skipped for a missing song. / other: %lld transitions skipped for missing songs.** |
| 36 | `import.nothingNew.message` | Import sheet line when the file adds nothing new | Nothing new in this backup. | same |
| 37 | `import.nothingNew.title` | Import sheet headline when the file adds nothing new | Already in your library | same |
| 38 | `import.reading` | Import sheet while the backup is read, after 300ms | Opening backup… | same |
| 39 | `import.showMap` | Import sheet, gold button | Show Map | same |
| 40 | `import.tile.ideas` | Import sheet tile, under the ideas count (%#@count@ substitution) | one: idea / other: ideas | same |
| 41 | `import.tile.songs` | Import sheet tile, under the songs count (%#@count@ substitution) | one: song / other: songs | same |
| 42 | `import.tile.transitions` | Import sheet tile, under the transitions count (%#@count@ substitution) | one: transition / other: transitions | same |
| 43 | `key.name.major` | A major key in words: stat strip caption and VoiceOver ("D major") | %@ major | same |
| 44 | `key.name.minor` | A minor key in words: stat strip caption and VoiceOver ("A minor") | %@ minor | same |
| 45 | `key.note.flat` | A note with a flat, in words for VoiceOver ("B flat") | %@ flat | same |
| 46 | `key.note.sharp` | A note with a sharp, in words for VoiceOver ("F sharp") | %@ sharp | same |
| 47 | `key.spoken` | VoiceOver for a key badge ("10B, D major") | %1$@, %2$@ | same |
| 48 | `key.unknown` | VoiceOver for a key badge with no key (it shows ?) | Key unknown | same |
| 49 | `library.column.added` | iPad and Mac Library table, column header | Added | same |
| 50 | `library.count` | Library navigation subtitle | one: %lld song / other: %lld songs | same |
| 51 | `library.empty.message` | Library empty state, line under the title | Open a Starhop or Segue backup to bring yours in. | same |
| 52 | `library.empty.title` | Library empty state, title | No songs yet | same |
| 53 | `library.failed.title` | Library failed state, title (the database didn't open), over Try Again | Your library didn't open | same |
| 54 | `library.links.detail` | Library table Links cell: tooltip and VoiceOver value | %1$lld in, %2$lld out | same |
| 55 | `library.links.spoken` | VoiceOver label, Library table Links cell | one: %lld link / other: %lld links | same |
| 56 | `library.order.aToZ` | Sort menu item, order for Title and Artist | A to Z | same |
| 57 | `library.order.fastestFirst` | Sort menu item, order for BPM | Fastest First | same |
| 58 | `library.order.fewestFirst` | Sort menu item, order for Links | Fewest First | same |
| 59 | `library.order.highestFirst` | Sort menu item, order for Energy | Highest First | same |
| 60 | `library.order.keyDown` | Sort menu item, order for Key (backwards round the Camelot wheel) | 12B to 1A | same |
| 61 | `library.order.keyUp` | Sort menu item, order for Key (round the Camelot wheel) | 1A to 12B | same |
| 62 | `library.order.lowestFirst` | Sort menu item, order for Energy | Lowest First | same |
| 63 | `library.order.mostFirst` | Sort menu item, order for Links | Most First | same |
| 64 | `library.order.newestFirst` | Sort menu item, order for Date Added | Newest First | same |
| 65 | `library.order.oldestFirst` | Sort menu item, order for Date Added | Oldest First | same |
| 66 | `library.order.slowestFirst` | Sort menu item, order for BPM | Slowest First | same |
| 67 | `library.order.zToA` | Sort menu item, order for Title and Artist | Z to A | same |
| 68 | `library.search.prompt` | Library search field placeholder | Title, artist, key or BPM | same |
| 69 | `library.sort` | Library toolbar Sort menu: button label (icon), tooltip, and the name of its first group | Sort | same |
| 70 | `library.sort.artist` | Sort menu item | Artist | same |
| 71 | `library.sort.bpm` | Sort menu item; Library table column header | BPM | same |
| 72 | `library.sort.dateAdded` | Sort menu item | Date Added | same |
| 73 | `library.sort.energy` | Sort menu item (while it's the order in use); Library table column header | Energy | same |
| 74 | `library.sort.key` | Sort menu item; Library table column header | Key | same |
| 75 | `library.sort.links` | Sort menu item; Library table column header (a song's transitions, in and out) | Links | same |
| 76 | `library.sort.order` | Sort menu, name of the order group (VoiceOver) | Order | same |
| 77 | `library.sort.title` | Sort menu item; Library table's first column header | Title | same |
| 78 | `map.empty.message` | Map empty state, line under the title | Open a Starhop or Segue backup to start. | same |
| 79 | `map.empty.title` | Map empty state, under the Starhop mark | Your transitions, mapped. | same |
| 80 | `map.fit` | iPhone Map More menu item; iPad and Mac Map toolbar button (icon) and its tooltip and VoiceOver label | Fit | **Fit Map** |
| 81 | `map.goTo.prompt` | Go to Song search field placeholder (sheet on iPhone, popover on iPad and Mac) | Go to a song | **Title, artist, key or BPM** |
| 82 | `map.goTo.recent` | Go to Song, section heading over songs this window had in focus lately | Recent | same |
| 83 | `map.goTo.title` | Go to Song sheet title; iPad and Mac Map toolbar button (icon) and tooltip; VoiceOver hint on iPhone's focus picker | Go to Song | same |
| 84 | `map.menu.more` | iPhone Map toolbar, the ellipsis menu's VoiceOver label | More | same |
| 85 | `map.more.count` | Map, capsule standing in for cards past the limit ("3 more") | one: %lld more / other: %lld more | same |
| 86 | `map.playing` | VoiceOver on a map card whose preview is playing | Playing | same |
| 87 | `map.show` | Map's Show picker: submenu in iPhone's More menu; VoiceOver label and tooltip on iPad and Mac | Show | same |
| 88 | `map.show.after` | Show picker item: only where the focus song goes next | After | same |
| 89 | `map.show.before` | Show picker item: only what leads into the focus song | Before | same |
| 90 | `map.show.both` | Show picker item, and the iPad toolbar menu's visible label | Before and After | same |
| 91 | `map.showSong` | Map card context menu item and VoiceOver action; opens the song's page or inspector | Show Song | same |
| 92 | `map.side.nothingAfter` | Map, empty side after the focus song (one line on wide screens) | Nothing after this yet | same |
| 93 | `map.side.nothingBefore` | Map, empty side before the focus song (one line on wide screens) | Nothing before this yet | same |
| 94 | `map.side.nothingSaved` | Map, both sides of the focus card when the library has no transitions | Nothing saved yet | same |
| 95 | `map.spoken.after` | VoiceOver on a map card after another song ("After Wasted") | After %@ | same |
| 96 | `map.spoken.around` | VoiceOver label for the whole map ("Map around Wasted") | Map around %@ | same |
| 97 | `map.spoken.before` | VoiceOver on a map card leading into another song ("Before Ritual") | Before %@ | same |
| 98 | `map.status.heard` | VoiceOver on a map card: its transition was heard | Heard | same |
| 99 | `map.status.idea` | VoiceOver on a map card: its transition is an idea | Idea | same |
| 100 | `map.status.mashup` | VoiceOver on a map card joined by a mashup | Mashup | same |
| 101 | `map.status.played` | VoiceOver on a map card: its transition was played in a set | Played | same |
| 102 | `map.status.tested` | VoiceOver on a map card: its transition was tried | Tested | same |
| 103 | `menu.go` | Menu bar menu (Back, Forward, Go to Song…) | Go | same |
| 104 | `menu.song` | Menu bar menu (preview, Show on Map, Open in Apple Music) | Song | same |
| 105 | `player.openSongHint` | VoiceOver hint on the player bar's song | Opens the song | **Opens the song.** |
| 106 | `preview.failed` | Player bar, one line in place of the artist, after a preview fails to load | Preview didn't load. | same |
| 107 | `preview.none` | Song page Preview tile, disabled, when there's no preview; VoiceOver for a preview button with none | No preview | **No Preview** |
| 108 | `preview.offline` | Player bar, one caption line in place of the artist, when a preview can't load offline | You're offline. Previews need a connection. | **You're offline.** |
| 109 | `preview.pause` | Song page gold Preview tile while the preview plays | Pause | same |
| 110 | `preview.play` | Song page gold Preview tile (plays the 30-second preview) | Preview | same |
| 111 | `rating.spoken` | VoiceOver for a transition's flames | Rated %lld of 5 | same |
| 112 | `relation.clash` | Relation chip on transition rows; also spoken | Clash | same |
| 113 | `relation.diagonal` | Relation chip; also spoken | Diagonal | same |
| 114 | `relation.relative` | Relation chip; also spoken | Relative | same |
| 115 | `relation.sameKey` | Relation chip; also spoken | Same key | same |
| 116 | `relation.spoken.down` | VoiceOver for a key chip like −1, −2, −7 | down %lld on the wheel | same |
| 117 | `relation.spoken.up` | VoiceOver for a key chip like +1, +2, +7 | up %lld on the wheel | same |
| 118 | `section.library` | iPhone tab, sidebar row, View menu item (⌘2), Library title, and Go to Song's heading over every song | Library | same |
| 119 | `section.map` | iPhone tab and Map title, sidebar row, View menu item (⌘1) | Map | same |
| 120 | `song.action.appleMusic` | Song page action tile (VoiceOver says Open in Apple Music) | Apple Music | same |
| 121 | `song.header.albumYear` | Song header line under the artist: album, then year (non-breaking spaces round the dot) | %1$@ · %2$@ | same |
| 122 | `song.section.comesFrom` | Song page section heading, with its count, over transitions into the song | Comes from | **Comes From** |
| 123 | `song.section.emptyAfter` | Song page, Mixes Into section with no transitions | Nothing after this yet | same |
| 124 | `song.section.emptyBefore` | Song page, Comes From section with no transitions | Nothing before this yet | same |
| 125 | `song.section.mixesInto` | Song page section heading, with its count, over transitions out of the song | Mixes into | **Mixes Into** |
| 126 | `song.section.notes` | Song page section heading over the song's notes, when there are some | Notes | same |
| 127 | `stat.energy` | Song stat strip caption under the energy number and meter | Energy | same |
| 128 | `stat.key` | Song stat strip caption under the key badge when the key isn't known | Key | same |
| 129 | `stat.length` | Song stat strip caption under the length; VoiceOver when there's no length | Length | same |
| 130 | `stat.source.appleMusic` | Song stat strip, source line under Length (shown when the song has a length and an Apple Music ID) | Apple Music | **CUT** |
| 131 | `stat.source.backup` | Song stat strip source: the value came in a web backup (and under Length, if row 130's cut is approved) | From your backup | same |
| 132 | `stat.source.community` | Song stat strip source: the shared knowledge base | From other DJs | same |
| 133 | `stat.source.djApp` | Song stat strip source: djay, rekordbox, Serato, Traktor, Engine DJ or Mixed In Key | From your DJ app | same |
| 134 | `stat.source.estimate` | Song stat strip source: estimated from the Apple preview | Estimate | same |
| 135 | `stat.source.files` | Song stat strip source: the user's music files or the Music app | From your files | same |
| 136 | `stat.source.lookup` | Song stat strip source: an online tempo database | Looked up | same |
| 137 | `stat.source.you` | Song stat strip source: the user set the value | Set by you | same |
| 138 | `stat.spoken.length` | VoiceOver for the song's length ("Length 3 minutes, 42 seconds") | Length %@ | same |
| 139 | `tempo.spoken.double` | VoiceOver after the tempo change, for ×2 | double time | same |
| 140 | `tempo.spoken.down` | VoiceOver for a tempo chip like −1.2% | down %@ percent | same |
| 141 | `tempo.spoken.half` | VoiceOver after the tempo change, for ½ | half time | same |
| 142 | `tempo.spoken.level` | VoiceOver for a tempo chip like ±0.0% | same tempo | same |
| 143 | `tempo.spoken.up` | VoiceOver for a tempo chip like +2.7% | up %@ percent | same |
| 144 | `transition.kind.mashup` | VoiceOver for the merge arrows on a Song page transition row | Mashup | same |
| 145 | `transition.status.heard` | VoiceOver for the ear on a Song page transition row | Heard | same |
| 146 | `transition.status.idea` | Song page transition row, word beside the lightbulb, and its VoiceOver | Idea | same |
