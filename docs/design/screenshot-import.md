# Read Screenshots

**For 1.1.** Written 2026-12-01, late night, by the art director. Art director's calls; Nick may overrule. Marketing's read: the second "that's literally me" demo, after the share card. A DJ's songs are already on screen somewhere (an Apple Music or Spotify playlist, a rekordbox list, djay's history), so a screenshot of them should be a way in.

Screenshots are read on the device (Vision's text recognition) and become lines that Paste Notes already understands; from there it's Paste Notes' review, unchanged. Nothing leaves the device: "Data Not Collected" stands.

## The way in

**Add Songs** (ImportScreen, AddChoices) and onboarding's page 4 gain a row, in the house order after Paste Notes: Jot, Apple Music, Paste Notes, **Screenshots**, a file, djay.
- **Title:** `add.readScreenshots` "Read Screenshots…"
- **Line:** `onboarding.bring.screenshots` "A playlist or tracklist, read on this device."
- **Glyph:** `text.viewfinder`, as Live Text's (OnboardingWayIn.glyph).
- **The Add menu and File menu** (iPad and the Mac) gain "Read Screenshots…" after Paste Notes…, no shortcut.

**Choosing:** the row opens the Photos picker (PhotosPicker, images only, up to 10, multiple selection) on iPhone and iPad, and an image open panel on the Mac. On iPad and the Mac, images dropped on the window go the same way as a dropped file goes to Import. Pasting an image into Paste Notes' field (⌘V, or Paste from the field's menu) reads it too, so a screenshot just taken goes straight in.

## Reading

The chosen screenshots go into **Paste Notes' sheet**, titled `screenshots.title` "Read Screenshots" while it reads:
- **The pictures:** a row of thumbnails 72 pt tall at the sheet's top, 20 pt margins, 8 pt apart, corners 8 pt, scrolling sideways past the width. Each dims to 40% until it's read; the one being read has a thin line of `ink2` sweeping down it (0.8 s, then again), Starhop's only motion here. No spinner.
- **The count,** under them, 15 pt `ink2`: `screenshots.reading` "Reading %1$lld of %2$lld", then Paste Notes' own `pasteNotes.matching` "Matching %1$lld of %2$lld" while the songs are found in Apple Music (N35: work under way says so with a count).
- **Then Paste Notes' review,** as it is: Songs, then Transitions, each row with its match, Check this one and Skip; Import in the toolbar.

**What it reads.** Each screenshot is read to lines; each line pair that looks like a title over its artist (or "title, artist" or "artist – title" on one line) becomes one Paste Notes line, `Title – Artist` written as Paste Notes takes it. Screen furniture is dropped: times (3:41), counts, the status bar, column headers (Title, Artist, BPM, Key), buttons, the app's own chrome. Starhop reads, in a test set made from the demo library (never real songs): an Apple Music playlist, a Spotify playlist, a rekordbox track list and a djay history list. A key or BPM on the same row is kept as Paste Notes keeps "(in Gflat)".

**Songs, not transitions,** by default: a playlist is a list, not a set of mixes. A history list from djay or rekordbox, read in time order, is offered as a chain: the review's Transitions section gets one switch row at its top, `screenshots.linkInOrder` "Link Them in Order", off by default, which links each song to the next as an idea. It's the only new control.

## When it reads nothing

