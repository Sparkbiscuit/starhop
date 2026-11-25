# The analyzer's states (reading whole music files)

**Ruling: one line per place, and nothing new to learn.**
- **A song** says its state in the line under the Song page's numbers. That's where "Reading BPM and key…", "All estimates from the preview" and "Read from the whole file" already live.
- **The library** says its state in the Library's subtitle and ring, and in the Star Map's key line, as previews do today.
- **Failures:**
  - A failure gets plain words and, only where an action can change the outcome, one `goldText` link.
  - A finished run that left files unread leaves one notice at the top of the Library. It's never a toast or an alert, and there's no per-song marker in the rows.
- **Nothing moves:** no spinner and no per-song progress. A file takes a second or two.

For docs/plans/analyzer.md, section 3.6 (states 1 to 16) and step 9. The bookmarks agent exposes each state in the model with a Debug launch flag. The lead builds this. Sources:
- `StatStrip.swift`: the line under the strip;
- `LibraryWork.swift`: the subtitle and the ring;
- `KeyFinding.swift`: the Star Map's line;
- docs/design/art-bar.md: rule 13, no toasts.

## The glyph style in the spec: not yet

docs/spec/bpm-key.md asks for solid, outlined and dotted glyphs by source. No badge in the app draws that today, and starting it with whole files alone would make one source look special.
- The source **words** carry it: "Whole file" under a tile, and "Read from the whole file" under the strip.
- The glyph rule comes as one pass over every source, later. Until then, nothing is drawn per source.

## On a song: the line under the stat strip

One line, `.caption`, `ink2`, 4pt in from the strip's edge, as now. It swaps in place with a crossfade (`Motion.standard`, none with Reduce Motion), so the strip never moves. Where there's an action, it follows the words as a `goldText` link on the same line, wrapping under them when it doesn't fit (as Listen's Try Again does).

Only one line shows at a time. If more than one state applies, the first in this table wins.

