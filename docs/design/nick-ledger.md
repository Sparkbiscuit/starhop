# Nick's ledger

Every piece of app feedback Nick has given, as rules a reviewer can check on screen. The Nick pass (`.claude/agents/nick-pass.md`) checks each TestFlight candidate against this page before Nick sees it.

**Every rule traces to Nick's own words:** a message he typed, his TestFlight feedback, or a doc quoting him. A lead's or agent's paraphrase isn't a source; until he confirms it, it goes under "Open questions for Nick".

**Add a line the same day Nick catches something,** whether he says it in chat, in TestFlight feedback or on a call: the rule as something you can see on screen, the area, the date and build, and what enforces it. If a test or script could enforce it, write it and name it here. A rule Nick reverses gets struck through with the date, not deleted.

Sources: his own messages in the session transcripts (2026-11-15 to 2026-12-01), his two TestFlight feedback submissions (build 40), docs/decisions.md, docs/status.md, and the usability passes and art bar where they act on his notes. Dates are Eastern time. "Words" means a rule written down with nothing that fails when it's broken.

The overall question, in his words: the app should work "just exactly the way that it should right under your fingertips". The bar: "beautiful, magical, intentional, functional", and "remember functionality" above all.

## The rules

| # | Rule, as you'd check it on screen | Area | Date (build) | Enforced by |
|---|---|---|---|---|
| N1 | No em or en dashes in any word a user sees. Copy is short, uses contractions, and puts the point first. | wording | 2026-11-16 | script: `Tools/strings/check.py` (dashes, every key approved) |
| N2 | The plain register: names and facts. No line explains what the screen already shows, and nothing sounds like marketing. | wording | 2026-11-17 | words (HANDOFF.md, Words) |
| N4 | The app's own names, the same everywhere: Star Map (never "Network", "map" alone or "sky"), Keys, Links, One Song, Add Songs, Jot a Transition, Show in Star Map. A builder's name on screen is a finding. | wording | 2026-11-17 (143), 2026-11-18 | words (decisions.md, 2026-11-18) |
| N5 | Nothing says "Segue", and a Release build offers no Segue backup import. | wording, import | 2026-11-17 (143) | code (`ImportModel` refuses Segue files in Release); no test |
| N6 | Length credits Apple Music when that's provable, and only then. | Song | 2026-11-16 | test (VoiceOverTests, Song's length credit) |
| N7 | The app is dark everywhere, whatever the system's setting. A light screen, sheet or sidebar next to the night is a finding. | look | 2026-11-17 (143) | code (`preferredColorScheme(.dark)`); a light-appearance shot should match the dark one |
| N8 | One line over a wrap. Names, artists and labels take one line and end in an ellipsis; only a focus card's title and the user's own notes may take two. | layout | 2026-11-16 (65) | words (art-bar.md rule 1); DynamicTypeTests catch overlap only; test for the four 1.1 screens (testPasteNotesReviewLongNames, testSongPageLongNames, testTransitionHeaderLongNames, testJotLongNames: a long name's row is no taller than a short one's below AX1). 2026-12-02: 1.1's whole names slipped it on those screens; restored the same night (decisions.md) |
| N9 | Where two layouts both work, the intentional one: a clean edge over a squeeze, siblings on one line, nothing default-looking left in (system blue, a stock control left unstyled). | look | 2026-11-16 | the art director's gate (art-bar.md) |
| N10 | Nothing looks generic or AI-made. Art, icons and glyphs show a hand and an intent. No DJ clichés: decks, crossfaders, waveforms as mixers, 90s hip-hop styling. | look, icon | 2026-11-15, 2026-11-17 | the art director's gate |
| N41 | No template furniture (the N10 case, made checkable). No coloured rail down the side of anything, no bordered rounded card around every row of a list, no tinted box around every key or fact, no stock gold slab or filled pill as the default button. A list is type and stars on the night, grouped by space. His words, 2026-11-28 16:35, on Booth's store frames: "it looks incredibly stereotypically vibecoded. All of the buttons, all of the boxes, and especially the colored rail on the side. I'm quite shocked and displeased that the art director passed it all the way through, and he needs to take another look at our standards and design guidelines" | look, Booth | 2026-11-28 (store frames) | the art director's gate: art-bar.md rule 16 and the template test, run on the spec and the shots |
| N11 | ~~The app icon is the full-bleed stained-glass hop Nick picked.~~ Replaced 2026-11-29: the icon is One hop, round 4's sand on a sounding plate with the hop in gold ("Round 4 icon 2 is my favorite", icon.md). Any change to it goes to him. | icon | 2026-11-17, 2026-11-29 | words |
| N12 | The Star Map is the headline and the most beautiful screen: at rest a night sky of key-coloured stars, not a chart. A clipped or overlapping label, a blank sky or stars piled in one spot is a finding. | map | 2026-11-17 (143) | the art director's gate |
| N13 | Every song in the Library is in the Star Map, and the Star Map's song count matches the Library's. A song with no key yet sits under "No key yet"; it's never missing. | map | 2026-11-17 (playlist import) | test (EverySongTests) |
| N14 | Show in Star Map, from any way in (the Song page, a Library row's menu or swipe, Go to Song), lands on that song's star, selected with its nameplate, the whole wheel and the tab bar in view. It works the same while a song plays. | map, interaction | 2026-11-16 (40), 2026-11-17 | test (ShowOnMapTests) |
| N15 | The map's views are one control with words (Keys, Links, One Song), always in view. There's never a second toggle for the same thing. | map, navigation | 2026-11-18 | test (ShowOnMapTests and SprintTests read `starMap.view`) |
| N16 | From any place, the whole Star Map is one tap away (the tab or the sidebar row) and you can see how to get there. | navigation | 2026-11-16 (40) | test (JotAnywhereTests, `starhop://map`), partly |
| N17 | Keys lays every song round the Camelot wheel in its key's colour, and a first launch opens on it. | map | 2026-11-17 (143) | words (decisions.md, 2026-11-17) |
| N18 | In Links you can drag a star, and it stays where you put it. | map | 2026-11-17 (143) | shots only (`-StarhopNetworkDrag`) |
| N19 | One Song: no line label overlaps another label or a card, and the tree uses the room it has. | map | 2026-11-17 (143) | none |
| N20 | A jotted idea shows on the map at once as a dashed line, solid once tried, and the map's tip says what dashed means. | map, Jot | 2026-11-17 (143) | words (usability-2.md, 4) |
| N21 | Find a Path: any two songs give a route; Another Path gives a different one; Songs Between can be set. | Find a Path | 2026-11-17 (143) | test (RouteFinderTests, SprintTests.testFindAPath) |
| N22 | A newcomer can answer from the screen alone: which view am I in, where will this tap take me, what does Back do, how do I add songs, where are my new songs. | navigation | 2026-11-18 | the art director's usability gate (usability-1.md, usability-2.md) |
| N23 | One meaning per tap. A song in a list opens its page; a song on the map moves the map; › opens a page; a transition opens a sheet; Back only goes back a screen. | interaction, iPhone | 2026-11-18 | words (navigation.md); ShowOnMapTests in part |
| N24 | Every tap visibly does something at once. If work carries on after, the screen says so. A tap that seems to do nothing is a finding even when it worked. | interaction | 2026-11-17 (playlist import) | none |
| N25 | Nothing hides behind another button. Adding songs is a place (Add Songs in the sidebar, a row in the iPhone Library), and the pencil means Jot and only Jot. | navigation, Mac | 2026-11-18 | test (SidebarTests, in part) |
| N26 | On iPad and the Mac the sidebar is places, and each name means what it says. No toggle where a place belongs; never cluttered and sparse at once. | navigation, iPad, Mac | 2026-11-17 (143) | words (navigation.md) |
| N27 | On iPad the sidebar is one tap away from every root, upright and in landscape. | iPad | 2026-11-18 (from his note on comprehension) | test (SidebarTests) |
| N28 | ~~No onboarding explains a button. One concept tip at most; a button that needs a tip is the wrong button.~~ **Amended 2026-12-09 (Nick, for 1.2): "We can do tips and we can do a walkthrough if we need to. As long as we actually need to."** A tip or walkthrough has to earn its place: visible doors come first, and a tip covers what a door can't. | onboarding | 2026-11-18, amended 2026-12-09 | words (usability-1.md, 6; docs/plans/1.2.md) |
| N29 | Empty places say what goes there and offer the way in. No screen looks barebones or unfinished. | layout | 2026-11-16 | test (AuditTests.testFirstLaunch), in part |
| N30 | Jotting a transition is frictionless: the pencil in every main toolbar, ⌘N on iPad and the Mac, two songs and Save in seconds without losing your place. Typing "A > B" fills both songs. | Jot | 2026-11-17 (143) | test (JotAnywhereTests, NotesParserTests) |
| N31 | From the Library and from Jot you can search Apple Music's catalog and add a song in a tap. | import, Library | 2026-11-17 (143) | none |
| N32 | Apple Music playlists come in from Add Songs, as songs or as a set. | import | 2026-11-17 (143) | none |
| N33 | Paste Notes takes rough notes and finds the songs in them, as the web did. | import | 2026-11-17 (143) | test (SprintTests.testPasteNotes) |
| N34 | Every way to add songs sits together on Add Songs. Importing never feels like restoring a backup. | import | 2026-11-17 (143) | words (usability-1.md, 5) |
| N35 | While work leaves songs incomplete (finding them in Apple Music, reading BPM and key, reading files), the Library and the Star Map say so with a count, and the line goes when it's done. A song never sits blank with no reason given. | Library, import | 2026-11-17 (playlist import) | test (LibraryProgressTests, FileStatesTests) |
| N36 | Every song shows BPM and key, always in the same place. Unknown is an empty badge or a blank column that keeps its width, never "?". | Library, data | 2026-11-15, 2026-11-17 | test (EverySongTests.testLibraryHasNoQuestionMarks) |
| N37 | A real-size import (hundreds of songs from an Apple Music playlist, on the Mac too) fills in artwork, previews, BPM and key, not only the 32-song seed. | import, Mac | 2026-11-17 (playlist import) | test (CatalogBackfillTests); the real size is a hand check |
| N38 | Key, BPM and Energy can each be corrected on the Song page in a tap, with Use the Estimate to go back. An estimate a DJ would call plainly wrong is a finding. | Song, data | 2026-11-17 (143) | none |
| N39 | Starhop plans; it never mixes. No decks, beatmatching, crossfades or audio export anywhere. | look | 2026-11-15 | words |
| N40 | The Mac is a Mac app, not a phone app in a window: every feature reachable from the sidebar, the toolbar and the menus, in the app's night and gold. | Mac | 2026-11-17 (143) | words (art-bar.md rule 12) |
| N42 | The rating is one star, lit a point at a time, in star gold (rating-mark.md, D), and the only star that means anything: a favourite is a heart, never gold (rating-mark.md, 2026-12-01). No flames anywhere: "quite AI/vibecode-coded everywhere they appear". No tally: it "doesn't read as much of anything except weird little vertical lines". | look | 2026-12-01 (the social cut's preview; in the app from 1.0.1) | the art director's gate; none in code yet (a check that no flame symbol is left in App/ would catch a return) |
| N43 | Booth has no arc for Mixed In and no quoted note under Up Next. On the social cut's Booth frame: it "looks pretty AI, especially the Mixed In part at the bottom and the caption under Glasshouse". Booth v3.1 answers it: Mixed In is a crossfader, the note is set in italics as typed. | Booth | 2026-11-30 (the social cut's second render) | the art director's gate (booth.md) |
| N44 | No emblems. A radially symmetric ring of stars with a gold star at its crown "reads as almost a religious symbol" (of the Yearly art and the Rose Window icon). Break the symmetry: a wheel at an angle, a route that comes round off-centre, gold as a point on a route. | icon, look | 2026-11-28 | the art director's gate |

**43 rules** (N3 was withdrawn: see "Open questions for Nick"). **By area** (a rule with two areas counts in each): map 8, import 7, look 7, navigation 5, wording 4, Mac 4, interaction 3, Library 3, icon 3, Booth 2, layout 2, iPad 2, data 2, Jot 2, Song 2, iPhone 1, onboarding 1, Find a Path 1.

## Kept: don't undo these

Nick liked these. A change that undoes one is a finding.

- **Artists on one line** on the focus card: "It feels a lot nicer and more intentional than the multi-line thing" (2026-11-16).
- **The playlist import's fill-in animation:** "The animation for that is fantastic" (2026-11-18, build 395).
- **Usability pass 1's model** (one view control in words, Add Songs as a place, Back that only goes back): "The app makes significantly more sense" (2026-11-18, build 395).
- **Small touches that are only Starhop's** (he called out the star toggle on iPhone, since replaced): keep the hop glyph meaning the Star Map and nothing else.

## What gets past us

The kinds of things Nick has caught that the tests, the gates and the agents didn't. Look hardest here.

1. **What he does before the tap.** The freeze needed a song playing and a scrolled list whose tab bar had shrunk. Shots and tests launch straight into a screen with flags; Nick plays a song, scrolls, then goes somewhere. Arrive the way he does.
2. **A tap that seems to do nothing.** Show on Map "did nothing" on an unlinked song, and a fresh import "had no idea" about 240 songs: the code worked, but nothing on screen said so. Ask what a person sees in the second after each tap.
3. **Real size and fresh data.** The 32-song seed has every value filled in. Nick's 240-song playlist came in bare on the Mac. Look at songs with nothing yet: no key, no art, no preview, still reading.
4. **Understanding, not looks.** Three map views behind two toggles and two kinds of Back each passed the visual gate. The builders knew the model; a newcomer doesn't. Read every screen as someone who has never seen Starhop.
5. **Builders' words.** "Network", "Map", "Constellations", "Segue" all made it to the screen because they were the code's names. Check every word against N4.
6. **The Mac.** It's shot least (its screen was locked for whole nights), it shares a sandbox with the TestFlight app, and it shipped a launch crash in build 245 that no simulator could show. Nick found adding songs hidden behind a chevron there. He uses it; give it real attention whenever a change can reach it.
7. **What a DJ hears.** Energy came out a few points off on songs he knows: the analyzer agreed with its own tests, but a DJ knows the songs. Ask whether a value or a suggestion is plausible, not only whether it's drawn right.
8. **The look as a whole.** Booth passed gate after gate on details (truncation, contrast, key clashes) while every row was a bordered card with a coloured rail. Nick saw a template in one glance. Before any detail, look at the whole frame and ask whether it could be anyone's AI-built app.

## Open questions for Nick

Things a reviewer noticed that no rule of his covers yet. Ask him; each becomes a rule, or a line under "Kept", from his answer.

- **The key code with its name under it.** Resolved 2026-11-24: Nick said "Your call". Decision: the Song page keeps both, with the chosen notation large and the other quiet; the sky's star hub shows only the code. (Was N3, withdrawn: written from a lead's brief that turned Nick's description of the screen into a complaint. He described it; he didn't flag it.)
