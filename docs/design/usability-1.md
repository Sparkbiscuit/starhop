# Usability pass 1

**Verdict: the app has three ways to look at the map, two kinds of Back, one button that means two things, and a sky that hides most of a new library. A newcomer can't build a picture of where a tap will take them.** Six changes fix most of it, and all six fit in window 3. The redesign is ranked below in build order.

This is the first pass, not the last. It's about being understood, not about polish.

What I walked:
- **iPhone 17 Pro and iPad**, from main at d80af07: `build/verify/usability/walk/` (routes in `build/verify/usability/walk.txt`).
- **The Mac**, from the lead's frames: `shots/usability-mac/`. These were the sky, the tree on an unlinked song, Go to Song, the Library with sets, and Booth restored at launch.

## What the HIG says that we lean on

I read these pages in full: Tab bars, Sidebars, Split views, Toolbars, Modality, Navigation and search, and Onboarding. These are the lines this pass rests on:

- **Tab bars are for navigation, not actions.** "Use a tab bar to support navigation, not to provide actions." Each tab keeps its own stack, and switching tabs never surprises you with a different place.
- **Back means the hierarchy.** The back button returns to the previous screen in the navigation stack. Don't give it a second meaning.
- **Push for hierarchy, present for tasks.** A modal is "a separate, dedicated mode" for a self-contained task (editing, creating, choosing), and should be easy to leave. Use it when people "need to perform a distinct task", not to move between places.
- **Toolbars:** "Use a segmented control" or a similar control "to switch between views" of the same content. A toolbar item's glyph should say what it does, not where you'll end up. Prefer a text label where a symbol is ambiguous.
- **Sidebars:** each row is a place. On macOS, sidebar icons use the app's accent colour by default. That means my earlier Mac ruling (c), ink2 glyphs, was wrong; see change 5.
- **Split views:** the sidebar shows where you are; the content follows the selection.
- **Navigation and search:** search should be easy to find where people expect it, and results should open the thing found.
- **Onboarding:** "Teach through interactivity"; keep it brief; "Avoid using onboarding to explain the UI", since a clear interface shouldn't need it. Prefer brief, in-context tips at the moment they matter (TipKit), and never more than a few.

## The walk, as a new user

**First launch (iPhone 01).** This is good. "Your transitions, mapped." with Jot a Transition as the one gold fill, then Apple Music, Paste Notes and Import a File. It's the only screen where all the ways to add songs sit together. Once you've used one, they vanish into a menu you can't see.

**The sky (iPhone 02 to 04, iPad 02, Mac 1).**
- You see a beautiful wheel. You don't know that the stars are songs, that lines are transitions, or that colour is key. Nothing on screen says so.
- **The title capsule** ("brand…⌄", with art) looks like a menu for this screen's title. It's actually search, and it names a song the sky isn't even showing.
- **The trailing button** is a network glyph. Tap it and the sky becomes a vertical stack of cards, and the button turns into the hop glyph.
- **The floating capsule** at the bottom also uses the hop glyph, for Constellations. That makes three hop glyphs in one screen with three meanings: the Star Map tab, "go to the sky", and Constellations.
- **The sky hides songs.** The Library says 32 songs; the iPad sky says "23 songs, 14 transitions" and the Mac sky says 28. Nick's 240 new songs don't appear at all.

**The tree (iPhone 06 and 07, iPad 06, Mac 3).**
- Here the "map" is a column of cards around one song. Nothing tells you it's the same data from closer in.
- **Back** (iPad and Mac only, top leading) walks your focus history, not the screens you came through. On iPhone the leading slot is Add, so the ways back differ by device.
- **An unlinked song** is one lonely card with Add Before and Add Next. This is where Show on Map lands, so it reads as "nothing happened" (Mac 3).

**Go to Song (iPhone 08, Mac 8).** A full sheet on iPhone and a popover on the Mac. Picking a song selects its star in the sky but refocuses the tree, so where you end up depends on a mode you may not know you're in.