| # | State | When it shows | The line | Action |
|---|---|---|---|---|
| 10 | File not found | always, while the file is missing | "Starhop can't find this song's file. It may have moved, or its drive isn't connected." | **Locate File…** |
| 7 | Damaged or not audio | always | "Starhop couldn't read this file. It may be damaged." | **Read Again** |
| 6 | Copy-protected | always | "This file is copy-protected, so Starhop can't read it. Nothing is wrong with the file." | none |
| 8 | Too long | always | "This file is over 15 minutes. Starhop reads songs, not mixes." | none |
| 9 | No tempo found | always, for the BPM | "No steady beat in this file, so there's no BPM. Tap BPM to set one." | none (the tile is the action) |
| 11 | Still in iCloud | only while a value is missing | "Waiting for this file to download from iCloud." | none |
| 1 | Waiting, paused | only while a value is missing | "Paused in Low Power Mode" or "Paused while the device cools" | none |
| 1, 2 | Waiting or reading | only while a value is missing | "Reading BPM and key…" (as now) | none |
| 9p | No tempo in the preview | while there's no BPM and the preview was read for one (`Song.previewReadWithoutTempo`; about 2% of previews); a file being read for the values comes first | "No steady beat in the preview, so there's no BPM." | **Tap Tempo…** |
| 13 | Nothing to read from | while there's no BPM or key, no preview, no music file, and nothing on the way (a song from notes Apple Music didn't have) | "No preview or music file to read BPM and key from. Tap Key or BPM to set them." (the Mac's says Click) | none (the tiles are the action) |
| 3 | Read from the whole file | all three values are from the file | "Read from the whole file" (as now) | none |
| 4 | Read, a better source shows | never | nothing: the tile shows the winning source, as the ladder already does | none |
| 5 | Read again after an update | never | nothing: no badge, no line, no motion. The value just is the new one | none |
| 12 | File on another device | never | nothing. The value came by sync, with its source | none |

**What the tiles show meanwhile:**
- **6, 7, 8 and 10:** the tiles show whatever the ladder has: an estimate from the preview, or the DJ app's values. They don't say the file failed. The line does that, once.
- **9:** the BPM tile is empty in the strip's usual empty style. It never shows a "?".
- **4 and 5:** the source words under each tile come from `StatSource`, unchanged.

**Why some states show only while a value is missing:** a song that already has its key and BPM gains nothing from being told its file is queued or in iCloud. The re-read is quiet, as preview re-reads are.

**Why 6 and 8 say so even when the preview filled the values:** otherwise "Estimate" under a song he owns as a file looks like a bug. One line explains it for good.

### The actions

**Read Again** (state 7). The song goes to the front of the file queue.
- The line turns to "Reading BPM and key…" if a value is missing. Otherwise it goes away and comes back only if the read fails again.
- It's tried once per tap. A second failure shows the same line again: no counter and no alert.

**Locate File…** (state 10). It opens the system's file picker for audio files, at the folder it was last in where the platform allows.
- **On a pick:** the new bookmark is saved, and the song is read from that file at once (it goes to the front of the queue), as Read Again does.
- **Cancel** leaves everything as it was.
- **A file that doesn't fingerprint as the old one is accepted.** He chose it, and the person is the judge, as with Listen's matches. Its values replace the old file's at the same tier.
- **On the Mac,** the picker is a sheet on the window, and the link's words end in "…" because it opens a dialog.

Both actions also appear in the song's context menu, and on the Mac in the Song menu, under the existing items, but only while that state applies: "Read File Again" and "Locate File…". In a menu, "Read Again" alone wouldn't say what's read.

## For the whole library

### The Library's subtitle and ring (states 13 to 15)

Built and right:
- "32 songs · reading files, 3 of 12" (13);
- "· files paused in Low Power Mode" (14);
- "· files paused while the device cools" (15).

The order stays finding, then files, then previews. The ring fills for files as it does for previews, and holds still while paused.

### The Star Map's key line

`KeyFinding.Line` gains the files stage, so the sky and the Library always agree: "Reading files, 3 of 12" (new string `starMap.work.readingFiles`). Paused files are there already. "3 songs have no key. Set one on the song's page." keeps its count. A song whose file couldn't be read and has no other key counts there, as any song without a key does.

### Finished, some couldn't be read (state 16): one notice

When a run ends and files failed that hadn't failed before, a notice sits at the top of the Library:
- **iPhone:** a row above the songs, where Ideas sits, with the same row height and inset:
  - `waveform.slash` in `ink2`, 17pt;
  - "3 files couldn't be read" in `.body` `ink`;
  - a trailing chevron.
  A tap opens the list of them.
- **iPad and Mac:** a slim bar over the table, the same look as the Fits token bar:
  - the glyph and the words;
  - then **Show** (`goldText`);
  - and a ✕ at the trailing edge.
- **Which failures count:** 6, 7, 8 and 10. Not 9 (it was read, it has no beat), and not 11 (it's waiting, not failed).
- **When it leaves:** when it's opened or dismissed with ✕. It comes back only when a later run adds new failures, not for the same files on every launch. A copy-protected file is explained once.

**The list of them** is the Library filtered, as Fits filters it:
- **The token:** "Couldn't Read · 3", with "Show All Songs" (`goldText`) to leave, as Fits does.
- **Each row:**
  - The artist line gives the short reason after the artist: "Dom Dolla · File not found". It's `ink2`, with the reason in `ink2` too.
  - The badges stay.
  - Its context menu leads with Locate File… or Read File Again, whichever applies.
- **On iPad and the Mac,** the table keeps its columns. The reason goes after the artist in the title cell's second line, as on iPhone.
- **Sorting** stays the user's sort.

## What doesn't get anything

- **The import sheet:** nothing waits. Import closes as today, and the reading shows in the Library (plan 3.6).
- **The rows, the Star Map's stars, Booth and Jot:** no per-song file state. They show values and their sources as now.
- **No toasts or alerts,** even for a run where every file failed. The notice says "12 files couldn't be read", and the list says why.
- **No re-read marker** (5), and no "better source" marker (4).

## Accessibility

- **The line under the strip** is a plain text element. The action after it is a button with its own words.
- **The notice** is one button: "3 files couldn't be read, Show". Its ✕ is "Dismiss".
- **Background reading** announces nothing. The subtitle's words are there to read, as now.
- **At accessibility sizes** the line wraps and the link goes under it. Nothing is cut.

## Strings (new, DRAFT)

| Key | English |
|---|---|
| `file.notFound` | Starhop can't find this song's file. It may have moved, or its drive isn't connected. |
| `file.damaged` | Starhop couldn't read this file. It may be damaged. |
| `file.protected` | This file is copy-protected, so Starhop can't read it. Nothing is wrong with the file. |
| `file.tooLong` | This file is over 15 minutes. Starhop reads songs, not mixes. |
| `file.noTempo` | No steady beat in this file, so there's no BPM. Tap BPM to set one. |
| `file.inCloud` | Waiting for this file to download from iCloud. |
| `stat.nothingToRead` | No preview or music file to read BPM and key from. Tap Key or BPM to set them. |
| `stat.nothingToRead.click` | No preview or music file to read BPM and key from. Click Key or BPM to set them. (Mac) |
| `stat.noTempoPreview` | No steady beat in the preview, so there's no BPM. (then `tapTempo.menu`, "Tap Tempo…") |
| `file.pausedLowPower` | Paused in Low Power Mode |
| `file.pausedHot` | Paused while the device cools |
| `file.readAgain` | Read Again |
| `file.readFileAgain` | Read File Again (menus) |
| `file.locate` | Locate File… |
| `file.failedCount` | %lld files couldn't be read (one: "1 file couldn't be read") |
| `file.show` | Show |
| `file.filterToken` | Couldn't Read · %lld |
| `file.reason.notFound` | File not found |
| `file.reason.damaged` | Damaged |
| `file.reason.protected` | Copy-protected |
| `file.reason.tooLong` | Over 15 minutes |
| `starMap.work.readingFiles` | Reading files, %1$lld of %2$lld |

**Reused:** `stat.reading` ("Reading BPM and key…"), `song.stats.allWholeFile` ("Read from the whole file"), `stat.source.wholeFile` ("Whole file"), the `library.work.*` lines, `library.fits.clear` ("Show All Songs").

## What the gate checks

With the bookmarks agent's Debug flags, on starhop-phone and starhop-ipad, and the Mac for 10:
1. The Song page, one shot each for 1 (paused), 2, 3, 6, 7, 8, 9, 10 and 11, with the tiles under them.
2. Read Again and Locate File… tapped: the line turns to reading, then clears.
3. The Library at 13, 14, 15 and 16: the notice on iPhone, the bar on iPad, and the filtered list with its reasons.
4. The Star Map's line while files are read.
5. AX L: the line wraps and the link goes under it; the notice row and the filtered rows don't cut.
6. Then by hand on the Mac: move a file in Finder, open its song, Locate File…, and the song is read again.

## The gate, 2026-11-18 23:40

**Pass,** at 90d269c, on starhop-phone and starhop-ipad, 36 shots with the bookmarks agent's flags.

**What passed:**
- **The line under the strip, each state as worded:**
  - 1 paused, "Paused in Low Power Mode";
  - 3 "Read from the whole file";
  - 6 copy-protected, over the preview's estimates;
  - 7 damaged, with Read Again inline in `goldText`;
  - 8 too long;
  - 9 no beat, with the BPM tile empty, never "?";
  - 10 not found, with Locate File… under it;
  - 11 in iCloud, over empty tiles.
- **The quiet states:** 4, 5 and 12 show nothing.
- **The tiles** keep their own sources: "Estimate", "Whole file", "From your DJ app".
- **The Library:**
  - "reading files, 3 of 12", then the two paused lines in the subtitle;
  - the Star Map's "Reading files, 3 of 12" over the view control.
- **The notice:**
  - on iPhone, a row above Add Songs: `waveform.slash` in `ink2`, "4 files couldn't be read", a chevron;
  - on iPad, a capsule over the table with Show and ✕.
- **The list:**
  - "Couldn't Read · 4", with the reason after the artist: "Damaged", "File not found", "Over 15 minutes".
  - Where it's tight, the artist gives way first ("Starhop D… · Over 15 minutes"), which is right.
- **AX L:** the lines wrap, Locate File… goes under, and the notice and the list wrap without cutting.

**One departure, accepted:** the filter token leaves with a ✕ in the capsule rather than a "Show All Songs" link. It's clear and compact. Next build, give the Fits token the same ✕ so the Library's two filters look alike.

**Not shot:** state 2 ("Tidal Static" didn't open from the flag; it's the same line as 1, so it's low risk), the Read Again and Locate File… taps, and the Mac. By hand on the Mac, as the doc's step 6 says: move a file, Locate File…, and the song reads again.
