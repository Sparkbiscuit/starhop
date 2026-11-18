# Usability pass 2

**Verdict: pass 1 landed. The map now explains itself, and a newcomer on iPhone can answer all five of pass 1's questions from the screen. What's left is narrower and sharper: two places where the app still loses you (iPad portrait, and arriving on the iPhone map), one sentence on the map that's wrong about the lines, and a handful of words and glyphs that make you guess.** Nine changes, all small. The first four are the ones a newcomer will feel.

This is pass 2, of more. Nick's bar: "gorgeous and magical design can only be achieved if it is, at minimum, intuitively usable and highly functional."

What I walked:
- **iPhone (starhop-phone) and iPad (starhop-ipad, portrait)**, from main at 22fe039 (build 395): 29 iPhone and 23 iPad frames in `build/verify/usability2/shots/walk/`, routes in `build/verify/usability2/walk.txt`, contact sheets in `build/verify/usability2/shots/sheets/`.
- First launch with nothing, every place empty, then Nick's seed library: the import sheet, where you land, Keys, a selected star, Links, One Song, the Song page, the Library, Ideas, Add Songs, Sets, a set, Jot, Paste Notes, Find a Path, Go to Song, Fits, Booth on a set and on a song, Show in Star Map, and Keys at a large text size.
- **The Mac** from the code and the menus (`StarhopCommands.swift`, `NetworkCommands.swift`, `RegularRoot.swift`): its screen is locked. What needs hands is listed at the end.
- **Not covered:** the lonely card in One Song (the ghost cards agent has it).

The HIG lines are pass 1's (usability-1.md, "What the HIG says"). Two more matter here:
- **Sidebars:** in a split view the sidebar must always be one tap away. On iPad, people expect its button at the leading edge of the bar.
- **Tab bars:** a tab bar that minimizes on scroll comes back when you scroll up. A screen that doesn't scroll has no way to bring it back.

## Did pass 1 land?

| Pass 1 | Now |
|---|---|
| One view control, "Keys · Links · One Song" | **Yes**, on both devices. Bottom centre on iPhone, in the bar on iPad. |
| The sky shows every song | **Yes.** "32 songs, 14 transitions" on iPad agrees with the Library's 32. |
| No "?" for key and BPM | **Yes.** |
| Show in Star Map lands on the star | **On iPad, yes. On iPhone, no: it still centres and pushes the wheel off the screen** (finding 2). |
| Tap and Back rules | **Yes.** iPhone Back only pops. iPad Back and Forward appear only in One Song, beside the song's name. |
| Add Songs is a place; the pencil is Jot | **Yes.** The Library's first row on iPhone, a place on iPad. The four buttons share one column. |
| The one tip | **Yes**, but its sentence about lines is wrong (finding 4). |
| The progress line | **Yes:** gone over a complete library, "waiting for a connection" when reading stalls. **The finding stage still has no offline words** (finding 9). |
| Tidy Up glyph, Booth not restored, title menu gone | **Yes.** |
| Mac menus | **Yes** (desk read, 2026-11-18). ⌘↓ and ⌘↑ do exist, as hidden buttons (`MapViewShortcuts`); my desk read missed them. |
| Mix check fixes (140d275) | **Yes.** Fits on Language lists 6 of 32, each with its band ("Needs a trick: pitch"). |
| Booth polish | Now's facts are 22 and 28 now. **The hop line is still a stub** (finding 8). |

## Findings, ranked

### 1. On iPad, the section roots have no sidebar button

- In portrait the sidebar starts hidden. On Star Map, Library, Sets, Ideas and Add Songs, the bar's leading edge shows only the title ("Star Map", "32 songs, 14 transitions"). There's no sidebar button.
- The set page, a pushed page, does show one beside ‹. So the system can draw it; something about the roots keeps it out. A likely suspect is the Map's `.toolbarRole(.editor)`, but the Library and Sets roots lack it too.
- **What it costs:** a newcomer on an iPad held upright sees the sky and nothing that leads to the Library, Sets, Ideas or Add Songs. The edge swipe works, but nothing says so.
- **Ruling:** the sidebar button is at the leading edge of every root, at rest, in both orientations.
  - If the system won't place it on a root, add our own leading toolbar item that toggles `columns` between `.detailOnly` and `.all`, with the system's glyph (`sidebar.leading`) and label "Show Sidebar" / "Hide Sidebar".
  - On first launch in portrait, open with the sidebar showing (`columns = .all`), so the places are the first thing you see. After that, it remembers.