**The Library (iPhone 09, Mac 9).** It's clear, and reads like Music.
- After an import, every new row shows "?" for key and BPM, with no sign anything is happening (Nick's report).
- **Add** (the pencil, top leading) means Jot on a tap and a menu of four more ways on a long press. On the Mac it's a split button: the pencil plus a ⌄ that holds the ways to add songs.

**The Song page (iPhone 10).** It's clear. Show on Map takes you to the Star Map tab and into the tree, whichever view you were in.

**Sets (iPhone 11, Mac 9).** Clear. But "+" here means New Set, while every other tab's top-leading pencil means Jot.

**Booth on the Mac (Mac 10).** The Booth window comes back at launch. A night is over when you end it, so Booth shouldn't be restored. Nick shouldn't open Starhop on a Tuesday and find last Friday's booth.

## Every ambiguous tap

| # | What | Where it goes now | The problem |
|---|---|---|---|
| 1 | Star button (sky ⇄ tree) | Swaps the whole map between sky and tree | Its glyph is the view you'll get, not the one you're in. It's one of three views behind two controls. |
| 2 | Floating capsule | Constellations ⇄ Wheel | It looks like a second "view" control beside the first. Its hop glyph collides with the tab's. |
| 3 | iPhone title capsule | Opens Go to Song (a sheet) | It looks like the screen's title menu, and names a song that may not be on screen. |
| 4 | Go to Song's result | Selects the star in the sky, or refocuses the tree | The result depends on a hidden mode. |
| 5 | Back (iPad and Mac, map) | Focus history | Back usually means the screen you came from. Here it means the song you looked at before. |
| 6 | Back (iPhone pushed pages) | Pops the stack | Fine, but on the map it doesn't exist, and on iPad it means #5. |
| 7 | Add, iPhone | Tap: Jot. Hold: four more ways | Half its meaning is hidden. Adding songs isn't findable. |
| 8 | Add, Mac (pencil plus ⌄) | Pencil: Jot. ⌄: the ways to add songs | Adding songs hides behind a 12pt chevron (Nick's note). |
| 9 | Show on Map | The Star Map tab, in the tree | Nick reads "map" as the sky. On an unlinked song you see one card and think nothing happened. |
| 10 | iPad and Mac title menu ("Star Map ⌄") | View options: arrangement, unlinked songs, Fit, Find a Path | A third home for view options, beside the star button and the capsule. |
| 11 | Sky star tap | Selects; nameplate with › opens the Song page | Good. The model to copy. |
| 12 | Tree card tap | Refocuses on it | Good, but it's the same gesture as a list row, which pushes. |
| 13 | "?" for key and BPM | Nothing | It reads as an error, not "working on it". |
| 14 | Tidy Up | Re-lays pinned stars | Its glyph is `wand.and.stars`. The wand is banned in this app. |

## The redesign, in build order

Each change says which strings it rewords and which are new. Since c39cd49 (docs/decisions.md), wording is decided here and doesn't wait for Nick.

### 1. One control for the map's three views

**The model:** the Star Map is one map you can look at three ways, from far to near. Photos' Years, Months, Days is the precedent: one segmented control, always visible, with text labels.

| Segment | What it is today | What it shows |
|---|---|---|
| **Keys** | the sky, Wheel | every song, placed by key around the wheel |
| **Links** | the sky, Constellations | every song, placed near what it mixes with |
| **One Song** | the tree | the selected song with what comes before and after |

- **One control.** A three-segment, text-labelled `Picker(.segmented)`.
  - **iPhone:** where the floating capsule sits now, bottom centre above the tab bar, in the same glass.
  - **iPad and Mac:** in the toolbar's principal place.
- **Remove** the star button, the floating two-glyph capsule, and the arrangement from More and the title menu.
- **One Song shows the selected song.** In Keys or Links, a selected star is the song One Song will open on. With nothing selected, it's the last focus, as now.
- **The Mac View menu** gets "Keys", "Links" and "One Song" as a picker, with ⌥⌘1 to ⌥⌘3 (⌘1 to ⌘4 are the places).
- **The hop glyph** means the Star Map, and nothing else: the tab, the sidebar row, the app. It never appears on a button that changes the view.
- **Names: "Keys · Links · One Song".** Plain words a DJ reads in a second. "Wheel · Constellations" kept the world's names, but "Constellations" makes a newcomer ask what a constellation is. Settled; it's three words where today there are three glyphs.
- **Strings:**
  - **Rewords (settled):** "Constellations" → "Links"; "Wheel" → "Keys".
  - **New:** "One Song"; the picker's label "View".
- **Default:** Keys the first time (today's Wheel default), then remembered per window as now (`@SceneStorage`). Until a window picks a view, the sky opens on Links while no song has a key yet, so a first jot's line shows (first-use walk, 2026-11-24).

### 2. The sky shows every song, and a song without a key still has a place

**Every song, by default.** Today's "Show Unlinked Songs" is on by default, and stays in More for anyone who wants it off. The title's count matches the Library's ("32 songs, 14 transitions"), so they agree.

**An unlinked song** (in your library, no transitions yet):
- a smaller star (70% of a linked one's size) at 60% opacity, in its key colour;
- no label until it's selected, hovered or zoomed in; the same as today's "All" render, made the default;
- in Keys, it sits in its key's sector, nearer the rim than the linked stars;
- in Links, the unlinked stars ring the constellations in a loose outer belt, grouped by key.

**A song with no key yet:**
- **In Keys:** it sits in a small cluster below the wheel's 6 o'clock, under a caption in `ink2`: "No key yet". The stars are `ink3`, neutral, with no key colour, since we don't know one.
- **In Links:** it sits in the outer belt in `ink3`.
- **When the backfill finds a key,** the star moves once to its key's place, 0.4s ease out. With Reduce Motion, it crossfades. Nothing moves at rest; this is a change of data, like a new transition.
- **While keys are being found,** one line sits above the view control, in `ink2` caption, in the words the Library's subtitle already uses (c0f5e39): "Reading BPM and key, 37 of 240", or "Finding 240 in Apple Music" before that. Same model, same words. It goes when the count reaches zero. No spinner on every star.
- **Some never get a key** (no preview, nothing to analyse). They stay in the cluster. Under the caption, when every remaining song is one that failed, the line becomes: "3 songs have no key. Set one on the song's page." The Song page's key tile then offers a key picker, if one exists; if not, that line is a follow-up.

**Never "?".** A missing key is an empty key badge: the badge's shape filled in `surface2`, with nothing inside and no outline (a 1pt `ink3` one in Increase Contrast). Since 2026-11-24: hollow with an outline, it read as a checkbox. Never dashed: art bar rule 11 keeps dashes for buttons and drop targets. A missing BPM is blank, with its 44pt column kept so rows still line up.
- While a song is waiting to be analysed, the badge holds a small `ProgressView` in `ink3`.
- This applies everywhere `KeyBadge` and `BPMText` draw, including Booth (`BoothStyle.swift:106`).
- `TransitionFacts`' "?" (a relation with an unknown end) shows "Unknown" in `ink2` (art bar rule 15). That's a new string for an existing case; the value was never a word.
- **Strings:**
  - **New:** "No key yet", "%lld songs have no key. Set one on the song's page.", "Unknown".
  - VoiceOver keeps the existing "key unknown" wording.

### 3. "Show in Star Map", and where it lands

**Name:** "Show in Star Map". "Map" alone is what confused Nick, and Star Map is the tab's name, so it says where you'll go. **Rewords (settled):** "Show on Map" → "Show in Star Map".

**Where it lands:**
1. It switches to the Star Map (tab or sidebar row).
2. It stays in Keys or Links, whichever the window last used. From One Song, it goes to Links.
3. The star is selected, with its nameplate, and the camera centres on it: `reveal` for the sky, not for the tree.
4. If "Show Unlinked Songs" is off and the song is unlinked, it turns it on. If the song has no key yet, it's selected in the "No key yet" cluster. Either way, you always see your star.

From there, the One Song segment opens on it. That's one tap, and you can see why.

Go to Song lands the same way: it selects in the sky, and refocuses in One Song. The rule is now visible, because the segment shows which view you're in.

### 4. One meaning per tap, and one meaning per Back (iPhone)

**The rules.** They go in `navigation.md` so every new screen follows them.
- **A song in a list** (Library, Sets, a set, a Song page's sections, search results) **pushes its Song page.** Always.
- **A song on the map** (a star or a card) **moves the map:** a tap selects a star, or centres a card. Its nameplate, or the focus card's title row, carries a **›** that pushes the Song page. The **›** means "open this page" everywhere.
- **A transition** (a line, a transition row, Jot) **opens as a sheet,** because it's an editing task. Find a Path, Paste Notes, Import and the Apple Music picker are tasks too: sheets.
- **Navigation never opens a sheet,** except Go to Song, which is a search over the map you're on.

**Back:**
- **The top-leading ‹ only ever pops the stack** (HIG). On the map's root there is none.
- **No focus-history Back on iPhone.** In One Song, the song you came from is always a neighbour card, because you got here by tapping it. It's one tap back, and you can see it.
- **On iPad and the Mac,** keep Back and Forward (⌘[ and ⌘]) for focus history in One Song only, where the web-browser meaning holds. Their help tags read "Back to Wasted" and "Forward to Ritual". **New strings:** "Back to %@", "Forward to %@".

**The map's toolbar on iPhone:**
- **Leading:** the pencil, Jot only (see 5).
- **Principal:** the plain title "Star Map". The capsule goes.
- **Trailing:** a magnifier for Go to Song, then More. More holds Show Unlinked Songs, Fit, Tidy Up, and Find a Path first, with a divider. The star button goes (see 1).

**Find a Path** also goes on the selected star's nameplate, as "Path From Here", since that's where you think of it. **New string:** "Path From Here".

### 5. Adding songs is a place: "Add Songs"

**Mac and iPad sidebar.** "Add Songs" goes back in as a place, under Ideas, with `plus.circle` as its glyph.
- `AppSection.importing` and `ImportScreen` already exist. Widen the screen to all the ways in, as big rows in one column:
  - Jot a Transition, the gold fill, first: it's the most common way songs arrive;
  - Add from Apple Music…;
  - Paste Notes…;
  - Import a File… (with the drop zone);
  - Import from djay (Mac).
- **While an import runs,** the row shows a progress count on its trailing edge ("218"), and the page shows the same progress line at the top.
- **⌘N** stays Jot; the File menu keeps every way in, as now.

**The toolbar pencil is Jot, and only Jot,** on every device. The Mac's split ⌄ and the iPhone's long-press menu go.

**On iPhone,** the Library gets an "Add Songs" row above Ideas, the same row style. It pushes the same page. The map's empty state (which already lists the ways) stays as is.

**Sidebar glyphs take the accent colour** (gold, the app's tint), as the macOS HIG says. That revises whole-app Mac ruling (c). Selection stays the system's.

**Sets keeps its "+"** for New Set. It's in the trailing slot, not leading, so it isn't the pencil's twin.

**Strings:**
- **New:** "Add Songs" (the place and the row).
- The rows reuse the existing "Jot a Transition", "Add from Apple Music…", "Paste Notes…", "Import a File…" and "Import from djay".

### 6. Onboarding: no flow, three concepts

No tour, and no tips on buttons. If a button needs a tip, the button is wrong, and 1 to 5 fix those.

**What a newcomer can't learn by looking** is what the map *means*. That's one TipKit tip on the Star Map, shown the first time it has at least three stars, anchored to the view control's top edge:
- **"Each star is a song"**
- "Lines are transitions you've played. Colour is the song's key. Tap a star to see where it leads."
- It's dismissed by its ✕ or by tapping any star, and never shown again.

**The first-launch empty state stays.** It's already the right shape: one sentence of purpose, then the ways in.

**Strings:** **New:** the tip's title and body above.

### 7. Smaller, any time

- **Tidy Up's glyph:** `wand.and.stars` → `circle.grid.cross`. The wand is banned in this app.
- **Booth on the Mac:** don't restore its window at launch (`.restorationBehavior(.disabled)` on its `Window`).
- **The iPad and Mac title menu goes.** Its items are in More, the same as on iPhone, so there's one home for view options on every device.
- **Later, not tonight:** an unlinked song in One Song shows Mix check's "Could Work" songs as ghost cards beside Add Before and Add Next, so a lonely card has somewhere to go.

### 8. The Mac menus follow the same model

These rulings come from the lead's menu list (main at d80af07).

- **View:**
  - Replace "All Songs", "Wheel" and "Constellations" with the view picker: "Keys" ⌥⌘1, "Links" ⌥⌘2, "One Song" ⌥⌘3, checked like any picker.
  - Under it, "Show Unlinked Songs" as a checked toggle. It's the existing string, the same one More uses, so the menu and More say the same thing.
  - Tidy Up, Zoom In, Zoom Out, Fit Map and Booth stay.
- **Go:**
  - "Show Tree ⌘↓" and "Show Star Map ⌘↑" go: they were the star button in menu form.
  - Keep ⌘↓ and ⌘↑ as extra shortcuts on the View picker. ⌘↓ means One Song on the selected song; ⌘↑ means back to the last sky view (Keys or Links). That way the muscle memory still works.
  - Back, Forward and Go to Song… stay.
- **Song:**
  - "Show on Map" becomes "Show in Star Map" (3).
  - "Show in Tree" goes. Having both is half of Nick's confusion. Show in Star Map selects the star, and ⌘↓ opens One Song on it.
- **File:**
  - Add "Import from djay…" (Mac), so File holds every way in, the same set as the Add Songs page.
  - Order them as on that page: Jot a Transition, Add from Apple Music…, Paste Notes…, Import a File…, Import from djay…, then a divider and New Window, New Set, New Chain.
- **The pencil's help tag (`navAddHelp`)** becomes "Jot a Transition", since the pencil is only that now. That's an existing string reused, not a reword.
- **Accessibility:** the star button's label "Show Star Map" goes with the button.

## Build order for window 3

| Order | Change | Size | Rewords strings? |
|---|---|---|---|
| 1 | One view control, three segments (1) | M | Yes: Constellations, Wheel |
| 2 | Sky shows every song; unlinked and keyless placement; counts agree (2) | M | No, new strings |
| 3 | No "?": empty badge, blank BPM, waiting spinner (2) | S | No, new strings |
| 4 | Show in Star Map lands on the sky, selected (3) | S | Yes: Show on Map |
| 5 | Pencil is Jot only; Add Songs place and row; accent sidebar glyphs (5) | M | No, new strings |
| 6 | iPhone map toolbar: plain title, magnifier, no star button, no focus Back (4) | S | No |
| 7 | Path From Here on the nameplate; Back to %@ help tags (4) | S | No, new strings |
| 8 | The one concept tip (6) | S | No, new strings |
| 9 | Tidy Up glyph, Booth restoration, title menu out (7) | S | No |
| 10 | Mac menus: View picker, Go and Song trimmed, File complete (8) | S | No (removes "Show in Tree") |

If time runs short, 1 to 4 are the ones Nick will feel. They answer his three notes: the three permutations, the phone's opacity, and the 240 songs he couldn't see.

**The three rewords (settled, being built):**
- "Constellations" → "Links"
- "Wheel" → "Keys"
- "Show on Map" → "Show in Star Map"

## The gate

I'll shoot the same walk after the build (`build/verify/usability/walk.txt`, re-pointed). The pass is that a person who has never seen Starhop can answer these from the screen alone:
- Which view am I in?
- Where will this tap take me?
- What does Back do?
- How do I add songs?
- Where are my new songs?
