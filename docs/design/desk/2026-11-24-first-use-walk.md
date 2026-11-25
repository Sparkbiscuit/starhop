# First-use walk, 2026-11-24

A fresh install on starhop-phone and starhop-ipad, walked by hand as someone who has never seen Starhop:
- Jot from an empty library;
- Paste Notes and its review;
- Add Songs;
- the Star Map in Keys and Links;
- a set built and played in Booth, then ended;
- on iPad, the seeded library, a song's links and Try Next, a transition edited.

The Mac's own items are at the end.

**Ranked by what each costs a DJ mid-set.** Most of the app already feels right under the finger. Jot's "A > B" fills both fields, Booth's Mixed In and Back are quick, and the set page's energy line and After Cola read at a glance.

## Fixed (batch 1, ad/visual-polish)

1. **Booth's Up Next lost the key and BPM.** The row showed "4B 125". Once it was picked, the card showed the title alone, unless the hop shifted the key.
   - The card now carries the key and the BPM at the top right, as the rows do.
   - The fork shows when the hop plays it in another key.
   - VoiceOver says both.
2. **The iPad inspector had no way back.** A link opened from a song's Mixes Into replaced the song, with no way back to it.
   - "‹ Language" in gold now sits at the inspector's top and returns to the song.
   - It's the Mac's inspector too.
3. **The Star Map's song card sat on the line under it.** The card reserved 62pt for the iPhone's view control, which is about 71pt with its margin.
   - With "Reading BPM and key" showing, the card's foot touched the line.
   - Without the line, the card touched the control.
   - The control is now measured, so the card keeps its 8pt and grows with the text size.
4. **Pinned list headers had rows drawing through them.** "Songs" sat over "Get Lucky" in Paste Notes' review.
   - Each header now carries the night behind it: Paste Notes' review and its search, Import a File, the Library's Apple Music results, Jot's Recent, the song picker and Apple Music's playlists.
   - One shared modifier, `nightListHeader()`.
5. **The "Saved" page after Paste Notes and Import a File** was the system's grey, with a seam against the night bar under it. "Show in Star Map" wrapped onto two lines.
   - The page is now the night.
   - Done takes its own width beside the gold button, so the gold one keeps to one line.
6. **Jot's search showed nothing while Apple Music looked.** For about a second the only row was "Add 'Cola', Not in your library yet". That invites a bare, unmatched song.
   - A quiet "Apple Music" row with a small spinner now holds the place where its songs will come.
7. **Jot's key chip was a bare tuning fork** before the key was known, which meant nothing to someone new. It now reads "Key" beside the fork, and the code once the key is known.
8. **Paste Notes' Paste button** was the system's rounded square beside the Read Notes capsule. It's now a capsule.

## For the lead (model, parser, analyzer)

1. **Preview tempos were far off** for two well-known songs:
   - Strobe (deadmau5) read 176; it's about 128.
   - Opus (Eric Prydz) read 89; it's about 126.

   The set's chips then said "−30% ½" and "Key −7". Everything downstream trusts the BPM, so this costs the most.
2. **Paste Notes' parser:**
   - "Lady (Hear Me Tonight) mashup" became the song "Lady mashup", with "Hear Me Tonight" as the link's note. A title's own parentheses are read as a note.
   - The word "mashup" at the end didn't make a mashup; only x, vs and / do.
3. **Matching:**
   - "Music Sounds Better With You" matched NEIL FRANCES' cover, not Stardust.
   - 5 of 7 rows said "Check this one", even FISHER's Losing It. When nearly every row is flagged, the flag stops meaning anything.
4. **Booth's Mixed In left the link as an Idea.** Opus → Losing It was mixed in, the night ended, and the set page still said Idea. Should mixing it in make it Played, or at least Heard? Your call.

## Logged, not fixed yet

- **The first jot is invisible in Keys.** Both songs wait under "No key yet" for about 20 seconds, with no line between them. Links shows it at once. (Medium. Could the map open on Links when nothing has a key yet? It's the map fixer's files, so it's theirs.)
- **The nameplate covers the wheel's top** while the "No key yet" cluster is tall: Opus's label was cut. It's brief, while keys are read. (Low. Also the map fixer's.)
- **The add-to-set picker didn't lift Losing It after Opus.** That's by design: the list is ranked once, from the set's last song when the picker opens, so a row never moves under a finger. An empty set opens alphabetical. The set page's "After Cola" lifts it afterwards. (Low. Left as is.)
- **iPad's sidebar puts a bare "2" beside Add Songs** while songs are read. It's designed (usability-1), but it reads like "2 added". (Low.)

