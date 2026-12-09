# Doors (1.2: A2 Add a Song, A3 Make a Set afterwards, A7 the visible-doors audit)

**For 1.2.** Written 2026-12-09 by the art director, from docs/plans/1.2.md and docs/design/1.2-art-director.md. Art director's calls; Nick may overrule. Nothing is built until Nick has seen the plan. Booth's own doors are in booth-door.md.

**The rule (new, for art-bar.md once 1.2 ships):** every core verb has a visible door where its object is, and a menu is never its only door. The core verbs are Jot, Add, Booth, Find a Path, Check a Pair, Add to Set, Make a Set, Share, Rate and Later. Upkeep verbs (Sort, Tempo Range, Back Up Library, Show Welcome) may live in menus alone.

## A2. Add a Song

**Where:**
- **Add Songs' first row,** on every device: the `plus.magnifyingglass` glyph, "Add a Song…", and under it "Search Apple Music for one song." It sits above Add from Apple Music.
- **Onboarding page 4's list,** in the order onboarding.md's 1.2 question sets: first for "I'm just starting", second otherwise.
- **The deep link** `starhop://add-song`.

**The sheet:** "Add a Song" as the title, Done trailing, and the search field focused with the keyboard up. It's Jot's search, alone.
- **Results** list Apple Music songs as Jot's do (art, title, artists, "Apple Music"). A song already in the library reads "In your library", with no button.
- **Each new song's row ends in "Add":** a text button in `starGold`, 17pt semibold, with no fill (N41). A tap turns it into "Added" in `ink2` with a checkmark, at once (N24). The sheet stays open, so a second song is one more search. Done closes it.
- **Last row:** "Add “%@” as typed", for a song the catalog doesn't have, which is saved as a typed song (title and artist as written). With no Apple Music access, this is the only row, and under the field a line reads "Apple Music is off, so songs come in as typed."
- **After Done,** the Library shows the new songs at the top of Recently Added, and the Star Map shows them at once (N13), under "No key yet" until read.

**Jot doesn't change** (N30): it's two songs and Save. The walk's fix is separate (A8): Jot asks before it throws away what you typed ("Discard this transition?", with Discard and Keep Editing).

## A3. Make a Set afterwards

**The Sets list's New menu** (the `plus` in Sets' bar) gets three items under New Set and New Chain, after a divider:
- "From a Playlist…" opens Add from Apple Music's playlist picker.
- "From a Screenshot…" opens Read Screenshots.
- "From Notes…" opens Paste Notes.

Each opens its import with **Make a set from these songs already on**. A playlist whose songs are all in the library comes back as a set alone: the review shows them "In library", and Import makes the set. Free's one-set limit asks as it does now ("Make your second set.").

**The empty Sets list** (N29; t2-one-song-07): under "No sets yet" and its line, the three ways sit as text rows under New Set, in `starGold`, with no fill, so the empty place offers every way in.

**The Library's selection:**
- **On iPhone,** Select in the Library's bar (`checkmark.circle`) puts rows into selection. The bottom bar offers **Make a Set** and **Add to Set…**.
- **On iPad and the Mac,** the same appears in the table's selection menu and context menu.
- **Make a Set** makes "Untitled Set" in the order selected and opens it with the title ready to rename, as New Set does.
- Each selected row shows its number (1, 2, 3, …) in `starGold` where the checkmark sits, so the order is visible before the set exists.

**The Add to Set picker** (walk 6; t5-set-02, A to Z with no order):
- It's sorted Recently Added first. The newest import's songs sit under a header naming it ("Added today", "Added Dec 9"), with **Select All** at the header's trailing edge.
- Picked rows show their number, as above.

## A7. The visible-doors audit

Each core verb, its object, its doors today, and what 1.2 adds. A "passes" verb changes nothing.