- **No songs found in any screenshot:** the sheet keeps the thumbnails, and under them a 22 pt bold `screenshots.empty.title` "Starhop couldn't find songs in that" with 15 pt `ink2` `screenshots.empty.line` "Try a screenshot that shows the song titles, like a playlist or a history." Under it, Paste Notes' text button style, `screenshots.chooseOther` "Choose Other Screenshots…".
- **Some screenshots read nothing, others did:** the review carries on with what was found, and the empty ones' thumbnails stay dimmed with a small `exclamationmark.circle` in `ink2` on their corner; VoiceOver "No songs found in this screenshot".
- **Text that isn't songs** (a chat, a menu, a settings page) is dropped while reading, before the matcher sees it:
  - **A line with no artist** (no title over an artist, no "title, artist", no "artist – title") counts only when its row shows a tracklist: a track number, a length or a key or BPM.
  - **An artist must sit close under its title,** nearer than 0.75 of the title's height, so a footer doesn't pair as one.
  - **A full sentence is never an artist.**
  - A screenshot that leaves nothing gets the mark above; when every screenshot leaves nothing, it's the empty state.
  - **What it costs:** a row half under the mini player, its artist hidden, is dropped. The next screenshot has it. And a list whose artists are the titles' colour, only smaller, reads no artists: Vision's boxes for one font vary as much as two sizes do (Dec 16), so its rows count only with a number or a length.
  - **Known to still read as songs** (the review's Skip handles them): chat lines with a spaced hyphen, settings pages with a value column, and a lone number from 60 to 200, which is taken as a BPM.

## Words (new)

| Key | English | Comment |
|---|---|---|
| add.readScreenshots | Read Screenshots… | Add Songs row and the Add and File menus: pick screenshots of a playlist or tracklist to read. |
| onboarding.bring.screenshots | A playlist or tracklist, read on this device. | Under Read Screenshots on Add Songs and onboarding's page 4. |
| screenshots.title | Read Screenshots | The Paste Notes sheet's title while screenshots are read. |
| screenshots.reading | Reading %1$lld of %2$lld | Under the thumbnails while each is read. |
| screenshots.linkInOrder | Link Them in Order | The review's switch: link the read songs one to the next, as ideas. |
| screenshots.empty.title | Starhop couldn't find songs in that | When no screenshot had songs. |
| screenshots.empty.line | Try a screenshot that shows the song titles, like a playlist or a history. | Under the empty title. |
| screenshots.chooseOther | Choose Other Screenshots… | The empty state's way back to the picker. |
| screenshots.unread.spoken | No songs found in this screenshot | VoiceOver on a thumbnail that read nothing. |

## Checking it

- A unit test per layout (Apple Music, Spotify, rekordbox, djay), each a screenshot drawn from the demo library's songs, with the lines it must give.
- Shots on the phone, the iPad and the Mac: the Add Songs list with the new row (it mustn't push djay off the Mac's first screen), reading three screenshots, the review with the switch, the empty state, a mix of read and unread.
- Timing: ten screenshots read on an iPhone 15 in under 3 s before matching starts.

## The gate (2026-12-01, night): not yet

At main 6fd054a, on the demo store with the engine's fixtures (ad-m3/build/gate-11/rs):
- **Passes:** the reading page (thumbnails, the sweep, "Reading 1 of 3"), the review keeping the thumbnails, and the fixtures' layouts read cleanly.
- **Blocker: the way in is gone.** The sample sky's merge wrote `OnboardingWayIn.available` out by hand and left `.screenshots` out, so the row isn't in Add Songs, the empty states or page 4 on any device.
- **Blocker: text that isn't songs becomes songs.** A screenshot of Starhop's own About page gave seven "songs" ("Support", "Privacy Policy", …), where this spec promises the empty state. The rule: a line with no artist counts only when its row shows a tracklist (a track number, a duration, or a key or BPM); otherwise it's dropped. Add a settings-page fixture that must read nothing.
- **To see at the re-gate:** Link Them in Order, and the Mac's Add Songs with djay in its first screen.
- **The re-gate at main fb2fb22: passes.** A screenshot's "A > B" lines land in Transitions whole; a title over its artist reads "Title - Artist"; Link Them in Order, on and off, rests on Transitions with the chain under it.

## When nothing is found (2026-12-02, evening, from the Nick pass)

"Choose Other Screenshots…" under "Starhop couldn't find songs in that" was plain white body text, so the page read as a dead end (N24, N9). It becomes the page's in-page action, set as "Add Next…" and "Add Songs…" are:
- its glyph `photo.on.rectangle.angled` and the words in `goldText`, 17 pt;
- 24 pt under the line, leading-aligned with it;
- its 44 pt target.

No new string.

**The gate (2026-12-02, nickfix-b): passes.** "Choose Other Screenshots…" is the page's gold action, glyph and words under the line. At AX1 it wraps beside the glyph, which sits on its first line.