## The Mac and the Nick pass (batch 2)

1. **System blue in Status and Find a Path's Songs Between.** macOS draws a system segmented control in the person's accent, so most Macs saw blue. Both, and the Star Map's view control, now use `NightSegmented`: a `surface2` track with the chosen segment in `surface3`, as the iPad draws it. The Library table's selected row keeps the system accent, by Nick's call.
2. **Find a Path ran off a 1280×800 window.** The sheet is now 640pt tall, not 760.
3. **A file review's empty key outline read as a checkbox.** A row with no key and no BPM yet, or one set to Skip, now shows no facts line at all.
4. **The Song page said "From your DJ app" three times.** When the key, BPM and energy share one source, the strip now says it once, under the tiles.
5. **A transition's tempo chip when either side is a preview estimate** reads "≈+2.7%". A far estimate goes quiet, and VoiceOver adds "estimate".
6. **The sky's inspector with no star selected** now says what selecting one does, beside the unlit mark. It shows once the map fixes land.
7. **The inspector's back button** only shows when the open link starts or ends at the song it goes back to.

Left as is:
- **The glyph at Paste Notes' caret** is macOS's own input-source indicator. It fades by itself.
- **The Camelot code over the key name**, per Nick.

## Batch 3

- **Booth's Request sheet opened on a bare field.** A quiet line under it now says what Request does, until he types: "Type the song you're asked for. Booth finds a way to it from what's playing."
- **A song whose file is missing still said "From your DJ app" on every tile.** The file's line took the strip's one line, so the shared source never showed. Now the source is said once, above the file's line.
- **Checked by eye:** the music file review row with nothing read yet (no outline), and the Mac Booth window (Now, Up Next, the options and Mixed In all read at a glance).
- **The empty key badge read as a checkbox everywhere, not only in a file's review.** The Library's rows showed the same hollow outline for Cloudbank and Tidal Static. It's now a blank chip, filled in `surface2` with no outline (one in Increase Contrast), in the Library, the Song page and the map's cards. Booth's and the sky's own empty badges are unchanged.

## The second phone pass (main at a758f9f)

Fourteen phone screens shot, and the new Booth pieces walked by hand. Most of it reads right.
- **Go to Song sat on the system's grey,** the one sheet list left on it. Now it's the night, with night headers and hairline separators. (Fixed.)
- **Recent Nights said "Tue, Nov 24"** for the night that had just ended. It now says "Tonight", or "Last night" for one that started yesterday, and the date beyond that. Resume, Save as a Set and the End sheet all work. (Fixed.)
- **The replace question** ("A night is open") reads clearly. **Back Up Library** sits last in the Sort menu, with its own section and a gold glyph. **Done** stays in the set page's bar in Edit mode.
- **In the set page's Edit mode the first song isn't laid out like the others.** Rows 2 to 4 shrink for the delete and reorder controls; row 1 doesn't, so its BPM runs into the reorder handle ("126≡"). It persists after scrolling. (For the lead: it's fix-features' Edit mode work; shot in build/walk/edit-mode-first-row.png.)
- **The busy Star Map's labels crowd at the top of the wheel** (Spring, Outside, Kein Kokain). The map fixer's.

## The import flow's new UI (main at 0510567)

- **The reading sheet's Cancel** matches the sheet's own Done on iPhone and iPad. On the Mac a bordered button all but vanished on this sheet before (Mac gate), so Cancel now takes Done's filled look there. It has its own string, `action.cancel`, so the Mac can colour its label. (Fixed.)
- **"Reading paused in Low Power Mode" and "while the device cools"** follow the files' paused lines word for word, in the same slots: the Library's subtitle and the sky's status line. Left as is. Not shot, since no launch flag pauses the preview queue.

## Batch 7: the first minute, response, VoiceOver (2026-11-25)