- **Check by hand** on the iPad simulator in windowed and full-screen modes, since iPadOS 26 moves the button beside the window controls in a window. A still frame may not show those controls.
- Size **S**. No strings.

### 2. Show in Star Map on iPhone still centres, and the wheel goes off the screen

- From Friends Now's Song page, the sky puts Friends Now at the exact centre of the screen. The wheel slides right and down, and 2B to 4B are cut off. It's the same frame as pass 1 (`showinmap.png` puts pass 1, pass 2 and a plain selection side by side).
- On iPad it's right: the star is selected, the nameplate rises, the wheel doesn't move.
- **The cause is in the code.** `NetworkModel.showStar` does the right thing (`bringIntoView`, should-fix 2's fix). But Show in Star Map also moves the window's focus, and `NetworkModel.focusChanged(to:)` (NetworkModel.swift:1272) still calls `center(on:)`. On iPhone the map appears after the request, so that second path runs last and wins.
- **Ruling:** `focusChanged` uses `bringIntoView`, not `center(on:)`. One rule for every arrival: Show in Star Map, Go to Song, and an Idea's lookup. The camera moves only as far as it must.
- Size **S**. No strings. Shoot `-StarhopShowInStarMap Friends` on the phone to confirm.

### 3. The Star Map tab can arrive with its tab bar minimized, and then it never comes back

From the lead's UI test runs:
- Show in Star Map from a scrolled Library or Song page lands on the Map with the tab bar minimized: only the hop glyph bottom left, the player inline beside it.
- The Map doesn't scroll, so nothing brings the bar back. A newcomer sees no tabs at all.

**Ruling: the Star Map tab always shows the whole tab bar.** `.tabBarMinimizeBehavior(app.section == .map ? .never : .onScrollDown)` in `CompactRoot`. Switching to the Map expands it; leaving gives the other tabs their scroll behaviour back.

**The dropped tap on One Song** (two in five runs, right after that landing):
- I couldn't tap by hand through shoot.sh, so this is from the code. The view control's binding drops nothing except a tap on the current view (`switchView`'s `guard kind != view`).
- The likely cause is layout. The control sits bottom centre, just above the tab bar. While the bar is minimized or expanding, the inline player moves through that band, and a tap that lands mid-move goes to the player or to nothing.
- With the bar fixed on the Map, the band doesn't move. Re-run the tests without the retry after this change. If taps still drop, it's something else, and I'd want a screen recording.

Size **S**. No strings.

### 4. The tip says the lines are transitions you've played. Most of them aren't

- In Nick's library most of the sky's lines are dashed. Dashed means an idea or a heard transition, not yet tried (`NetworkModel`, `.idea, .heard: .dashed`).
- The tip says "Lines are transitions you've played." A newcomer reads the dashed lines as broken, or as played. In One Song, Wasted to Ritual is dashed with an "Idea" chip on the Song page, and nothing joins the two.
- **Ruling:** reword the tip's body (`tip.stars.message`):
  > Lines are transitions: solid once you've tried them, dashed if not yet. Colour is the song's key. Tap a star to see where it leads.
- The title stays: "Each star is a song".
- Size **XS**. Rewords one string.

### 5. Ideas and Sets don't say what they are

- **Empty Ideas** is a grey hop and "No ideas yet". **Empty Sets** is "No sets yet" and New Set. Neither says what goes there, or why you'd want one.
- With Nick's library, Ideas is a list of "fkk · Song to Find", "Maurice Conrad · Artist", "Radw → Joost? · Note". Nothing says where they came from or what a tap does (it opens Go to Song on the words).
- **Rulings:**
  - Empty Ideas, a message under the title (new string, `ideas.empty.message`):
    > Lines from your notes that aren't songs yet wait here, so you can find them later.
  - Ideas with rows: the same sentence as the list's footer, plus what a tap does (new string, `ideas.footer`):
    > Lines from your notes that aren't songs yet. Tap one to look for it.
  - Empty Sets, a message under the title (new string, `sets.empty.message`):
    > Put songs in the order you'll play them, and Starhop checks every transition between them.
  - An Idea of kind "Song to Find" uses `magnifyingglass`, not `questionmark.circle`. Pass 1 took "?" out because it reads as an error, and the same holds here.
- Size **S**. Three new strings.

### 6. The set page's Booth is a bare headphones glyph, beside a second Add

- The iPhone set page's bar is ‹, the title, 🎧, +, Edit. Booth is the set's live mode, the reason you made the set, and it's a glyph with no word. The + is Add Songs, which is also the gold "+ Add Songs…" row under the last song.
- **Ruling:**
  - Booth gets its word: a text-and-glyph button, "Booth" with `headphones` (`.labelStyle(.titleAndIcon)`), on iPhone and iPad.
  - The toolbar + goes. The list's "Add Songs…" row is the one Add on the page, where the songs are.
  - The bar becomes ‹, title, Booth, Edit. On the Mac, Set ▸ Add Songs… still has it.
- Size **S**. No new strings (`booth.title` exists).

### 7. Find a Path speaks three dialects

- **"Show in the Sky"** is the only place the app says "sky". Everywhere else it's the Star Map.
  - **Ruling:** "Show in Star Map" (reuse `command.showOnMap`; drop `route.showInSky`).
- **The shuffle glyph** beside Songs Between is "Another Path", but nothing on screen says so, and shuffle reads as "play in random order".
  - **Ruling:** the words "Another Path" in goldText, no glyph, trailing on the Songs Between row (`route.another` exists).
- **Key steps are bare numbers.** One hop shows "+1  −0.9%", the next "Same key  −31% ½  Energy +1". Two "+1"s with different meanings, and only one of them says which.
  - **Ruling:** `RelationChips.keyLabel` says "Key +1", "Key −1", "Key +2", "Key −2", "Key +7", "Key −7" (new string, `relation.keyStep`, "Key %@"). This matches "Energy +1". It changes every surface that uses the chips: the set page, Find a Path, the Song page.
- "Jot the Links" stays. It saves each new hop as an idea, and in the sheet "links" reads as the hops shown.
- Size **S**. Rewords one string, adds one, retires one.

### 8. Booth: the hop line, and Hard in Could Work

- **The hop line** under Now's facts is still a short stub (`BoothScreen.swift:390`, `BoothHopLine`). It reads as a text cursor.
  - **Ruling as before:** draw it as an overlay from under Now's key badge to Up Next's top edge, no gap.
- **Could Work lists Hard songs.** On Ritual, "Say My Name, Hard" and "Get Lucky, Hard" sit under the heading "Could work", which contradicts the badge.
  - **Ruling:** Could Work shows Should work, Needs a trick and Worth a try. Hard shows only when nothing better exists, as the last rows.
- Size **S** each. No strings.

**Addendum (after 02b16b6): the hop line passes.** It runs from under the 2B badge into Up Next's card with no gap. In Could Work, though, "Saving Up" truncates to "Saving…" at the default size: the "Needs a trick" capsule takes the room the title needs, and the reason line cuts off before the trick ("…2B to 2A, energ…").

- **The title row is the title, key and BPM.** No capsule there. The title takes what's left and truncates only when it alone doesn't fit. The dashed rule in the band's colour, at the row's leading edge, still marks it as a guess.
- **The band's word leads the second line,** in the band's colour and semibold, then a colon, then the reason in boothInk2, on one line with tail truncation: "Needs a trick: ride the pitch, 126 to 130 BPM (+3.2%), …". At accessibility sizes the line may take two lines, as the title does.
- **For Needs a trick, the trick comes first** in `BoothMixCheck.reasonLine`, then tempo, key, energy and "keys estimated". That's Mix check's rule (desk 2026-11-18-mixcheck, should-fix 2): whatever sets the band goes first, so the part you can still read is the part that explains it. Today the trick is appended after energy and is always cut off.
- **Up Next's untried card** keeps its capsule, because it has a row to itself. Its line also leads with the trick.
- VoiceOver keeps reading the band, then the reason.
- Size **S**. No new strings.

### 9. Smaller

- **BPM with decimals in two lists.** Go to Song shows 98.7, 152.7, 124.1 and 116.1, while the Library shows 99 for the same Dummo Loop.
  - Go to Song (`GoToSong.swift:198`) and the Idea lookup (`IdeaLookup.swift:183`) use `BPMText(..., style: .row)`.
  - So does the sky's nameplate (`StarMapView.swift:364`).
  - Only the Song page's BPM tile keeps the decimal.
  - XS.
- **The finding stage's offline words.** "finding 240 in Apple Music" still has no `isWaitingForConnection` branch (`LibraryWork.init`), so offline it sits at one count. It says "waiting for a connection", the same as reading. XS.
- **The Song page's bar** is ‹, a bare Add to Set glyph, and a More that holds one item (Start Booth Here). A menu with one item, beside a glyph you have to guess, is two half-answers.
  - **Ruling:** one More menu, holding Add to Set ▸ and Start Booth Here.
  - The glyph goes; Add to Set is a menu item with its word.
  - S.
- **The Mac's ⌘1 to ⌘5** run Star Map, Library, Ideas, Sets, Add Songs, but the sidebar shows Add Songs fourth and Sets under it.
  - Make `AppSection.sidebar` match what you see: ⌘4 Add Songs, ⌘5 Sets.
  - XS. Nothing else changes.
- **The iPhone Song page scrolled:** the gold Preview tile slides under the glass ‹ and makes it read as a gold button. That's a second gold fill for a moment. Check it by hand. If it reads that way on a phone, the scroll-edge effect goes `.hard` on the Song page. XS.
- **Watch, don't change:** "Idea" is two things. It's a transition's first status (the chip, the dashed line) and the Ideas place (unmatched lines from notes). They're related but not the same. Renaming either is a call for Nick. I'll read his TestFlight comments for it.

## Build order for window 3

| Order | Change | Size | Strings |
|---|---|---|---|
| 1 | iPad sidebar button on every root; sidebar showing on first portrait launch (1) | S | None |
| 2 | `focusChanged` brings into view, never centres (2) | S | None |
| 3 | Star Map tab never minimizes its tab bar (3) | XS | None |
| 4 | Tip body reword (4) | XS | Rewords `tip.stars.message` |
| 5 | Ideas and Sets say what they are; Song to Find glyph (5) | S | New: `ideas.empty.message`, `ideas.footer`, `sets.empty.message` |
| 6 | Set page: "Booth" with its word, toolbar + gone (6) | S | None |
| 7 | Find a Path: Show in Star Map, Another Path in words, "Key +1" (7) | S | Rewords: Show in the Sky → Show in Star Map. New: `relation.keyStep` |
| 8 | Whole BPMs in Go to Song, Idea lookup and the nameplate; finding stage offline words (9) | XS | None |
| 9 | Booth hop line overlay; Hard after the rest in Could Work (8) | S | None |
| 10 | Song page More menu; ⌘4 and ⌘5 swap; Song page scroll edge (9) | S | None |

If time runs short, 1 to 4 are the ones a newcomer feels. 1 and 3 can each leave a person with no way to the rest of the app.

## The Mac, for hands once it's unlocked

From the code, the Mac passes the model. These need eyes and a pointer:
1. **The view control in `.principal`** reads as the map's views, at the window's narrowest width too.
2. **The gold sidebar glyphs** against the selection highlight, in light and dark.
3. **The Add Songs sidebar count** appears while work runs (`sidebarCount`, `.importing` is in), and goes at zero.
4. **⌘L Show in Star Map from the Library:** does the Mac take the `focusChanged` path too and centre? After change 2 it shouldn't.
5. **Plain keys** (Space, 1 to 5, N and ⇧N) do nothing while a text field has focus: search, Jot, a set's name.
6. **⌘↓ and ⌘↑** go to One Song on the selected star and back to the last sky view.
7. **Booth's window** doesn't come back at launch.
8. **The sidebar** is showing at first launch.

## The gate

I'll shoot the same walk after the build (`build/verify/usability2/walk.txt`). The pass is that a newcomer can, from the screen alone:
- On iPad held upright, find the Library and Sets in one tap.
- Show a song in the Star Map on iPhone and still see the whole wheel and the tab bar.
- Say what a dashed line means.
- Say what Ideas and Sets are for before there's anything in them.
- Start Booth from a set without guessing a glyph.

## The gate, shot 2026-11-18

**Verdict: usability 2 passes its five questions. Three should-fix items before window 4's runs.** The first is new: finding 1's own fix (the sidebar showing upright) leaves the iPad's map too narrow to work in.

What I shot: main at 54265b8, 66 frames (`build/verify/usability2/gate.txt`, the walk plus ghost cards, Ideas, a set and Booth at a large size, Booth with Up Next chosen, and six iPad roots with the sidebar hidden). Shots are in `build/verify/usability2/shots/gate/`, sheets in `shots/gate/sheets/`, and the ghost cards in One Song in `shots/ghosts/`.

The five questions:
- **Library and Sets in one tap on iPad held upright:** yes. The sidebar shows at first launch, and with it hidden every root has Show Sidebar at its leading edge (Star Map, Library, Sets, Ideas, One Song). The set page keeps the system's button beside ‹.
- **Show in Star Map on iPhone:** yes. Friends Now comes into view where it lies, with its card above it and the whole wheel and the tab bar in view.
- **What a dashed line means:** yes, the tip says it.
- **What Ideas and Sets are for, empty:** yes, both say it.
- **Booth from a set:** yes. The set page reads ‹, title, "Booth", Edit, and the second + is gone.

What else landed, as ruled:
- **The Map's tab bar** stays full at rest.
- **Find a Path:** "Key +1", "Another Path" and "Show in Star Map" are all in words.
- **Booth:** the hop line runs from Now's key to Up Next. Could Work's second line is "Needs a trick: ride the pitch, 115 to 120 BPM…", and the trick now shows.
- **Whole BPMs** on map cards, the nameplate, Go to Song and Fits.
- **Ideas' closing row**, Song to Find with its magnifying glass, and the Song page's one More menu.
- **Ghost cards:** on iPhone, two a side, dashed, each with its band in its colour under the title, and different songs before and after. They read as suggestions, not as songs on the map. On iPad, see should-fix 1.

The two audit flags, settled by eye:
- **Ideas' closing row at a large size:** it grows with the text, wraps and scrolls clear of the tab bar. It passes; the flag is a misread.
- **Could Work's two-colour line:** both runs read cleanly on Booth's black, the band word at 8.2:1 and the reason at 11:1. It passes. The audit samples one run of a two-colour line, so the flag is a misread.

### Should-fix, ranked

**1. iPad held upright with the sidebar showing: the map has too little room.** The split view is `.balanced` (RegularRoot.swift:152), so the sidebar takes about 320 points and leaves the map about 500. Three things break there, and the first is the first screen every new iPad owner sees after import:
- Keys and Links: the title is cut to "S" beside the view control. `MapToolbarRoom` is meant to drop a title that doesn't fit, but it misjudges the room at this width.
- One Song: the view control folds into », so Keys, Links and One Song are gone from the bar.
- One Song's fit puts the focus card against the sidebar. Add Before and its ghost cards are off the screen to the left.

The ruling: in a window narrower than about 1,000 points (iPad upright, or a narrow window), the sidebar overlays the map, the way Mail and Notes do it upright (`.prominentDetail`). It shows at first launch as now, and picking a place hides it. In landscape, and on the Mac, it stays `.balanced` beside the map. The map then always has the full width it was laid out for. Also fix `MapToolbarRoom`'s measure on its own: whatever the width, it must never draw "S".

**2. Booth, Proven at accessibility sizes: "Saving Up" becomes "S…".** The title shares its line with the key badge, the BPM and five flames, and at AX sizes they leave it one letter (`phone-g05-booth-song-ax.png`). At accessibility sizes, Proven's key, BPM and flames move to a second line under the title, as Could Work's band line does. The title then gets the whole width, on up to two lines. Default sizes stay as they are.

**3. The iPhone Song page's scroll edge: the gold Preview tile shows through ‹.** Scrolled down, the tile slides under the bar's glass. ‹ then sits on a gold blob that reads as a gold, selected button, and "Show in Star Map" ghosts under the title (`phone-s08-song-sections.png`). Give the Song page a hard top edge on iPhone (`.scrollEdgeEffectStyle(.hard, for: .top)`), so content stops at a solid edge under the bar instead of glowing through it.

### Seen and left as they are

- **The set page at AX sizes:** iOS folds Booth and Edit into •••. Booth is one more tap away there, and that's acceptable at these sizes. Don't force it.

### Not covered by this shoot

- **Booth's untried Up Next card:** `-StarhopBoothUpNext YES` chose the proven song, so I haven't seen the trick-first line on that card. The UI test, or a by-hand look, covers it.
- **The iPad sidebar button in a small window,** beside the window controls. It needs hands.
- **The dropped One Song tap** (finding 3): shots can't tap.
- **The Mac by-hand list** above, still waiting for its screen.

## The re-gate, shot 2026-11-18 08:24

**Verdict: the three should-fix items pass. One should-fix is left, in the same place as the first: One Song on iPad held upright with the sidebar showing.** Shot from main at 24eeae9, 16 frames (`build/verify/usability2/regate.txt`, shots and sheets in `shots/regate/`).

- **1, the iPad held upright:** passes for Keys, Links, the Library and the set page.
  - The sidebar comes in at first launch.
  - The map fits the room beside it, with the whole wheel in view.
  - The title hides rather than drawing "S", and the view control stays in the bar.
  - With the sidebar away, Keys and Links show "Star Map" and its counts, One Song shows the song's name, and the ghost cards show three a side with Add Before in view.
  - One thing to know: on iPadOS 26 the "overlay" doesn't dim or cover the map. The map gets a leading inset and lays itself out beside the floating sidebar, which is the right result here.
- **2, Booth at accessibility sizes:** passes. "Saving Up" has the whole width, with its key, BPM and flames on the line under it, in Proven, In the Set and Could Work, on both iPhone and iPad. Default sizes are unchanged.
- **3, the iPhone Song page:** passes. ‹ sits on a hard edge, and the gold tile no longer shows through it.

### Should-fix

**One Song, upright, with the sidebar showing: the canvas is empty, and the view control folds into ».** This is `ipad-r06-ghosts.png`, which is first launch with Afterhours Tram in One Song. The bar holds ‹ ›, •••, Jot, Find, the inspector and », with Keys, Links and One Song inside ». The canvas beside the sidebar has no tree on it. You reach it by tapping Show Sidebar in One Song upright, or by relaunching with the sidebar left open while the map was in One Song.
- **The tree:** One Song fits its tree to the room beside the sidebar, as Keys fits the wheel. The fit runs again when the sidebar comes or goes.
- **The bar:** when it's narrow, ‹ › go before the view control does. History is still in •••, and on a keyboard with ⌘[ and ⌘]. The view control is how you get back to the whole map, so it must never be in ».

### Not covered by this shoot

- **Turning the iPad:** shoot.sh can't turn it. SidebarTests turn it, so their pass covers it.
- **Booth's untried Up Next card, the iPad sidebar button in a small window, and the dropped tap:** as at the gate.

### The Mac set page

On the Mac set page, Booth gets its word too: headphones and "Booth". It's the set page's main action, and finding 6 was that the bare headphones glyph makes you guess. A help tag only shows after you hover. Jot and the inspector stay as glyphs, since both follow the Mac's own conventions.

## One Song beside the sidebar, shot 2026-11-18 09:00

**Pass.** Shot from main at 44b5e02 (7755b2e's fix included), 5 frames (`build/verify/usability2/regate2.txt`, `shots/regate2/`).
- **Upright, with the sidebar showing:**
  - One Song lays out down, as on iPhone, and fits beside the sidebar, both for Afterhours Tram's ghost cards and for Wasted's chain.
  - The ghost cards come two a side, above Add Before and below Add Next, dashed, each with its band.
  - The bar keeps Keys, Links and One Song, and ‹ › have gone to More.
- **Upright, with the sidebar away:**
  - One Song lays out across, with three ghost cards a side.
  - The song's name and artist show in the bar.
- **Keys beside the sidebar:** still passes.

Usability 2 is closed for iPhone and iPad. The Mac set page's Booth word is still unseen, since the Mac is the lead's to shoot.
