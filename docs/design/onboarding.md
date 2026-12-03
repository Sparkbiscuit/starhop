# Onboarding

The first run, on iPhone, iPad, the Mac and the iPhone Duo. Written 2026-11-28 for track A2 (branch `m3-onboarding`) to build tonight. Sources: docs/spec/product.md, Flows, First run; docs/spec/design.md, Copy; the first-use walk (desk/2026-11-24-first-use-walk.md), which found the first minute had nothing on the map to learn from. The plans screen it ends on is [plans-screen.md](plans-screen.md).

## The idea

Show a real map before asking for anything. Three pages teach what Starhop is on a small sample sky drawn by the real Star Map renderer: a star is a song, a line is a mix you've played, a path is the way to a request, and every star has a key and a BPM. The fourth page asks for the DJ's own songs. The sample then leaves, the DJ's own sky arrives, and the plans screen follows once.

It isn't a tour of controls. No coach marks or arrows, and nothing on these pages needs to be remembered to use the app.

## Decisions

Art director's calls; Nick may overrule.
- **No separate "Connect Apple Music" step.** Product.md's flow had one. Apple Music access is asked for when the DJ picks Add from Apple Music, as it is today, because a permission makes sense when the DJ can see why it's needed (HIG, Requesting permission). A DJ who starts from notes is never asked.
- **The sample sky is the store's demo library.** It's the same fictional songs as the store screenshots (docs/marketing/store/visual-system.md), cut to 18 songs. They exist only inside onboarding, never in the DJ's library.
- **Map, path and keys, not map, transition and Booth.** Product.md listed a transition and Booth. The spec's three drafts are the map, the request and BPM and key, and a request is what Booth is for, so page 2 carries Booth's idea without its screen.
- **Bring has no gold button.** Notes, a playlist and a file are equal ways in, and the right one depends on the DJ. Pages 1 to 3 have the gold Continue; page 4's choice is the action.

## The pages

| # | Title | Line | The sky | Teaches |
|---|---|---|---|---|
| 1 | Your transitions, mapped. | Each star is a song. Each line is a mix you've played. | Links. The stars come in, then the lines draw on. | The map's nouns: star, line. |
| 2 | Find the way to any request. | From what's playing to what they asked for, through mixes you know. | Same sky. A route lights gold, hop by hop, from Now to Request. | Paths, and why saving transitions pays. |
| 3 | Every song gets its BPM and key. | Read from each song's preview or music file, and yours to correct. | The sky morphs to Keys. Three nameplates show a key badge and a BPM. | The Keys view; BPM and key come for free. |
| 4 | Bring your songs. | Start from your notes, a playlist or a file. You can add more any time. | The sample fades to 25% and drifts apart. | Where songs come from, and that it can wait. |

### The sky