**The first minute, on a fresh install with tips on.** Walked from the empty sky to a first transition: Jot a Transition, "Strobe > Opus", pick each, Save. It takes about 30 seconds and feels guided: one gold action, Jot opens focused with the "A > B" hint, both fields fill from one line, and Save turns gold once both ends are picked.
- **The first transition is invisible for about 20 seconds.** After Save the sky is an empty wheel, with two grey dots under "No key yet", one unlabelled, and no line. The map fixer's fix-map already opens the sky on Links while no song has a key, so this goes when fix-map lands.
- **Into's Apple Music results ignore the From song.** "Opus" lists Ryuichi Sakamoto and three other classical Opuses before Eric Prydz; the DJ has to add "Prydz". Ranking could lean on From's artist or genre. (For the lead: matching.)
- **Once keys come, the wheel fills about half the phone's width,** with the rest empty. Fine, but a first sky could sit larger. (The map fixer's.)
- **The map's tip waits for three stars,** by design, so the first minute has none.

**Response.** A star answers a tap at once: the selection ring, the hub's code and BPM, and the song card. Haptics cover the moments that earn one: Jot's save (success plus a checkmark), picks, flames, status, set edits, Tap Tempo, Booth's Mixed In and end, and the sky's selection. The sky's pan and zoom can't be judged in the simulator; that needs a device.

**VoiceOver (read from the code by an audit, then fixed):**
- Mixed In changed Now and Up Next without a word. It now says "Now, Opus by Eric Prydz".
- Jot's Save was a silent checkmark. It now says "Saved" before the sheet goes.
- Booth's key badges said "8A"; they now say "8A, A minor", as every other badge does. Booth's search rows say the key and "126 BPM", not a bare number.
- The transition page's key line and its "10B +4" shift said bare codes; they now say keys in words.
- The set page's After rows were a stop per line and chip. Each is now one stop, with Add its own.
- Jot's picked library song now says its key, as its badge shows.
- The iPad's selected song or line on a set page now carries the selected trait.
- Decorative glyphs that were read by name are hidden: the End sheet's check circles, the key menu's chevrons, Booth's tuning fork.
- Left: Booth's Up Next note toggle has no action, since VoiceOver already reads the whole note.

**The iPad and Mac sidebar** said a bare "2" beside Add Songs while songs were found or read. It now says "2 left". Not shot: the seed has nothing left to find.

## Batch 9: the morning walk (2026-11-25)

A walk on the phone before the second build: the first launch, Add Songs, an import review, a blank Song page, Booth's first screen and its first night, and the sky in Keys and Links.
- **A song with nothing to read from sat blank.** A song from notes that Apple Music didn't have has no preview and no file, so its Key, BPM and Energy tiles were empty with no word why. The line under the strip now says "No preview or music file to read BPM and key from. Tap Key or BPM to set them."
- **A preview with no steady beat left the BPM blank without a word.** The line now says "No steady beat in the preview, so there's no BPM." with Tap Tempo… (shipped earlier this morning, 3b0e3bc).
- **Booth's first screen opened on a bare field**, as Request's once did. It now has Request's kind of quiet line: "Booth shows what can follow it." (The Nick pass trimmed "Type the song that's playing", which repeated the title.)
- **The import review's "From Your History" header stood 16pt in** from Make Sets and Songs. It lines up now.

Left as is:
- **The Search key on Booth's keyboard is the system's blue.** Booth's tint is white on purpose (gold is Mixed In's alone), and the key is the keyboard's own.
- **Could Work's "works if you pitch it down…"** truncates: the first clause alone is longer than the line, and the card has room for one.

## Next sprint: the top three

What a first-time DJ would feel most, from tonight's walks. None is a quick fix, so none went in the cut.

1. **Check what a night teaches the map.** On the walk, Opus → Losing It still read Idea on the set page after a night. The Nick pass then saw a Tested link read Played once its night ended: Booth marks a night's mixed-in links Played when the night ends (fix-features). So the gap may be only while a night is open, or only for a link Booth made new at the decks. Walk it again before deciding anything.
2. **Booth's first screen asks before it offers.** "Pick what's playing" is a search field and, now, a hint. A DJ opening Booth at the decks usually knows: it's the set's first song, the song selected on the map, or the last thing Booth played. Up to three of those, as tappable rows under the field, would make the first tap the whole start. The empty field stays for anything else.
3. **"Check this one" flags nearly everything.** Pasting a seven-song list flagged five, including FISHER's Losing It, so the flag stops meaning "look here". Flag only a real doubt (a cover or live version ranked over the original, a different artist, a far duration), and say which in a word ("Cover?", "Live?"), so the rows that need a look stand out. Matching is the lead's; the row's words are mine.