| Verb | Object | Doors today | 1.2 adds |
|---|---|---|---|
| Jot | two songs | The pencil in every main toolbar, ⌘N, the widgets, the quick action, the Action button | Passes. Jot asks before discarding (A8) |
| Add a song | one song | Jot's "Add “…”" row (hidden in a two-song sheet), Paste Notes with one line | Add a Song (A2) |
| Add songs | many songs | Add Songs (the iPhone Library's row, the sidebar), onboarding page 4 | The empty Star Map points to Add Songs ("Bring your songs" › Add Songs) instead of a third copy of the five rows |
| Booth | a song or a set | The set page's bar, Start Booth Here in menus, the quick action, the widget | The slot and the sidebar row (booth-door.md). The song page's bar: a Booth button |
| Find a Path | two songs | The Star Map's ⋯ › Find a Path…, the nameplate's Path From Here, Booth's Request | Passes. The nameplate is the visible door |
| Check a Pair | two songs | Only through a transition's share sheet | The Library row's menu and the song page's ⋯ › Check a Pair…. Pick a second song, and the mix check's verdict shows (the Try Next row's line), with Jot It and Share (the pair card). Plus the deep link `starhop://check` |
| Add to Set | a song | The song's More menu, the set page's Add Songs | The song page's bar: an Add to Set button (`text.badge.plus`) |
| Make a Set | songs | The import's switch | A3: the Sets New menu, the empty Sets list, the Library's selection |
| Share a set | a set | The title menu › Share › six formats (t9-share-02) | The set page's bar gets the share glyph. It opens the share card first, with the formats under it |
| Share a transition | a pair | The transition page's share glyph: slow, a blank thumbnail, "Will these mix?" even when rated and Played (t9-share-05) | It answers at once, with the card's thumbnail drawn before the sheet opens. A rated, Played pair's card leads with its stars and "Played", not the question |
| Share this week | the week's mixes | The Library's ⋯ menu only (t6-booth-02) | A Library row under Ideas, when the week saved three or more mixes: "This week: 6 new mixes" ›, opening the week card |
| Share My Sky | your sky | (new) | The reveal, and the Star Map's ⋯ (reveal.md) |
| Share Tonight | a night | (new) | The End sheet, and the night's row in Recent Nights (share-tonight.md) |
| Rate | a transition | The star on the transition page ("How It Went"), and Jot's star, which is unlabelled, and a tap on its centre does nothing (walk 8) | Jot's star gets "How it went" over it. A tap on its centre rates one point |
| Later | a song in Booth | (new) | booth-door.md, A4 |
| Redeem Code | a code | The Library's ⋯, the plans sheet | Settings, and About's plan section |

**Terms explain themselves** (walk 7): a tap on Diagonal, Clash, Same key, Relative, Key ±n, Idea, Heard, Tested, Played, Chain, Needs a trick or Should work, wherever it appears, shows one line in a popover.
- "Diagonal: one step round the wheel and across, A to B."
- "Clash: keys that fight; a cut or an echo out hides it."
- "Idea: a mix you haven't tried."
- "Heard: you've listened to it. Tested: you've tried it. Played: you've played it out."
- "Chain: songs linked one after another, without a set's plan."
- "Needs a trick: it can work, with a pitch, a filter or a cut."

It's the app's own glossary, at the word, on a tap. That makes it a door, so it needs no tip (N28 as amended: doors first, a tip only where a door can't reach).

**Paste Notes' help** (N42; t2-one-song-09) reads "Emoji or stars after a line rate it." in place of "Each 🔥 rates the link." Flames still parse.

## Strings (new)

"Add a Song…" · "Search Apple Music for one song." · "Add a Song" · "Add" · "Added" · "In your library" · "Add “%@” as typed" · "Apple Music is off, so songs come in as typed." · "Discard this transition?" · "Discard" · "Keep Editing" · "From a Playlist…" · "From a Screenshot…" · "From Notes…" · "Make a Set" · "Add to Set…" · "Select" · "Select All" · "Added today" · "Added %@" · "Check a Pair…" · "Jot It" · "This week: %lld new mixes" · "How it went" · the glossary lines above · "Emoji or stars after a line rate it."

## Shots

Phone at Large and AX3, and iPad landscape:
- Add Songs with Add a Song first, the sheet searching, Added, and the typed row.
- The Sets New menu, and the empty Sets list with its three rows.
- The Library selecting with numbers, and the Add to Set picker with "Added today" and Select All.
- The song page's bar.
- Check a Pair's verdict.
- The set page's share card first.
- A rated pair's card.
- The Library's "This week" row.
- A term's popover.
- Jot's labelled star.
- Jot's discard question.
