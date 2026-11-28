# StarhopUITests

Accessibility and editing checked by machine, and the art director's shots, on starhop-phone and starhop-ipad. iOS Simulator only, in its own scheme, so the Starhop scheme and the release archives never build it.

```
Tools/uitests/run.sh phone      # or ipad; --no-build reuses the last build
Tools/uitests/run.sh ipad -only-testing:StarhopUITests/VoiceOverTests
Tools/uitests/run.sh phone -only-testing:StarhopUITests/GateShots
Tools/uitests/extract-shots.sh build/uitests/phone-<stamp>.xcresult shots/m1-gate
```

On iPad every launch turns the simulator to landscape first, as the shots are: in portrait the Library beside the inspector is a compact table with no column header, and the table's known issues aren't matched. A fresh boot can still come up in portrait, so iPad shots need it turned first (Tools/shots/routes/map.txt). `run.sh` builds, takes the shots lock that `Tools/shots/shoot.sh` uses, boots and holds the simulator, runs the tests (14 minutes at most), then shuts down what it booted. The log and the result bundle land in `build/uitests/`. The tests need Nick's library, `DJ notes.enriched.segue.json`, at the root of this checkout or the main one (or `SEED=path`); without it they skip. `Fixtures/made-up-library.json` is a three-song library with a song that has no key.

The M0 tests are one launch with the `-Starhop*` debug flags and one screen each. The M1 ones (SmokeTests, EditingTests, GateShots) start from a flag too, but then tap through the screens as a person does, and read them by the accessibility identifiers below (`UITests/M1Support.swift` has the finders).

The whole suite no longer fits in `run.sh`'s 14 minutes (iPad's M0 classes alone take about 7, Smoke and Editing about 6 more), so run it in goes. Three fit: everything but Smoke, Editing, ShowOnMap and the shots (`-skip-testing:StarhopUITests/SmokeTests -skip-testing:StarhopUITests/EditingTests -skip-testing:StarhopUITests/ShowOnMapTests -skip-testing:StarhopUITests/GateShots -skip-testing:StarhopUITests/GateShotVariants -skip-testing:StarhopUITests/GateShotsFinal`); then `-only-testing:` Smoke, Editing and ShowOnMap; then the three shot classes.