One `OnboardingSky` sits behind all four pages and never reloads. The pages change over it; the sky changes with them.
- **Real renderer.** `StarMapCanvas` on its own `NetworkModel`, over a `LibraryModel(database: try StarhopDatabase.inMemory())` with the sample restored into it (`BackupImporter`). It gets its own `PreviewPlayer` that plays nothing, and its own `AppModel` if the canvas needs one. Hit testing is off (`.allowsHitTesting(false)`): no taps, pans or zoom. No toolbar, no view control, no nameplate ›.
- **The sample** is `App/Resources/Onboarding/sample.segue.json`, a copy of `Tools/storeshots/demo/onboarding-sample.segue.json` (18 songs, 21 transitions, IDs `demo:<slug>`; made by `make_demo.py`). A2 copies it in and adds it to the target. No artwork, preview URLs or Apple IDs, so nothing loads or plays. Nothing may match, find or analyze these songs either: keep the sample's model away from the backfill, the analyzer and the catalog, or they'll go looking for songs that don't exist.
- **Page 1.** `.constellations`. The stars fade in over 0.6s in order of their link count, most first, 30ms apart. The lines then draw on with `Motion.drawOn` stepping, as after a hop. At 1.4s one star is selected, Tidewater, and its nameplate shows title and artist, beside its star by page 3's rule (the group A gate: on the Mac it sat about 100pt below). The camera fits the chart with 24pt to spare.
- **Page 2.** `setRoute(["demo:tidewater", "demo:paper-lanterns", "demo:night-ferry", "demo:ferris-wheel", "demo:satellite-hearts"])` (changed at the gate on 2026-11-28: the first route crossed itself into a pentagram in the sample's layout; this one runs one way along the bottom of the sky). The route draws as Find a Path's does, in key colours, a hop each 0.35s, the rest of the sky dimming to its route level. Two words mark the end stars, 13pt semibold with no chip (the audit, 2026-11-28): **Now** in ink1 at Tidewater and **Request** in goldText at Satellite Hearts, each on the far side of its star from the star's label (beside it, or slid off its own line, when that side is taken). The label search treats them as obstacles, and every pair of labels in the sky keeps 8pt clear: where two route labels would collide, the later one in the route takes its star's other side. The other stars' names keep off the route's lines. Continue stays the page's one gold fill.
- **Page 3.** Route cleared (`setRoute(nil)`), then `setArrangement(.wheel)`: the real morph. When it settles, three nameplates show at once, on Glasshouse, Satellite Hearts and Kopf hoch, Kiez, spread round the wheel. Each shows the key badge and the BPM in monospaced digits, as the selected star's nameplate does. On every device a nameplate sits beside its star or isn't drawn (its star then keeps its own label); the labels keep clear of the plates. Beside means within 24pt of its star, clear of the stars, the codes and the plates before it, or (where the Wheel has no room that near, as on the phone and the Mac sheet, whose skies are under 500pt wide) straight out from the Wheel's centre past its star's own code, the plate's near edge within 24pt of that code, so star, code and plate read as one line. Two beside their stars beat three in the corners, and one beats two (the audit, 2026-11-28; the group A gate, 2026-11-28; `NetworkModel.plateReach` and `platesOutward`). If none fits, page 3 shows none and the codes carry it, as on the phone (2026-11-29: Glasshouse and Kopf hoch, Kiez are A keys, whose codes sit inside the ring, so nothing lies past the code and the star within 24pt, and Satellite Hearts' plate finds no clear room past its 11B within 24pt; iPad shows two in either orientation). If the canvas can show only one nameplate, show one (Glasshouse) and say so in the report; don't build a second nameplate system.
- **Page 4.** Nameplates go. The stars' alpha falls to 0.25 over 0.6s and the camera eases out 15%, so the sample leaves room. It stays behind the choices as texture, not as content.
- **Going back** plays each step in reverse: page 3 to 2 morphs back to Links and redraws the route.
- **Reduce Motion:** no camera moves, no morph and no draw-on. Each page's sky state crossfades in 0.2s; the route appears whole.
- **VoiceOver:** the sky is one element, `.accessibilityElement()` with a label per page (Strings) and the hidden trait off. Its stars aren't stops.
- **Increase Contrast:** the canvas already handles it; nothing extra.

### Layout