| Suite | Checks |
|---|---|
| AuditTests | Apple's accessibility audit on first launch, the map around Wasted, the Library (dark and light), Song for Wasted (dark and light), the import done sheet and Go to Song |
| VoiceOverTests | The map reads before, focus, after, each card with its line's facts; sharps as words; "Key unknown" and "Length unknown"; Song's transition rows read the same way, and its length credits Apple Music; each Library row's art names the song it plays |
| HitTargetTests | Every button on those screens, and the player, is 44pt or more |
| DynamicTypeTests | The Library and Song at AX5: the audit, plus no two pieces of text overlap. Also a missing file's line (Locate File… under the words), the Library's files notice and the Couldn't Read list |
| KeyboardTests | iPad: ⌘1, ⌘2, ⌘K, ⌘F (map and Library), ⌘O (and ⌘O with the cursor in search), Space on a selected row, Down and Up from a tapped row (one row a press, the last row holding), a space typed in search |
| SmokeTests | M1: launch and import (the map after the import, its cards drawn), open a Song from the Library, a set's page (`-StarhopDemoSet`), Ideas (the Library's Ideas row on iPhone, the sidebar's on iPad) and the Network; each passes the audit |
| EditingTests | M1, through the real screens. A transition added from a Song page through the picker, rated, starred and deleted (asked once); a set made, two songs added through the picker, one removed; iPad: ⌘Z puts the transition back with its flames and star, and the song back in the set. New Set's name is selected so typing replaces it; the set page's title menu renames. Space, N and the digits type in the notes field. iPad: Wasted to Ritual rated in the inspector beside the map while Wasted plays (the app answers, the map is whole). iPhone: a transition edited from a Song page pushed over the map, closed, and the map whole after going back |
| GateShots, GateShotVariants, GateShotsFinal | Not checks: the art director's shots (below). Every new screen and state, attached as full-screen PNGs; the same in light and at larger text sizes (`-light`, `-ax5`, `-accL`, `-accXL`); and the cut's last ones (`-final`). GateShotVariants/testLargestTextSetPage also guards a crash at AX5 |
| ShowOnMapTests | TestFlight build 40's freeze and blank map, the iPad's camera beside the inspector, and the camera after an off-screen focus change. Show in Star Map (was Show on Map) on Wayside while its preview plays, landing in the sky with its nameplate up and then One Song picked on the view control: iPhone's Song tile (and the tile after scrolling the Song page a little), the row's context menu and leading swipe (from the top of the Library, and from a Library scrolled down so the tab bar has minimized), iPad's inspector; and the map opened on Wayside as it starts playing. iPhone also: the hop to Wasted from a Library scrolled until the tab bar has minimized (asserted) while Wayside plays; Show in Star Map from a Song page pushed on the Map tab, playing and not; and the map coming back after the focus moved under the Library tab, and under a pushed Song page. The app goes idle after the tap and answers a snapshot, the map comes up around the song within 5 seconds with its focus card drawn (read from its own pixels), whole on screen and where the camera puts it (within 30pt of the map's middle, or of where the tree, centred, has it), and it keeps answering |
| SetEditRowTests | iPhone, the set page in Edit mode: every song's row starts and ends in the same place beside the delete and reorder controls, on the longest chain and on a set of four songs whose lines between hold different mix checks (the last row, which has no line under it, is the guide). A pair's long line once made its row wider than the room left, so the first row's BPM ran into the reorder handle |
| FeatureAuditTests | The code audit's findings in the feature screens (2026-11-24), each through the screens. Library: Back Up Library in the Sort menu brings up the share sheet. Song, iPad keyboard: Tap Tempo's keys tap, Return uses the tempo and Escape closes it (and a probe that Escape reaches the app, on Booth's end sheet). Booth, iPad keyboard: its search takes N and a digit as typing, and N pressed behind the cover opens nothing after End Night; Jot comes up inside Booth (⌘N on iPad, `starhop://jot` on iPhone) and not after End Night; a night open when another set's Booth is pressed asks first, the ended nights come back under Recent Nights (Save as a Set, Resume; no Resume in the end sheet). A song deleted while shown (`-StarhopVanish`): the Song page closes, the set page loses its row, Booth drops its Now and asks what's playing |
| JotAnywhereTests | Jot from anywhere, on the made-up library. `starhop://jot` (the Lock Screen and Home Screen widgets' link), opened by the system with Starhop running and with it quit, brings up Jot; `starhop://booth` (the medium widget's Booth row, Booth's Live Activity) opens Booth's empty state, and with a night open (Low Tide, then a relaunch keeping it) opens on that night; `starhop://map` (the medium widget's Star Map row) opens the Star Map from the Library, and on iPhone takes the Map tab back to its root from a Song page (followed with `-StarhopLink`, as `XCUIApplication.open` relaunches the app with its launch arguments and `-StarhopSection` then wins); the Try Next widget's tap, on Nick's library: the app writes its pairs into the App Group, and `-StarhopTryNextOpen` reads them back as the widget does and follows today's pair (`starhop://jot?from=&into=`), so Jot opens with both songs in, the mix check and Save ready; a Spotlight result for a song and for a transition (`-StarhopSpotlight`, the activity the system hands over) opens the song's page and the transition's editor; and Core Spotlight's own index holds Warehouse Edit once the library is in, under a link that opens its page (`-StarhopSpotlightFind`, a `CSSearchQuery`). Not here: the Control Center controls, Jot, Listen and Booth (XCUITest can't open Control Center; they run the intents Siri and Shortcuts run) and a tap in Home Screen search, whose simulator shows only web results for the made-up titles, never an app's (tried 2026-11-17) |
| StarhopLinkTests | No launch: each `starhop://` link's URL (`starhop://booth`, `starhop://map`, `starhop://listen`, `starhop://import` and `starhop://jot?from=&into=` exactly, half a pair being plain Jot) and the link read back from it, IDs with spaces and slashes too; other schemes, unknown hosts and a song with no ID name nothing |
| WholeFileTests | Analyzer step 3. A music file imported through its review and Import (`-StarhopImportMusic`, with `-StarhopNoCatalog` so Apple Music isn't asked): the analyzer's synthetic MP3 fixture, read from start to end, and its Song page shows 124 BPM, A minor and "Read from the whole file" |
| FileStatesTests | Analyzer step 9, on the songs `-StarhopDemoFiles` puts in each state (App/Debug/DebugFileStates.swift). Song: a copy-protected file's line with no action; a missing file's line and Locate File…, which opens the system's picker, and Cancel leaves the line; a damaged file's Read Again, after which the real file reads and the page says "Read from the whole file". Library (`failed`): the notice "4 files couldn't be read", opened to the Couldn't Read list with each reason under its token, and not back after Show All Songs; iPad: its ✕. Star Map (`reading`): "Reading files, 3 of 12" |
| BoothLiveActivityTests | Not checks but shots, iPhone only (`phone-live-...`): Booth's Live Activity (docs/design/booth-live-activity.md) with Up Next proven, untried and none, from a night the debug flags open. The app goes home for the Dynamic Island, compact and then expanded by a long press on it, and the phone is locked and woken (`pressLockButton`, the simulator's) for the Lock Screen. End Night: the island before and after. The iPad shows no Live Activities |
| SidebarTests | usability-2, 1 and 6. iPad, upright and in landscape, with the sidebar left hidden (`-sidebarVisibility hidden`): every root (Star Map in Keys and in One Song, Library, Sets, Ideas, Add Songs) has the system's Show Sidebar first at the bar's leading edge, and a tap shows the places. The first launch upright opens with the sidebar showing; hidden, it opens hidden at the next launch, and shown again, showing. The inspector upright puts the sidebar away and back, and that isn't remembered. iPhone and iPad: the set page's bar has Booth with its word (wider than a bare glyph) and Edit, and no Add Songs; the row under the songs opens the picker. `testInAWindow` checks the roots in iPadOS 26's Windowed Apps mode (the app's window opens filling the screen, so a smaller window beside its controls is still a hand check); it changes the simulator's Settings and puts them back (`testInAWindowThenFullScreenAgain` makes sure), so the two run only with `TEST_RUNNER_STARHOP_WINDOWED=1` |
| OnboardingTests | Onboarding (docs/design/onboarding.md), shown by `-StarhopOnboarding YES` (`auto` keeps the real rules; without either it never shows under a test). The free plan through all four pages, each with its sample sky, each passing the audit and shot (`onboarding-1` to `-4`); page 4's ways in (djay only on the Mac), no Skip or Continue there; Not Now lands on the empty Star Map and the plans screen follows with its prices (`onboarding-plans`), and Continue Free closes it for good. Skip goes to page 4, and Paste Notes there opens Paste Notes once onboarding has gone. Once per install: shown on an empty library, not on the next launch without the reset, and not over a library that has songs. Pages 1 and 4 at AX5, and on iPad upright (Over and under) |
| PlansScreenTests | The plans screen (docs/design/plans-screen.md) per reason, by `-StarhopPlans` on the free plan: onboarding (Continue Free, no close), transitionLimit, bigImport:143 and upgrade each show their headline, the three prices from the test action's StoreKit configuration ($29.99, $4.99, $79.99), the reassurance, Lifetime, Restore, Redeem Code, Terms and Privacy, pass the audit and are shot (`plans-<reason>`; on iPhone also `iap-review`, 1206 × 2622, for App Review); the other five reasons show their headlines with the system's close |

## What the M1 tests read

Accessibility identifiers the app sets, and what each lands on (`byID` and `byIDPrefix` find them by identifier, of any element type):

| Identifier | Is |
|---|---|
| `transition.editor` | The editor's form (the sheet's, or the inspector's). Its length is why the tests scroll it: the notes field and Delete Transition aren't in the tree until they've scrolled in |
| `transition.flames` | One adjustable element, "Rating", valued "Rated 3 of 5" or "Not rated". The five flames are buttons beside it, found by where they sit |
| `transition.star` | A switch, valued "1" when starred |
| `transition.status` | The segmented control: Idea, Heard, Tested, Played |
| `transition.technique`, `transition.notes`, `transition.delete` | The technique menu, the notes field, the Delete Transition row (which asks once; the dialog's own button has no identifier) |
| `song.add.next`, `song.add.before`, `song.addToSet` | The Song page's two add rows and the Add to Set menu |
| `picker.search`, `picker.row.<songID>` | The picker's list (not its search field, which is the system's), and a song's row, labelled "Title, Artists. Key. BPM. How the pair mixes." |
| `sets.new`, `sets.new.empty`, `sets.row.<id>` | The Sets list's New menu, the empty list's New Set button, a row |
| `set.add.row`, `set.add.empty`, `set.booth`, `set.edit`, `set.rename`, `set.flow` | The set page's one Add Songs… (the row after the songs; `tapAddSongsRow` scrolls to it), the empty set's button, Booth and Edit in the bar, the name field, the flow chart |
| `set.row.<itemID>`, `set.between.<itemID>`, `set.after.add.<songID>` | A song's line (one element, not a button), the line under it, the After list's add button |
| `ideas.libraryRow`, `ideas.list`, `ideas.new`, `ideas.field`, `ideas.row.<id>` | iPhone's Ideas row in the Library, the list, New Idea, its field, a row |
| `importHome.dropZone`, `importHome.openBackup` | The Import page's two buttons (iPad) |
| `song.tryNext.<songID>`, `jot.mixCheck` | A Try Next row on the Song page (a tap opens Jot with both songs in); the mix check's line in Jot (MixCheckUITests) |
| `library.fits`, `library.fits.clear` | The Library's "Fits Wasted" token and its button that shows every song again |
| `library.filesNotice`, `library.filesNotice.dismiss`, `library.unread`, `library.unread.clear` | The notice about files that couldn't be read (one button, "4 files couldn't be read, Show") and its ✕ (iPad and the Mac); the "Couldn't Read · 4" token and its Show All Songs |
| `stat.file`, `stat.file.readAgain`, `stat.file.locate`, `stat.paused`, `stat.noTempo` (with `stat.noTempo.tap`, Tap Tempo…), `stat.nothingToRead`, `stat.reading`, `stat.allEstimates`, `stat.wholeFile` | The line under the Song page's numbers, by state, and its links |
| `starMap.keyFinding` | The sky's one line about keys and the work on them ("Reading files, 3 of 12") |
| `starMap.view` | The Star Map's view control, a segmented control with the buttons Keys, Links and One Song (`viewControl`, `showView`): bottom centre on iPhone, the toolbar on iPad |
| `starMap.nameplate`, `starMap.pathFromHere` | The selected star's nameplate (its label starts "Title, Artists."; a tap opens the Song page) and its Path From Here row |
| `map.goToSong`, `map.more` | The Star Map toolbar's magnifier (Go to Song) and More |
| `suggestion.after.<songID>`, `suggestion.before.<songID>` | A lonely song's ghost cards in One Song, beside Add Next… and Add Before… (GhostCardTests): buttons labelled "Suggested next: Title by Artists. Should work. Key. BPM." A tap saves the transition and opens it |
| `onboarding`, `onboarding.sky`, `onboarding.title`, `onboarding.continue`, `onboarding.skip`, `onboarding.back` (Mac), `onboarding.notNow`, `onboarding.row.<way>` | Onboarding's cover, its sample sky (one image, labelled per page), the page's title, Continue, Skip, Back, page 4's Not Now and its ways in (`jot`, `appleMusic`, `pasteNotes`, `file`, `djay`) |
| `plans`, `plans.title`, `plans.lead`, `plans.reassurance`, `plans.lifetime`, `plans.continueFree`, `plans.close`, `plans.done` | The plans screen, its headline and line, the reassurance, Lifetime's product view, onboarding's Continue Free, everywhere else's close, and a lifetime owner's Done. StoreKit's own controls (the plans, Restore, Redeem Code, Terms, Privacy) have no identifiers of ours: found by their words |
| `about.restorePurchases`, `about.redeemCode`, `about.manageSubscription`, `about.purchaseNote` | About Starhop's purchase rows and the line under them |

How undo is tested: ⌘Z from a hardware keyboard, which XCUITest sends to the simulator. The iPhone's undo is a shake or a three-finger swipe, which XCUITest can't send, so the two undo tests (`EditingTests/testUndo...`) skip on iPhone and the flows before the undo run on both.

## Gate shots

`GateShots` isn't a check: it walks every new screen and state on the device it runs on and attaches a full-screen PNG of each, upright (landscape on iPad), named `<phone|ipad>-<screen>`. It fails only if a screen never turns up. Run it alone, then pull the shots out of the result bundle:

```
Tools/uitests/run.sh phone -only-testing:StarhopUITests/GateShots
Tools/uitests/extract-shots.sh build/uitests/phone-<stamp>.xcresult shots/m1-gate
```

`extract-shots.sh` uses `xcrun xcresulttool export attachments` and names each file for its attachment (`--all` takes the Show on Map tests' pictures too). `shots/` is gitignored; the gate's shots go in the main checkout's `shots/m1-gate/`.

The shots, dark, on Nick's library with `-StarhopDemoSet` ("Longest chain": brand new chanel$, Wasted, Ritual, Saving Up, every pair saved) and `-StarhopDemoChain` ("Into Ritual"):

| Name | Shows |
|---|---|
| `sets-list`, `sets-empty` | The Sets list with a set and a chain; the empty list |
| `set-page`, `set-page-unsaved`, `set-page-edit`, `set-rename` | The set page with every pair saved; the same after Cops & Robbers was added through the picker, so the last pair says Save Transition; Edit mode; the rename field (from the Sets list's context menu) |
| `picker-add-songs`, `picker-add-next`, `picker-search` | The picker adding to the set (its songs checked); After Wasted with Ritual marked Saved; a search for "spring" |
| `transition-unrated`, `transition-editor`, `transition-editor-note` | Wasted to Ritual as it starts; rated 3, Blend and starred; scrolled to its note. On iPad these are the inspector beside the map around Wasted |
| `song-mixes-into` | Wasted's page scrolled to Mixes Into and its add row |
| `ideas`, `ideas-new`, `import` | Ideas; New Idea's field; Import (iPad only) |
| `map-after-import`, `map-empty-slot`, `map-empty-slots-both`, `network-fit` | The map as it first opens; Saving Up's Add Next… slot; I Follow Rivers with both; the Network at Fit |

## What the audit leaves alone, and why

`Audit.swift` names each one where it's filtered:

- Map card text: fixed type scaled by zoom, as the spec says; each card's VoiceOver label has every word.
- A map card's other stats row: each card carries both the node's and the focus's key and tempo, so it can morph from one to the other through a hop. The row it isn't showing sits at opacity 0 and VoiceOver reads the card as one element, so only key, tempo or "BPM" text that isn't drawn at all is let off.
- Text in a navigation bar: the bar caps its size and offers the Large Content Viewer.
- The system's search field placeholder, a one-line text field's prompt (it scrolls sideways as it's typed: Jot's From and Into), the keyboard's QuickType bar, its key caps, and the iPad table's column headers.
- Text seen through a bar's glass, or behind a sheet or popover: VoiceOver stays in the sheet on purpose. The contrast of rows the keyboard covers (what's measured there is the keys).
- A Dynamic Type finding that doesn't come back: the audit changes the text size itself, and on a busy machine the screen can still be catching up as it measures (2026-11-18, Jot, in the Listen audits and SprintTests: every plain label, "From", "Into", "Best Matches", "Recently Added", the empty fields, in one audit and not in the next). `audit()` waits for the keyboard to stop moving first, and looks at a Dynamic Type finding again after a pause, up to twice; it counts only if it's there each time. The log says `AUDIT LOOKING AGAIN` and then `AUDIT LOOKED AGAIN ... didn't come back`. A label that really doesn't scale fails all three looks.
- Map card text under the iPad sidebar or the inspector: the map fades out under a panel's edge on purpose.
- Contrast the audit misreads on Liquid Glass and selection pills: each element it names is measured again from its pixels, and an unnamed one only passes when every piece of text on screen measures 4.5:1 or better.

## Known issues

Real, and left to the screens' owners. They're recorded as expected failures, so a run says "with N failures (0 unexpected)"; the log prints `KNOWN ISSUE NOT SEEN` once one is fixed, and its entry can go.

- The iPad Library table: its rows, columns and header grow with the text and nothing overlaps at AX5 (gate round 3), but the audit still predicts clipping and partial Dynamic Type for cells at the default size, where names keep to one line, and for a few unnamed cells at AX5.
- The iPad sidebar: the count is `ink2` and the selected label a deeper gold now, and the column widens at accessibility sizes so "Map" and "Library" stay whole on screen; the audit still reports those two words as clipped at every size. With the inspector open beside the Library it also reads the sidebar's system type ("Ideas", the "Sets" header, "All Sets") as partial Dynamic Type (2026-11-18); the same words pass on the Map and the Library.
- The iPad inspector's song title (`KnownIssue.inspectorTitle`): `.title3`, up to four lines, unlimited at accessibility sizes where the header stacks; the audit reads it as partial Dynamic Type while the header changes layout between sizes.
- Key badges and relation chips (`KnownIssue.chips`, by their words: "11B", "−1", "+15%"): KeyBadge's sizes are points scaled by `@ScaledMetric`, and the chips are `.caption2`, which keeps 11pt from the smallest size to the default; both grow at every larger size, and the audit reads them as partial Dynamic Type, as it reads Booth's (`KnownIssue.boothType`, now on Booth's end sheet too). Find a Path and the set page.
- The set page (`SmokeTests/testOpenSet`, failing since it was written; known since 2026-11-18): the 3pt key-colour rails between songs are `accessibilityHidden` yet XCUITest still lists them, and the audit finds the 32pt ones without a description (`KnownIssue.setPageRails`); 11 to 12 small hit regions and, on iPad, four "potentially inaccessible" texts the audit can't name, while the flow chart, one VoiceOver element that ignores its children, is still listed child by child (`setPageUnnamed`); partial Dynamic Type on the chart's legend ("Energy", "BPM") and on the last rows the screen shows ("Add Songs…", the After heading), and on iPad the After heading's contrast (`setPageText`).
- The iPhone's first launch (`KnownIssue.firstLaunchButtons`): the audit predicts "Jot a Transition" and "Add from Apple Music…" clipped at larger sizes. Shot at XXXL, AX-L and AX5 (2026-11-18) both stayed whole, one line and then wrapping, with the empty state scrolling; the iPad's passes.
- Jot's chips (`ListenTests`; `KnownIssue.jotChips`, `jotArtists`): at accessibility sizes a chip's title and artists wrap whole (`testLargeTextChipsWrap`, shots `listen-axl` and `listen-axl-chips`). Below them they keep one line each, so a long artists list ("Tiësto, Jonas Blue & Rita Ora") ends in "…" and the audit reads it as clipped, by its words or on an element it can't name. The Mashup capsule and the relation word ("Relative") are partial Dynamic Type as the other chips are.
- The iPad Jot results' last row (`KnownIssue.jotResultsContrastPad`, the Listen audits and `SprintTests/testJotATransition`; on main before Listen too): the audit now and then fails the contrast of "Sammy Virji & Skepta", "1A", "136" or "Drunken Masters & Ikkimel", "11B". Not a defect (2026-11-18): the form sheet's bottom edge is at y 700.5, the list lays out the next row from 695 on, past the edge, where the sheet clips it, and the audit measures the Library's dimmed rows behind it. The row that shows passes. Matched on the results' words only, never Listen's own.
- The iPad rekordbox review (`FileImportTests`, `KnownIssue.fileReviewHeader` and `fileReviewUnnamed`): the audit reads the "From Your History" section header and its Select All or None, both `.subheadline`, as partial Dynamic Type, and predicts three texts it can't name clipped. The iPhone's review passes. Not explained yet (2026-11-18).
- The iPhone import sheet at the default size: the audit predicts its fitted detent clips a few unnamed elements at larger sizes. At accessibility sizes the tiles and buttons stack and the sheet scrolls; the iPad's sheet passes.
- Ideas' closing line (`KnownIssue.ideasLine`, usability-2, 5): "Lines from your notes that aren't songs yet. Tap one to look for it." is `.subheadline` and grows with the text, but the audit reads it as partial Dynamic Type as a section footer and as a plain row alike (2026-11-18). Not explained yet; the art director's gate looks at it at a large size.
- Booth's Could Work line (`KnownIssue.boothBandLine`, usability-2, 8): the band's word, then the reason, in two colours. The audit can't name the line's node and fails its contrast, though on screen the band's word is 8.2:1 and the reason about 11:1 (2026-11-18).
- The set page's title menu (`toolbarTitleMenu`): UIKit draws its button at the title's height, 18pt, and the audit finds its hit region too small. The app can't resize it, so SmokeTests marks it known (`KnownIssue.titleMenu`, anything inside a navigation bar).
- The plans screen's StoreKit controls (`KnownIssue.storeKitControls`, PlansScreenTests): `SubscriptionStoreView` draws the plans, their prices and the buttons pinned at the foot, and the audit predicts one of its texts clipped without naming it; the AX5 shot (`plans-onboarding-ax5`) shows them whole. Lifetime's `ProductView` scrolls under that pinned glass at the default size, and on the longer headlines the audit measures its name and price through it (on iPad the Terms and Privacy line too).
- Onboarding's sky (`KnownIssue.onboardingSky`, OnboardingTests): a picture VoiceOver reads as one line, its stars and nameplates hidden from it, yet the audit still reads the nameplates' words. At accessibility sizes the sky shows its stars alone, since its nameplates would grow over the words beside it (`onboarding-1-ax5`), and the audit reads that as text that stops growing or is cut.

## Failing on purpose

These tests fail because the app does what they say it shouldn't. They stay red until it's fixed (they aren't marked known: they're the app's, not the system's). Each is the test that catches it:

| Test | What the app does |
|---|---|
| `SmokeTests/testNetwork` | The audit finds on the Network: every star's label "partially unsupported" for Dynamic Type, "Pretty Fly (For a White Guy)" and the toolbar's focus pill predicted clipped, and on iPhone contrast under 4.5:1 on about a dozen labels (those measured from their pixels read 1:1 to 3:1, some aren't drawn at all but are in the tree) |
| `SmokeTests/testLaunchImportsTheLibrary` (iPhone) | The audit predicts the Map toolbar's focus pill clipped when the focus is "brand new chanel$" (the M0 tests use Wasted, whose name is short) |

Passing since the full runs of 2026-11-18 (taken off the table above): `EditingTests/testTypingNamesANewSetOverItsPlaceholder`, `testRenameFromTheSetPageTitleMenu`, and on iPad `testUndoPutsADeletedTransitionBack` and `testUndoPutsARemovedSongBackInTheSet`.

Found and fixed while writing these:
- The app crashed opening the iPhone set page at the largest text size (`Flames.body` ran on SwiftUI's async renderer queue; fixed in bd635ce). `GateShotVariants/testLargestTextSetPage` is the test that caught it.
- On iPad, tapping a between line on the set page selected it and opened no inspector (pushed pages didn't carry the inspector; fixed in 47e1cd1 and 81ba980). `EditingTests/testTappingABetweenLineOpensItsTransition` is the test that caught it.

Test timing, so the next one doesn't repeat it: a context menu on a set page's song row on iPad (long press, then Remove from Set) keeps XCUITest waiting two minutes for the app to go idle ("App animations complete notification not received", 60 seconds on the press and 60 on the tap), so the set tests remove a song with the row's trailing swipe instead.

## Not covered here

- The Mac: Mac UI tests can't run while its screen is locked. Check by hand: a space typed in search stays a space; Space on a selected row plays; ⌘O, ⌘F, ⌘K, ⌘0, ⌘1, ⌘2; arrow keys move the gold ring on the map and Return refocuses; after a click on a Library row, Up and Down move the selection (the row in the accent colour) and Return shows the song on the map.
- A real VoiceOver walk: XCUITest's VoiceOver service needs iOS 27, and the simulators run 26.5, so these tests read the accessibility tree VoiceOver walks.