The layout follows the window, never the device idiom (the app-resizability skill; track B's work on the Duo). Three arrangements, by the window's size and the Duo's posture:

**Stacked** (width under 600pt: iPhone, the Duo closed, iPad Slide Over, narrow Mac windows never happen because the Mac uses a sheet):
- The sky fills the top 56% of the window, edge to edge, under the status bar (ignores the top safe area).
- Below it, in a 20pt-margin column: the title (`.title.bold()`, ink1), 10pt, the line (`.body`, ink2), both leading-aligned.
- At the bottom, above the home indicator: the page dots centred, 16pt, then Continue, full width, 50pt tall.
- **Skip** at the top trailing corner over the sky, a plain text button in ink1 with a surface1 glass capsule behind it so it reads over stars. Pages 1 to 3 only.
- At accessibility sizes the sky shrinks to 34% and the words scroll; Continue stays pinned.

**Side by side** (width 600pt or more and height under width: iPad landscape, the Duo open in landscape):
- The sky takes the leading 58%, full height, edge to edge.
- The trailing 42% is nightNavy, with the words and buttons in a column at most 420pt wide, centred vertically, 40pt from the trailing edge.
- Continue is the column's width, not the window's. The page dots sit above it.
- Skip at the top trailing corner of the window.

**Over and under** (width 600pt or more and height at least width: iPad portrait, the Duo open and upright):
- The sky takes the top 55%. The words column below is at most 520pt wide, centred, leading-aligned text.

**Tabletop** (the Duo half open, when track B's posture signal says so):
- The sky fills the upper screen. The words and buttons fill the lower one, which the hand reaches. Nothing sits across the fold: the hinge's rect comes from B's API, and the split is there, not at 50%.
- If B hasn't merged when A2 builds this, fall back to Stacked and leave a `// Tabletop: B` marker; I'll gate it with B's shots.

**Mac:**
- A sheet on the first window, 760 × 540, not resizable. Side by side: the sky leading 440pt, the column trailing.
- Continue is the default button (Return). Back appears on pages 2 to 4, at the column's leading edge, as the word in `ink2` with no fill, like Skip and Not Now (← also works; the group C gate's ruling, 2026-11-29: neither Back nor Not Now is the page's action, and a filled pill is template furniture, art-bar.md 16). Esc is Skip on pages 1 to 3 and Not Now on page 4.
- No page dots; the Back and Continue pair says where you are. The sheet has no close button; Skip and Not Now are the ways out.
- A touch Mac (track B): pages also swipe, as on iPad.

### Moving between pages

- **iOS:** a horizontal paging scroll (`TabView` with `.page`, index display hidden; draw our own dots so they sit where the layout says). Swipe or Continue. The words slide 24pt and crossfade with `Motion.standard`; the sky does its own step.
- **Page dots:** 4 dots, 7pt, 9pt apart; the current one ink1, the others ink3. Not tappable. VoiceOver reads "Page 2 of 4" from the paging view.
- **Continue:** `.glassProminent`, starGold tint, goldInk "Continue" in `.body.weight(.semibold)`. Pages 1 to 3.
- **Skip** goes straight to page 4, not out: the songs are what the DJ needs either way.

## Page 4: Bring

The title and line, then five rows, then Not Now.

| Row | Glyph | Subtitle | Opens |
|---|---|---|---|
| Jot a Transition | `square.and.pencil` | Start with one mix you know. | Jot |
| Add from Apple Music… | `music.note.list` | A playlist's songs, with BPM and key. | the playlist import (asks for Apple Music access first, as now) |
| Paste Notes… | `note.text` | Lines like "Song A > Song B" become transitions. | Paste Notes |
| Import a File… | `doc` | rekordbox, a CSV, a backup or music files. | the file picker |
| Import from djay (Mac only) | `dial.medium` | Your djay library and what you've played. | the djay import |

- The order is the house order (Jot, Apple Music, Paste Notes, a file, djay), as in File and the empty state.
- **Rows** are the empty state's secondary buttons (surface2, gold glyph) grown to two lines: the title in `.body.weight(.semibold)` ink1, the subtitle in `.subheadline` ink2 under it, 14pt vertical padding, 12pt corners, 8pt apart. The glyph is 22pt wide, centred on the two lines. No chevron.
- **Not Now** under the rows, a plain text button in ink2, centred. It closes onboarding onto the empty map.
- In Stacked the rows scroll if they must; the title stays.
- **Picking a row** closes onboarding and opens that flow over the app, in that order: the cover goes down (0.35s), and the sheet or picker presents once it's gone. The Star Map is the place underneath on every device.
- **Cancelling that flow** (Cancel in its sheet, or the picker dismissed) leaves the DJ on the empty map. Onboarding doesn't come back; the empty state has the same ways in.

## How it ends

1. **Onboarding is done** the moment page 4 is left by any route: a row, Not Now, or Esc. `@AppStorage("onboarding.done") = true`.
2. **The DJ's map arrives.** The import or Jot finishes as it does today: the import review, then Show in Star Map; Jot's save puts the star on the map.
3. **The plans screen comes once,** 1.2s after the Star Map is on screen with the first songs, or right after Not Now lands on the empty map. It's `presentPlans(.onboarding)`, or `presentPlans(.bigImport(transitions: n))` when that import brought more than 20 transitions (it then leads with "Keep all n transitions"). It's set as pending when onboarding ends and cleared once shown, so a DJ who quits mid-import sees it on the next launch's map, not in the middle of the review.
4. **After a playlist with no transitions,** the map has stars and no lines, which the walk found teaches nothing. A one-off TipKit tip on the Jot button: "Mixed two of these?" / "Jot it, and the line appears on the map." It shows once the plans screen has gone, and never again after the first Jot.

## When it shows

- **First launch with an empty library** and `onboarding.done` false. An update onto a library that has songs sets `onboarding.done` and never shows it.
- **Under UI tests it's off** unless `-StarhopOnboarding YES`. Every existing UI test must keep passing untouched; that's the first thing to check.
- **Help ▸ Show Welcome** (Mac) and the Library's More menu, "Show Welcome" (iPhone and iPad), open it again; it then ends without the plans screen.
- One window shows it. A second Mac window or iPad scene opened during onboarding shows the app.

## Strings

All approved (sprint-2026-11-28: the art director decides copy). A2 adds them to the catalog and to `Tools/strings/approved.txt` under a line "# Onboarding, 2026-11-28 (docs/design/onboarding.md)".

| Key | Text |
|---|---|
| `onboarding.map.title` | Your transitions, mapped. |
| `onboarding.map.message` | Each star is a song. Each line is a mix you've played. |
| `onboarding.path.title` | Find the way to any request. |
| `onboarding.path.message` | From what's playing to what they asked for, through mixes you know. |
| `onboarding.keys.title` | Every song gets its BPM and key. |
| `onboarding.keys.message` | Read from each song's preview or music file, and yours to correct. |
| `onboarding.bring.title` | Bring your songs. |
| `onboarding.bring.message` | Start from your notes, a playlist or a file. You can add more any time. |
| `onboarding.bring.jot` | Start with one mix you know. |
| `onboarding.bring.appleMusic` | A playlist's songs, with BPM and key. |
| `onboarding.bring.pasteNotes` | Lines like "Song A > Song B" become transitions. |
| `onboarding.bring.file` | rekordbox, a CSV, a backup or music files. |
| `onboarding.bring.djay` | Your djay library and what you've played. |
| `onboarding.label.now` | Now |
| `onboarding.label.request` | Request |
| `onboarding.continue` | Continue |
| `onboarding.skip` | Skip |
| `onboarding.back` | Back |
| `onboarding.notNow` | Not Now |
| `onboarding.sky.map` | A star map of 18 songs, joined by the mixes between them. |
| `onboarding.sky.path` | A gold path of four mixes, from the song that's playing to a request. |
| `onboarding.sky.keys` | The same songs arranged by key around a wheel. |
| `onboarding.tip.jot.title` | Mixed two of these? |
| `onboarding.tip.jot.message` | Jot it, and the line appears on the map. |
| `command.showWelcome` | Show Welcome |

Row titles reuse the existing keys (`jot.title`, `add.fromAppleMusic`, `add.pasteNotes`, `add.importFile`, `add.fromDjay`). Use the curly quotes in `onboarding.bring.pasteNotes` as written.

## Shots that prove it

Through `Tools/shots/shoot.sh` with `-StarhopOnboarding YES -StarhopOnboardingPage N` (N from 1 to 4; the page shown with its sky settled):
- `phone|onboarding-N|dark|…` for N 1 to 4, and page 4 at AX5 (`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`).
- `ipad|onboarding-N|dark|…` landscape for N 1 to 4, plus page 1 portrait if the shoot can turn it.
- `mac|onboarding-N|dark|…` for N 1 to 4 (needs Nick's Mac awake; a hand check otherwise).
- The Duo closed, open and half open, page 2, from track B's simulator (`starhop-duo`).
- One short screen recording of pages 1 to 3 on the phone, for the motion.

What each must show: the title on one or two lines with no clipping; Continue's words goldInk on gold; Skip readable over the sky; the route gold and whole on page 2; Keys settled with the badges legible on page 3; page 4's five or four rows with no truncated subtitle at the default size.

## Tests

- `OnboardingTests` (UI, phone and iPad): forced on, Continue three times reaches Bring; Skip from page 1 reaches Bring; Not Now lands on the map's empty state and then the plans screen; picking Paste Notes opens Paste Notes; a second launch doesn't show it. Add it to `Tools/uitests/batches.sh` at about 90 seconds a device.
- The audit's Dynamic Type and hit-target checks on each page (Audit.swift's usual pass).
- A unit test that the sample backup restores into an in-memory database with 18 songs and the route's five songs linked in order.

## What a person checks

- The motion on a device: the stars arriving, the route's hops, the morph. The simulator drops frames on the sky.
- The Duo's tabletop split on real hardware, if anyone has one.
- That nothing of the sample is left in the library after a real import (search for "Tidewater").

## The group A gate (2026-11-28, 22:30)

**Send back two fixes, then it passes.** Shots from the onboarding-plans branch in the main checkout's `shots/onboarding-plans/` (phone, iPad both ways, the Mac). Page 2's words, the iPad's page 3 plates and Plans' ink2 glyphs and bare Lifetime are right, and the template test passes on all three pages and the sheet: no chip, no tile, no hairline.

**Fix 1, Plans' fades sit behind the controls, not above them** (phone, iPad and Mac). At rest, Lifetime's description and the bottom of its price slide under the plan cards' top edge, so the cards read as covering it; on the Mac the sheet's lighter bar cuts "$79.99" in half. Scrolled, "Starhop Pro" shows as a grey ghost between Restore Purchases and Continue Free. The masks are measured from the scroll view's frame, which runs under both. Measure them from the controls instead: the foot fade ends, fully night, at the plan cards' top edge (the Mac: the bar's top edge), and the top fade is fully clear across the button row's height, then 32pt of fade under it. Nothing then meets a control half-drawn. plans-screen.md's "The edges" says so.

**Fix 2, every nameplate beside its star** (page 1 on the Mac, page 3 on the phone and the Mac). The Mac's Tidewater plate sits about 100pt below its star, and on the phone and the Mac page 3's plates sit in the corners, Glasshouse's about 140pt from its star. Page 3's rule above now covers every device, with the line out from the Wheel's centre for the narrow skies.

**Rulings on the five questions.**

1. The plan names stay gold. It's StoreKit tinting its own control with Try It Free's tint, and each way round it is worse (a white Try It Free, gold capsules, or a redrawn picker). Accepted.
2. Yes, it applies on the phone and the Mac: beside its star or not drawn. Beside there includes straight out past the star's own code (fix 2), so a star near the Wheel's top or bottom can keep its plate just past its code, and a plate in a corner away from its star goes (on these shots, Glasshouse's).
3. The Mac's lighter plans bar is the system's sheet chrome and reads as the place you pay. Accepted, with fix 1, so the words are gone before they reach it.
4. The Mac footer's missing Not Now / Continue Free: agreed, a real bug, right for the 23:00 agent.
5. Mac page 1's Tidewater plate: fix 2.

**Also seen.** The plates in these shots still show the boxed key badge; they were shot before rows-redesign reached the branch, and main's nameplate now draws the code. Check it on the reshoot. Page 4's rows are still on their `surface1` cards; that's rows.md section 6's "change after", not group A's, and still owed. The iPad UI test's Dynamic Type failure on pages 1 and 3 fails the same on the untouched code, so it isn't this change's.

**Reshoot after the fixes:** Plans at rest and scrolled on the phone, the iPad and the Mac; page 1 on the Mac; page 3 on the phone and the Mac. Then it passes.

## The group E recheck (plans-gate, 2026-11-29, 11:10)

**Passes. Three Mac reshoots are owed, and on their own they don't hold anything.** Shot from main at 65a78e2 (plans-gate, fecbcea), in `shots/plans-gate/`:
- `uitests/`, 00:40 to 00:51;
- `gate/`;
- `recheck/`, 10:58, after the top fade's fix.

The at-rest Plans shots predate fecbcea. It changed only the top fade, which is clear at rest. This answers the group A gate above and path-and-add.md's group C gate.

- **Plans' fades (fix 1):** pass on the phone, the iPad and the Mac at rest.
  - The foot fade reaches night before the plan cards (on the Mac, before the lighter bar). Lifetime's line fades out above them instead of sliding under them, so no edge cuts anything.
  - Scrolled, on the phone and the iPad, the first line dissolves under Restore Purchases and Continue Free, and nothing shows between the buttons.
  - The Mac's scrolled shot predates the fix: "Starhop Pro" is still cut flat by the sheet's top edge.
- **Nameplates (fix 2):** pass.
  - Page 1: Tidewater's plate sits beside its ringed star on the phone and on the iPad both ways, and the plate draws the bare code.
  - Page 3: the iPad shows two plates in each orientation, each beside its star. The phone and the Mac sheet show none and the codes carry it, as the rule says.
  - The Mac's page 1 shot predates the plate fix: a ring with no label and no plate.
- **The Mac's controls:**
  - Plans: Continue Free and Restore Purchases are words at the foot.
  - Back is the plain word on pages 3 and 4, and Not Now is back on page 4.
- **Group C:**
  - The empty states end in Add Songs' drop line on the iPad (both ways) and the Mac, and there's none on the phone (fix 1).
  - On the Mac, page 4's djay row carries its non-affiliation line (polish 3).
  - The Mac's Paste Notes shot predates the words fix: it still has grey capsules.

Ruled:
- **"Accept Offer" on the Mac, where iOS says "Try It Free":** keep StoreKit's words. The subscribe button is the platform's control and its wording is Apple's; redrawing it would be the same mistake as redrawing the plan cards (the group A gate's ruling 1).
  - One try is worth making: `.subscriptionStoreButtonLabel(.action)` on the Mac, kept only if the button then reads Try It Free.
  - Xcode's StoreKit configuration isn't the store, so read the button again on the first TestFlight Mac build (sandbox).
  - If it still says Accept Offer there, it stays, and Nick hears that the Mac words it differently.
- **testPadUpright's four Dynamic Type checks:** not this change's; they failed the same before it. Before the release build, someone names the four elements:
  - labels drawn in the sky (sized with the sky, not text) go in the audit's known list, with that reason;
  - any word in the column must scale.
- **The ⊖ at the top-left of the Mac's Paste Notes editor** is macOS's insertion-point indicator at the empty editor's cursor, not ours.
- **Still unchecked from group C:** the Mac sidebar's selection is blue (`gate/mac-map-empty.png`). Check that the Mac target gets the asset catalogue's AccentColor. If it does, the blue comes from this Mac's accent setting.

**Owed on the Mac** (routes in `Tools/shots/routes/owed/plans-gate-mac.txt`): Plans scrolled, page 1 and Paste Notes. I gate them when they land.

## Page 4 with six ways in (2026-12-02, evening, from the Nick pass)

Read Screenshots and Explore a Sample Sky made page 4's list six rows, which pushed "Bring your songs." up onto the sky's names ("Glasshouse", "Blue Hour Drive" between the heading and its line). Page 4's sky is texture, not content (The sky, page 4), so:
- **Its names and the wheel's key codes fade out** over the same 0.6 s as the stars fall to 25%. Only stars and lines stay.
- **The camera frames the sky above the words:** between the status bar and 16 pt above the heading's cap top, however far that means easing out. On the iPhone 17 Pro that's about 0.7× of page 3's framing, not 0.85×.
- At accessibility sizes the 34% sky and the scrolling words hold, as now.
- **Gate:** page 4 on the iPhone 17 Pro and the 6.1-inch iPhone at the default size, and at AX1. No word on a star, a line or another word.

**The gate (2026-12-02, nickfix-b): passes.** Page 4's names, codes and hub fade with the stars, and the Wheel is framed above the heading, so no word sits on the sky. That holds at the default size, at XL and after Skip (Links). The builder's two calls stand:
- At XXL and XXXL, where the room above the heading falls under 110 pt, the sky leaves page 4. That's better than a wheel squeezed under the clock.
- The iPad keeps its 15% ease-out, since its words sit beside or under the sky, never over it.
The 6.1-inch phone stands in at XL and XXL on the 17 Pro; the framing is measured from the heading, so that's a fair stand-in.

## 1.2: page 4's question, and the plans' words after it (2026-12-03)

Two of marketing's five audit changes (the other three are the plans screen's: [plans-screen.md](plans-screen.md), "1.2: the plans"). For the lead to build in 1.2.

### Page 4 asks one question, and you can skip it

Under page 4's line, before the rows: one question, which reorders the ways in. A beginner has nothing to jot, paste or import, and the sample sky (with Booth and Find a Path free on it) is the best first stop, yet today it's last.

- **The question:** "Where are you with DJing?" in `.subheadline` ink2, then 8pt under it a segmented picker, the system's own (`Picker` with `.segmented`), the column's width: "Just starting" | "I play out". **Nothing is chosen when the page opens.** The DJ can ignore it and the rows keep today's order. It's a choice, not a step: no Continue, nothing waits on it, and Skip on pages 1 to 3 still lands here.
- **Choosing** reorders the rows with `Motion.standard` (Reduce Motion: a crossfade); choosing again, or the other answer, reorders again. The picker keeps VoiceOver's focus.
- **The orders** (page 4's rows are otherwise unchanged):

| Answer | iPhone and iPad | Mac |
|---|---|---|
| None (skipped) | Jot, Apple Music, Paste Notes, Read Screenshots, Import a File, Explore a Sample Sky | Jot, Apple Music, Paste Notes, Read Screenshots, Import a File, djay, Explore a Sample Sky |
| Just starting | Explore a Sample Sky, Apple Music, Jot, Paste Notes, Read Screenshots, Import a File | Explore a Sample Sky, Apple Music, Jot, Paste Notes, Read Screenshots, Import a File, djay |
| I play out | Import a File, Paste Notes, Read Screenshots, Jot, Apple Music, Explore a Sample Sky | djay, Import a File, Paste Notes, Read Screenshots, Jot, Apple Music, Explore a Sample Sky |

- **It's kept** on the device (`@AppStorage("onboarding.level")`, unset until chosen), so Show Welcome opens in the same order. It's used for this order and nothing else: the plans' words below follow what the DJ did, which says more than what they said.
- **Room:** the question takes about 70pt. Page 4's sky already frames itself above the heading (Page 4 with six ways in), so the question sits below the line with the rows; in Stacked the rows scroll if they must, as now. At accessibility sizes the picker's two answers stack if they don't fit side by side (`ViewThatFits`), never cut.
- **The template test:** one system segmented control, no new box, no fill. Page 4 still has no gold button.

### The plans after onboarding name what the DJ just did

Onboarding's plans screen (`.onboarding`) leads with the store's promise and then names what just happened, read from the library when the sheet opens. The gates keep their own headlines; `.bigImport` still wins over 20 transitions; Show Welcome still ends without the plans.

**The headline is always** "Know what to play next." **The line under it, and the first of What Pro adds, follow the library:**

| When the plans open | Line under the headline | First row |
|---|---|---|
| No songs (Not Now, or a way in cancelled) | Save the mixes that work, and every song shows where it can go next. | (the usual order) |
| Songs, no transitions (a playlist, music files) | Your %lld songs are on the map. Save the mixes you play between them, and each one shows what can follow. | Booth |
| One transition (a Jot) | Your first mix is on the map. Save the rest, and every song shows what can follow. | Unlimited |
| 2 to 20 transitions (notes, screenshots, a file) | %lld mixes are on your map. Every song now shows what can follow. | Unlimited |
| They opened Booth or Find a Path in the sample sky, then brought songs (Use My Songs) | Booth and Find a Path, which you tried on the sample, work on your own mixes with Pro. | Booth, or Paths if that's the one they opened |

- The sample row wins over the others when it applies: `SampleSky` sets a flag (`onboarding.triedInSample`: booth or paths, the first one opened) when Booth or Find a Path opens on the sample, and the plans read it once.
- The songs line counts the library's songs; the 1-song form of each count is in the catalog's plural variations ("Your song is on the map.", "One mix is on your map.").
- Booth leads for a playlist because it already works on songs with no saved mixes: Could Work comes from key and BPM.

### Strings (1.2)

The art director's (Nick comments on TestFlight). The lead adds them to the catalog and to `Tools/strings/approved.txt` under "# Onboarding, 1.2, 2026-12-03 (docs/design/onboarding.md)". Counts take the catalog's plural variations.

| Key | Text |
|---|---|
| `onboarding.level.prompt` | Where are you with DJing? |
| `onboarding.level.starting` | Just starting |
| `onboarding.level.playOut` | I play out |
| `plans.headline.onboarding.know` | Know what to play next. |
| `plans.line.onboarding.empty` | Save the mixes that work, and every song shows where it can go next. |
| `plans.line.onboarding.songs` | Your %lld songs are on the map. Save the mixes you play between them, and each one shows what can follow. (one: Your song is on the map. Save the mixes you play from it, and it shows what can follow.) |
| `plans.line.onboarding.firstMix` | Your first mix is on the map. Save the rest, and every song shows what can follow. |
| `plans.line.onboarding.mixes` | %lld mixes are on your map. Every song now shows what can follow. |
| `plans.line.onboarding.sample` | Booth and Find a Path, which you tried on the sample, work on your own mixes with Pro. |

### Shots and tests

- Page 4 on the phone, the iPad and the Mac: nothing chosen, Just starting, I play out; and the phone at AX3 with the answers stacked.
- The plans after each row of the table above (`-StarhopPlans onboarding` with a library of 0 songs, 48 songs, 1 transition, 12 transitions, and after the sample with Booth opened).
- `OnboardingTests`: page 4 opens with nothing chosen and today's order; Just starting puts Explore a Sample Sky first; skipping the question and picking a row works as now.
