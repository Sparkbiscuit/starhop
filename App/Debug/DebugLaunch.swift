#if DEBUG
import CoreSpotlight
import Foundation
import StarhopAnalysis
import StarhopCore
import StarhopStore
import SwiftUI

/// The debug harness's launch flags (Debug builds only), applied once to the first window after the
/// library opens. Tools/shots/shoot.sh drives the app with these. To add one, add a case to `apply` and a
/// line to the list below.
///
/// - `-StarhopScratch YES`: open `Scratch.sqlite` instead of `Library.sqlite` (read by
///   `LibraryModel.databaseURL`). The Mac's Debug build and the TestFlight app share one container, so
///   every Mac run that adds, resets or edits something passes this, and never touches the library Nick
///   tests with. `-StarhopReset` then clears only the scratch database.
/// - `-StarhopReset YES`: start from an empty database, with the default Library sort and the iPad's
///   sidebar as a first launch has it (showing). `-sidebarVisibility hidden` starts it hidden instead.
/// - `-StarhopSample YES`: open straight into the sample sky (App/Sample/SampleSky.swift), for the art director's
///   shots. It shows over an empty library, so pair it with `-StarhopReset YES` (and `-StarhopScratch YES` on the
///   Mac); over a library with songs it goes again at once, as their own songs make it go. While it shows, the flags
///   that open or show something (`-StarhopFocus`, `-StarhopSong`, `-StarhopSet`, `-StarhopTransition`, `-StarhopRoute`,
///   `-StarhopPicker`, `-StarhopFits`, ...) find their titles in the sample, once its songs are in; the flags that
///   add or import write to the person's library, as Jot does. `-StarhopSampleGivesWay goToSong|starMap|sampleSky|
///   inspector`: the Star Map's bar gives way at least that far in its order, whatever its room (read by `MapScreen`).
/// - `-StarhopReanalyze YES`: estimate BPM, key and energy again from every song's preview, whatever the
///   analyzer version that made them (read by `PreviewAnalysisQueue`). The source ladder still holds, so
///   values from djay, tags or the user stay.
/// - `-StarhopFakeBackfill <n>`: the Apple Music backfill pretends the first n songs came in bare and takes
///   two seconds over each, finding nothing and writing nothing, so the Library's "finding n in Apple Music"
///   line and ring can be seen and tested without Apple Music (read by `CatalogBackfillQueue`).
/// - `-StarhopNoBackground YES`: the analyzer, the Apple Music backfill, Spotlight, the whole-file reading and
///   the Try Next widget don't start, so nothing writes to the library but the test (read by `StarhopApp`).
/// - `-StarhopReviewPrompt on|seeded`: the App Store rating prompt (`ReviewPrompt`) is off in Debug builds, so
///   no test meets the system's sheet; `on` turns it on with the record as it is, `seeded` with a record that has
///   been around three days (a night with three transitions, or the tenth transition saved, then asks).
/// - `-StarhopRekey <title text>[|<title text>...]`: those songs move to `am:` IDs `-StarhopRekeyDelay <seconds>` (5)
///   after launch, as the Apple Music backfill moves them (or a sync from another device), so a night or a page
///   showing them can be seen to follow.
/// - `-StarhopVanish <title text>`: that song is deleted `-StarhopVanishDelay <seconds>` (5) after launch, as
///   if another device had deleted it, so a Song page, a set page or Booth showing it can be seen to cope.
/// - `-StarhopDemoStore YES`: open `Demo.sqlite`, a scratch library emptied at every launch, and fill it with the store
///   screenshots' demo library and its covers (`DemoStore`). Never the real `Library.sqlite`; the analyzer, the Apple
///   Music backfill, catalog search, Spotlight, the widget and sync all stay off. `-StarhopDemoStoreDir <path>` says
///   where the library and `covers/` are (the app's tmp folder `StarhopDemo` by default).
///   The store screenshots' other flags (`Tools/storeshots/shots.txt`): `-StarhopBoothClock "11:41 PM"` fixes Booth's
///   clock, `-StarhopBoothDemoSongs "<title>|<title>|<title>"` picks the songs `-StarhopBoothDemo` links to
///   (`-StarhopBoothDemoPlayedKey YES` plays the best one a semitone up, so Up Next shows a played key),
///   `-StarhopJotRating <0-5>`, `-StarhopJotNote <text>` and `-StarhopJotFocus notes` fill Jot's rating and note
///   and put the cursor in the note, `-StarhopPasteNotesText "line|line|..."` fills Paste Notes (`-StarhopPasteNotesRead
///   YES` then reads it, `-StarhopPasteNotesScroll transitions` scrolls its review to the transitions, `song:<n>` to rest on that song's row), and with
///   the demo store the Song page leaves out its Preview and Apple Music tiles.
/// - `-StarhopTake <name>`, `-StarhopTakeBPM <bpm>`, `-StarhopTakeLead <seconds>`: perform and mark a capture
///   on the beat, in the demo store (see `TakeDirector` and docs/marketing/store/video.md).
///   `-StarhopRouteHopSeconds <seconds>` sets the Star Map's route to that many seconds per hop.
/// - `-StarhopSkyBanner <png>` (with the demo store): renders the sky with no chrome to that file and quits, for the
///   store's Header art, the site and the Open Graph card (`SkyBanner` lists its size, view, scale, insets and route flags).
/// - `-StarhopShareCard <png>` (with the demo store): writes a share-card PNG and quits (`ShareCardDebug` lists the route and set flags).
/// - `-StarhopPairCard <png> -StarhopPairCardSongs "<title>|<title>"` (with the demo store): writes that pair's
///   pair-card PNG and quits (`PairCardDebug`).
/// - `-StarhopWeekCard <png>` (with the demo store), `-StarhopWeekCardNow yyyy-MM-dd` and
///   `-StarhopWeekCardWeek typical|first|quiet|demo`: writes the week card's PNG and quits (`WeekCardDebug`).
/// - `-StarhopImport <path, or a file name in the app's tmp folder>`: import at launch, no sheet...
/// - `-StarhopShowImportSheet YES`: ...unless this asks for the done sheet.
/// - `-StarhopImportAgain YES`: then import the same file a second time, with the sheet ("Already in your
///   library").
/// - `-StarhopImportWrong YES`: import a JSON file that isn't a backup, with the sheet ("That's not a
///   Starhop backup").
/// - `-StarhopImportMusic <path>[|<path>...]`: import music files as a drop or the file picker would, through
///   their review, so Import hands them to the whole-file reading (`FullTrackQueue`). With
///   `-StarhopNoCatalog YES` the review doesn't look them up in Apple Music: each comes in as its tags have it.
/// - `-StarhopSlowCatalog <ms>`: imports and the backfill ask a stand-in catalog (`SlowCatalog`) that takes that
///   long over each request, is rate-limited, and never has the song, so a big import is tried with no network.
/// - `-StarhopFileReview rekordbox|csv|files|longest`: open a file's review on a small made-up rekordbox
///   collection, Exportify CSV or three music files (`ImportReviewFixtures`), or `longest`: music files named
///   for the library's songs with the longest titles and artists. The CSV and files are matched to Apple
///   Music as a real import's are, so their rows fill in as the answers arrive.
/// - `-StarhopPlaylistImportDone "<name>|<name>"`: Add from Apple Music's done page, as if those playlists had come
///   in as sets: each is made from eight of the library's songs, a different eight each, and named for it, and the
///   sheet opens straight onto the done page with Open Set (1.1.1). Apple Music isn't asked.
/// - `-StarhopReadScreenshots "a.png|b.png"`: Read Screenshots with these images (paths, or names in the app's tmp
///   folder), as if picked; the package's fixtures are made for it. `-StarhopPasteNotesScroll transitions` then
///   scrolls the review, once it's up, to its Transitions, where Link Them in Order is (read by `NotesReview`), and
///   `-StarhopLinkInOrder YES` opens the review with the switch on, so the chain it makes shows under it (read by
///   `PasteNotesSheet`).
/// - `-StarhopMakeSet YES`: Paste Notes' and Read Screenshots' review opens with "Make a set from these songs" on,
///   whatever its default (read by `PasteNotesModel` as a reading begins; for the store frames, 1.1.1).
/// - `-StarhopOpenSettings YES` (Mac): Settings (⌘,) opens once the library is in, and the Mac's shot
///   (`-StarhopSnapshotRectFile`) is of its window.
/// - `-StarhopOrientation landscape|portrait` (iOS): the window turns, for the store's landscape Booth.
/// - `-StarhopSection map|library|sets|ideas|import`: the iPhone has no tab for ideas or import, so it
///   shows the Library with Ideas pushed on it for ideas, and Add Songs pushed on the Library for import.
/// - `-StarhopFocus <title text>`: that song in the map's focus.
/// - Screens for the whole-app audit (each opens one surface; `DebugSurfaceHost` presents the three that live in
///   a view's own state): `-StarhopAbout YES|acknowledgments` opens About (the sheet on iOS, Settings' About tab
///   on the Mac) or goes straight to Acknowledgments, and with `-StarhopPro free|pro|lifetime|lapsed` (and
///   `-StarhopProDate`) its plan line and purchase rows show each state. `-StarhopAboutPanel YES` (Mac) opens the
///   app menu's About panel, and the Mac's shot is of the panel. `-StarhopGiftEnded YES` acts as if today were past
///   the gift offer's end date, so About, the panel and the Starhop menu leave Give a Friend Two Weeks of Pro out
///   (read by `GiftOffer`). `-StarhopTapTempo YES` opens Tap Tempo for
///   `-StarhopSong`'s song (over its page), and `-StarhopTapTempoBPM <bpm>` opens it with six taps at that tempo.
///   `-StarhopRouteBetween <0-4>` opens Find a Path (`-StarhopRoute`) with that many songs between, and
///   `-StarhopRouteNoPicker YES` leaves a missing end empty instead of opening Go to Song for it.
///   `-StarhopPicker after|before` opens the Song Picker (Add Next or Add Before) for `-StarhopFocus`'s song.
///   `-StarhopIdeaLookup YES` opens Go to Song for the first idea's words (a sheet on every device, the Mac's
///   in the popover's size). A set's share menu has no flag: a `Menu` can't be opened from outside, and what
///   it leads to is the system's share sheet (Pro) or the plans sheet (`-StarhopPlans export`, free).
/// - `-StarhopSong <title text>`: open Song (pushed on iPhone, the inspector on iPad and the Mac).
///   `-StarhopSongDelay <seconds>` opens it that long after launch instead, so the map shows first.
/// - `-StarhopInspector YES`: open the inspector with nothing in it (iPad and the Mac), for `InspectorEmpty`.
/// - `-StarhopDemoSet YES`: the longest chain from the start of the map, saved as a set named "Longest
///   chain" through the existing repository (once: not again if the database already has it).
/// - `-StarhopDemoChain YES`: a chain named "Into Ritual" holding brand new chanel$, Wasted and Ritual (or
///   the first three songs of the longest chain when the library hasn't those), through the existing
///   repository (once: not again if the database already has it).
/// - `-StarhopDemoMixSet YES`: a set named "Mix check" of four songs with no transitions between them, so
///   each line between two songs shows the mix check (once).
/// - `-StarhopDemoEmptySet YES`: a set named "Friday warm-up" with no songs, for a set's empty state (once).
///   `-StarhopSet Friday` opens it.
/// - `-StarhopDemoNoBeat YES`: add "Drift Glass", whose preview had no steady beat: a key and energy from
///   the preview and no BPM, so the Song page says why its BPM is blank.
/// - `-StarhopDemoKeyless YES|pending`: add songs with no transitions, so every song in the sky has
///   something to show (docs/design/usability-1.md, 2): eight with keys round the wheel (the Keys rim and the
///   Links belt) and five with no key and no preview (the "No key yet" cluster, the empty key badge). With
///   `pending` the five read as waiting for analysis, without the network: their badges spin and the sky says
///   "Reading BPM and key, 0 of 5"; with YES the Apple Music backfill looks for them,
///   finds nothing, and the sky ends at "5 songs have no key".
///   `-StarhopDemoKeyArrives <seconds>` then gives the first of them a key that long after launch, once, for
///   recording its star's move. Once: songs already there are left as they are (the key too).
/// - `-StarhopDemoFiles states|failed|reading`: songs whose music files are in each whole-file state
///   (docs/design/analyzer-states.md), through the real `localFile` rows and queue (`DebugFileStates` lists
///   the titles). `states` has one song per state, two of them in the queue; `failed` leaves the queue out,
///   so the run is over and the Library's notice shows; `reading` reads twelve bare songs, three at once and
///   nine never, for "reading files, 3 of 12". `-StarhopFilesPaused lowPower|hot` holds the queue as Low
///   Power Mode or heat would (read by `FullTrackConditions`); `-StarhopPreviewPaused lowPower|hot` does the
///   same for the preview queue (`PreviewAnalysisQueue.setConditions`). `-StarhopUnreadFiles YES` opens the Couldn't
///   Read list (with `failed` or `states`), as the notice does.
/// - `-StarhopSet <name text>`: open the page of the first set whose name contains that (the Sets
///   section, with the set pushed). `-StarhopSetRow <n>` then selects its nth song (iPad and the Mac), as a
///   click would: the Mac's accent row with its white code.
/// - `-StarhopTransition "<from title>|<to title>"`: open that transition's editor (a sheet on iPhone,
///   the inspector on iPad and the Mac). `-StarhopCueIn <seconds>` first sets its cue into the second song.
/// - `-StarhopSpotlight <title text>`: a tap on that song's Spotlight result, as the system hands it over (an
///   `NSUserActivity` of `CSSearchableItemActionType` naming its link), through the same path
///   (`StarhopLink(activity:)`, `AppModel.open`). `"<from title>|<to title>"` taps that transition's.
/// - `-StarhopSpotlightFind <title>`: asks Core Spotlight for this app's item with exactly that title, as
///   Home Screen search would, and opens the link it carries: proof the indexer sent the library.
/// - `-StarhopOpenShare <share link, or set|path|mix|new|long|broken|newer>`: opens the shared sheet for that link
///   once the library is in, as a tapped share link does; the names make one from the demo store (`SharedLinkDebug`).
///   `-StarhopOpenShareAdd YES` then taps its Add once, after the songs have matched (read by `ReceivedShareSheet`):
///   `-StarhopOpenShare set -StarhopPro free -StarhopOpenShareAdd YES` lands on the plans sheet with Continue Free.
/// - `-StarhopLink <starhop:// URL>`: follows that link as a widget's tap does once its URL is in
///   (`AppModel.open`), a moment after launch. For the Mac, where handing the app a URL from outside would
///   reach the installed Starhop too.
/// - Try Next (read by `TryNextWriter`, App/Model/TryNextWriter.swift): `-StarhopTryNext noLibrary|reading|allTried`
///   writes that empty state for the widget instead of the library's pairs, for shots. `-StarhopTryNextOpen
///   YES` waits for the pairs to be written (up to 20 seconds), then follows today's pair's link as a tap
///   on the widget does: Jot with both songs in.
/// - `-StarhopSearch <text>`, `-StarhopSort <key>` (a `SongSort` value: title, bpm-desc, ...).
/// - `-StarhopPlay <title text>`: start that preview (or the whole song, below). `-StarhopMute YES` keeps a
///   preview silent. `-StarhopPlayFrom <seconds>` starts a whole song that far in, as a transition's cue does.
/// - `-StarhopPreviewsOnly YES`: never play whole songs, only previews, whatever the Apple Music subscription
///   (read by `PreviewPlayer`).
/// - `-StarhopFakeFullSongs play|hang|fail|stall|late`: act as an Apple Music subscriber with a stand-in player that
///   makes no sound (`FakeFullSongs`): `play` runs a clock over the song, for shots of the bar's times and
///   scrubber; `hang` never answers, `fail` throws and `stall` says yes and never plays, to watch the player
///   fall back to the preview; `late` plays only when asked again and answers that ask late (read by
///   `PreviewPlayer`). The simulator can't play catalog songs, so this is
///   the only way to see them there.
/// - `-StarhopPlayThen <title text>`: two seconds later, start that one too (the first stops).
/// - `-StarhopSongScroll sections`: the Song page scrolls down to its Mixes Into and Comes From sections
///   (read by `SongDetail`). `-StarhopTransitionScroll end`: the transition editor scrolls down to Delete
///   Transition (read by `TransitionEditor`), for shots of its lower sections.
/// - `-StarhopFits <title text>`: the Library filtered to the songs that fit after that one.
/// - `-StarhopLibraryScroll <title text>` (iOS): the Library's list or table scrolls to that song, as it does
///   to where the other layout was when an iPhone Duo folds or opens out.
/// - `-StarhopDrop YES`: show the drop overlay.
/// - `-StarhopAppearance dark|light`
/// - `-StarhopDemoLinks <title text>`: add made-up transitions around that song (and a step further), so
///   the map has a focus with many neighbours. Only in the debug database the shots reset.
/// - `-StarhopHop <title text>`: refocus the map on that song `-StarhopHopDelay` seconds (2.5) after
///   launch, as a tap on its card would, for recording the hop.
/// - `-StarhopShowInStarMap <title text>`: Show in Star Map on that song `-StarhopShowInStarMapDelay` seconds
///   (2.5) after launch, as the Song menu's does.
/// - `-StarhopGoToSong YES`: open Go to Song; `-StarhopGoToQuery <text>` types into it.
/// - `-StarhopListen match:<title>[,<title>...]|nomatch|offline|denied|same`: Jot's Listen gets canned
///   answers instead of ShazamKit, after `-StarhopListenDelay` seconds (1.5), since the simulator has no
///   microphone (read by `JotListening`; `DebugListen` says what each does).
/// - `-StarhopMapZoom <zoom>`: two seconds in, the map zooms to that (read by `MapScreen`).
/// - `-StarhopMapHover "<from title text>,<to title text>"`: that line of the tree looks hovered, so its label
///   shows (read by `MapCanvas`).
/// - `-StarhopMapMode keys|links|onesong`: the Map opens in that view, whatever the window remembered (read by
///   `MapScreen`); the old `network` (the sky, in the arrangement it had) and `tree` (One Song) still work. `-StarhopNetworkShow linked|all` picks the Network's Show; `-StarhopNetworkNoLinks YES`
///   draws the Network as if there were no transitions: in Links, the belt of every song and "No links yet"
///   under the sky; with `-StarhopNetworkShow linked` (Keys or Links), the bare sky, the line and Show All
///   Songs (`SkyNoLinksLine`).
/// - The Star Map (read by `NetworkLayer` and `NetworkModel`, once the sky is placed):
///   `-StarhopNetworkArrangement wheel|constellations`; `-StarhopNetworkSelect <title text>` selects that
///   star (nameplate, lit neighbours, the hub); `-StarhopNetworkRoute "<title>|<title>|..."` shows a route;
///   `-StarhopNetworkMorph YES` switches arrangement once, 2s after the sky is placed (for recording the
///   morph); `-StarhopNetworkDrag <title text>` drags that star 120pt right and 70 down over a second about
///   2s in, holds it 2.5s, then drops it; `-StarhopNetworkSynthetic <count>` draws a made-up library of that
///   many songs instead of the real one, for timing, and `-StarhopNetworkSyntheticLinked <count>` links only
///   that many of them (the rest show in the Keys rim, the Links belt and the "No key yet" cluster).
/// - `-StarhopSoak <step>`: one step of the two-device iCloud sync soak (docs/plans/sync.md, The soak),
///   then the app quits. `-StarhopSoakRun <tag>` names the run (`SoakDriver` has the steps). A soak launch is
///   Starhop Pro, since sync is.
/// - Starhop Pro (App/Pro): `-StarhopPro free|pro|lifetime|lapsed` forces that state and StoreKit isn't asked
///   (read by `ProStore.debugStatus`), and `-StarhopProDate yyyy-MM-dd` gives it About's date (pro: renews then;
///   lapsed: ended then); the UI tests pass `pro` unless a test says otherwise, and Tools/shots/shoot.sh
///   does too. `-StarhopDemoTransitions <n>` leaves the library holding exactly n transitions: made-up ones
///   top it up (between made-up songs once its own run out of pairs), and the last go if it has more, for the
///   free plan's 20. `-StarhopPlans <reason>` opens the plans sheet once the library is in, with that reason
///   (`onboarding`, `transitionLimit`, `setLimit`, `paths`, `booth`, `export`, `sync`, `upgrade`, or
///   `bigImport:<n>`), and `-StarhopPlansScrolled YES` opens it scrolled to the end of its words (read by
///   `PlansSheet`).
/// - Onboarding (App/Onboarding, read by `OnboardingState`): off under any `-Starhop…` flag unless
///   `-StarhopOnboarding YES` (shown at launch whatever the library) or `auto` (the real rules: once, on an
///   empty library), and never with `-StarhopDemoStore`. `-StarhopOnboardingPage <1-4>` opens it on that page
///   with its sky settled.
/// - `-StarhopFlipLayout <seconds>[,<seconds>...]` (iOS): the window swaps compact and regular at each time,
///   as an iPhone Duo folding or opening out does, without moving a hinge (read by `RootView`).
/// - `-StarhopA11yDump <folder>` (iOS): writes the accessibility tree as VoiceOver reads it (traits, hints,
///   custom actions, Voice Control's input labels) when a UI test asks (`AccessibilityDump`).
/// - `-StarhopTouchScreen YES` (Mac): act as if the window were on a touchscreen MacBook (read by
///   `TouchScreenWatch`).
/// - Mac only: `-StarhopWindowSize WxH`, `-StarhopWindowFill <seconds>`, `-StarhopSnapshot <png>`,
///   `-StarhopSnapshotDelay <seconds>` (see `WindowSnapshot`).
/// - Booth (read by `BoothDebugLaunch`, once the library is in): `-StarhopBooth <text>` opens Booth on the
///   first set whose name contains it (from its first song), else the first song whose title does, and
///   `empty` opens the empty state. Then `-StarhopBoothMixed <n>` mixes in the first option n times,
///   `-StarhopBoothUpNext YES|proven|predicted|<song title>` picks Up Next, `-StarhopBoothRequest <title text>` requests
///   that song, and `-StarhopBoothSheet end|night|request` opens that sheet (read by `BoothScreen`).
///   `-StarhopBoothPickAfter <seconds>` picks the first option that long after Booth shows (a pick caught on video).
///   `-StarhopBoothTabletop tabletop|book[,<seconds>]` turns the iPhone Duo's half-open Booth on and stands in for the
///   hinge: half open at 110° with the fold across the middle of the window (or down it), on any device;
///   any other value turns it on with the real hinge (read by `BoothTabletop`).
///   `-StarhopBoothPillSeconds <seconds>` keeps Back's "Back to" up that long instead of five seconds.
///   `-StarhopBoothHistory <n>` seeds n nights ended in the last week (on the library's songs, the newest last
///   night), so Recent Nights and the end sheet's list have some; on its own it leaves Booth closed.
///   `-StarhopBoothReplace YES` asks the replace-night question over the window, as starting Booth from a set
///   page or a song does while a night is open (on the `-StarhopBooth` night, or the first set's, with a song
///   mixed in if none was).
///   `-StarhopBoothDemo YES` adds three made-up transitions out of Now (the best with cues, a technique,
///   bars, a played key and a note), and `-StarhopBoothUpNext proven` makes the best of them Up Next;
///   `-StarhopBoothDemo after` adds them out of the Now the mixes leave instead, and `-StarhopBoothUpNext
///   predicted` makes Could Work's first pick Up Next (Needs a trick, if there's one).
@MainActor
enum DebugLaunch {
    /// Before anything opens the database: `-StarhopReset`.
    static func prepare() {
        // The demo store starts empty at every launch, like a reset: `databaseURL` makes that Demo.sqlite.
        if DebugFlags.bool("StarhopReset") || DebugFlags.isDemoStore {
            LibraryModel.deleteDefaultDatabase()
            UserDefaults.standard.removeObject(forKey: AppModel.lastFocusKey)
            UserDefaults.standard.removeObject(forKey: AppModel.sortKey)
            UserDefaults.standard.removeObject(forKey: BoothStore.openKey)
            UserDefaults.standard.removeObject(forKey: BoothStore.historyKey)
            UserDefaults.standard.removeObject(forKey: RegularRoot.sidebarKey)
            // Onboarding as on a fresh install: not done, and no plans screen owed from a test before. A
            // second launch without the reset reads whether it was done (OnboardingTests).
            UserDefaults.standard.removeObject(forKey: OnboardingState.doneKey)
            UserDefaults.standard.removeObject(forKey: OnboardingState.plansPendingKey)
            // No sample sky left showing from a run before (`-StarhopSample` opens one again).
            UserDefaults.standard.removeObject(forKey: SampleSkyMemory.key)
        }
        #if os(macOS)
        WindowSnapshot.scheduleIfRequested()
        #else
        AccessibilityDump.startIfRequested()
        #endif
    }

    static var appearance: ColorScheme? {
        switch DebugFlags.string("StarhopAppearance")?.lowercased() {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }

    static let showsDropOverlay = DebugFlags.bool("StarhopDrop")

    /// `-StarhopSongScroll sections`: the Song page starts scrolled to its sections.
    static let songScrollsToSections = DebugFlags.string("StarhopSongScroll")?.lowercased() == "sections"

    /// `-StarhopTransitionScroll end`: the transition editor starts scrolled to its foot (Delete Transition).
    static let transitionScrollsToEnd = DebugFlags.string("StarhopTransitionScroll")?.lowercased() == "end"

    /// What `-StarhopGoToQuery` types into Go to Song.
    static let goToSongQuery = DebugFlags.string("StarhopGoToQuery")

    private static var didRun = false

    /// The flags that act on a window, in the order they need: import first, then what to make, then where
    /// to look. `-StarhopScratch` isn't here: `LibraryModel.databaseURL` reads it when the database opens.
    static let windowFlags = [
        "StarhopDemoStore", "StarhopImport", "StarhopImportAgain", "StarhopImportWrong", "StarhopDemoLinks", "StarhopDemoSet",
        "StarhopDemoChain", "StarhopDemoMixSet", "StarhopDemoEmptySet", "StarhopDemoKeyless", "StarhopDemoNoBeat", "StarhopDemoFiles", "StarhopDemoTransitions", "StarhopOrientation", "StarhopSection", "StarhopFocus", "StarhopSort", "StarhopSearch", "StarhopSong", "StarhopInspector",
        "StarhopSet", "StarhopTransition", "StarhopPlay", "StarhopPlayThen", "StarhopGoToSong", "StarhopHop", "StarhopShowInStarMap",
        "StarhopJot", "StarhopRoute", "StarhopPasteNotes", "StarhopPlaylistImportDone", "StarhopReadScreenshots", "StarhopFileReview", "StarhopImportMusic", "StarhopFits", "StarhopLibraryScroll", "StarhopUnreadFiles",
        "StarhopSpotlight", "StarhopSpotlightFind", "StarhopLink", "StarhopOpenShare", "StarhopTryNextOpen", "StarhopVanish", "StarhopRekey",
        "StarhopPlans", "StarhopAbout", "StarhopTapTempo", "StarhopPicker", "StarhopIdeaLookup",
    ]

    /// `-StarhopAbout`: About, or Acknowledgments from it (read by `AboutView` and `StarhopSettingsView`).
    enum AboutMode { case about, acknowledgments }

    static let aboutMode: AboutMode? = {
        guard let value = DebugFlags.string("StarhopAbout") else { return nil }
        if value.lowercased().hasPrefix("ack") { return .acknowledgments }
        return DebugFlags.bool("StarhopAbout") ? .about : nil
    }()

    /// The Mac opens Settings (`-StarhopOpenSettings`, or `-StarhopAbout` for its About tab).
    static var opensSettings: Bool { DebugFlags.bool("StarhopOpenSettings") || aboutMode != nil }

    /// The Mac opens the app menu's About panel (`-StarhopAboutPanel YES`), and its shot is of the panel.
    static var opensAboutPanel: Bool { DebugFlags.bool("StarhopAboutPanel") }

    /// The whole-file queue, for `-StarhopDemoFiles`.
    private static var fileReading: FullTrackQueue?

    /// - Parameters:
    ///   - library: the person's library, which the flags that add or import write to.
    ///   - showing: the library the window's screens show now: the sample sky's while it's up (`-StarhopSample`),
    ///     else `library`. The flags that open or show a song, set, transition or path look there (`shownLibrary`).
    static func run(
        app: AppModel, library: LibraryModel, showing: @escaping @MainActor () -> LibraryModel, importer: ImportModel,
        player: PreviewPlayer, files: FullTrackQueue? = nil
    ) async {
        guard !didRun else { return }
        didRun = true
        fileReading = files
        if DebugFlags.bool("StarhopMute") { player.isMuted = true }
        for flag in windowFlags {
            guard let value = DebugFlags.string(flag) else { continue }
            await apply(flag, value: value, app: app, library: library, showing: showing, importer: importer, player: player)
        }
        if ShareCardDebug.isRequested {
            await ShareCardDebug.run(library: library)
        }
        if PairCardDebug.isRequested {
            await PairCardDebug.run(library: library)
        }
        if WeekCardDebug.isRequested {
            await WeekCardDebug.run(library: library)
        }
        // The sky banner: renders the Star Map with no chrome to a PNG and quits (App/Debug/SkyBanner.swift).
        if SkyBanner.isRequested {
            await SkyBanner.run(app: app, library: library, player: player)
        }
        // Last: the sync soak's step, which quits the app when it's done (App/Debug/SoakDriver.swift).
        if SoakDriver.isActive {
            await SoakDriver.run(library: library)
        }
    }

    /// The library the window's screens show, once it's ready: the sample sky's while it's up, else the person's.
    /// The sample's songs arrive from its own observation a moment after the window opens, so a flag that looked
    /// a title up at once, or in the person's library behind it, found nothing: `-StarhopRoute` opened Go to Song
    /// and `-StarhopSong` opened nothing (art director's gate, 2026-12-01).
    private static func shownLibrary(_ showing: @MainActor () -> LibraryModel) async -> LibraryModel {
        let shown = showing()
        for _ in 0..<125 where shown.phase == .loading {
            try? await Task.sleep(for: .milliseconds(40))
        }
        return shown
    }

    private static func apply(
        _ flag: String, value: String,
        app: AppModel, library: LibraryModel, showing: @MainActor () -> LibraryModel, importer: ImportModel, player: PreviewPlayer
    ) async {
        switch flag {
        case "StarhopDemoStore":
            if DebugFlags.bool(flag) { await DemoStore.load(app: app, library: library, importer: importer) }
        case "StarhopImport":
            let report = await importer.run(fileURL(value), showSheet: DebugFlags.bool("StarhopShowImportSheet"))
            await waitForLibrary(library, songs: 1)
            if let start = report?.chainStartID { app.resetFocus(to: start) }
        case "StarhopImportAgain":
            guard DebugFlags.bool(flag), let first = DebugFlags.string("StarhopImport") else { break }
            try? await Task.sleep(for: .milliseconds(500))
            _ = await importer.run(fileURL(first), showSheet: true)
        case "StarhopImportWrong":
            guard DebugFlags.bool(flag) else { break }
            // A JSON file that isn't a backup, written fresh into the app's tmp folder.
            let url = FileManager.default.temporaryDirectory.appending(path: "Playlist export.json", directoryHint: .notDirectory)
            try? Data(#"{"playlist": "Friday", "tracks": [1, 2, 3]}"#.utf8).write(to: url)
            _ = await importer.run(url, showSheet: true)
        case "StarhopOrientation":
            // `-StarhopOrientation landscape|portrait` (iOS): turns the window, as turning the phone would.
            #if os(iOS)
            // Asked again until the window has turned: while Booth opens, the scene limits itself to portrait for
            // a moment, and a request then is refused without a word (the site's Booth frame came out portrait,
            // 2026-11-28). Its own task, so the flags after it don't wait.
            let landscape = value.lowercased() == "landscape"
            let mask: UIInterfaceOrientationMask = landscape ? .landscapeRight : .portrait
            Task { @MainActor in
                for _ in 0..<10 {
                    try? await Task.sleep(for: .milliseconds(800))
                    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                    if !scenes.isEmpty, scenes.allSatisfy({ $0.effectiveGeometry.interfaceOrientation.isLandscape == landscape }) {
                        break
                    }
                    for scene in scenes {
                        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
                    }
                }
            }
            #endif
        case "StarhopSection":
            if let section = AppSection(rawValue: value.lowercased()) {
                app.show(section)
                // The iPhone has no Add Songs tab: it's pushed on the Library, as the Library's row does.
                if section == .importing, app.isCompact, app.libraryPath.last != .addSongs {
                    app.libraryPath = [.addSongs]
                }
            }
        case "StarhopFocus":
            let shown = await shownLibrary(showing)
            if let song = shown.song(titleContaining: value) {
                app.resetFocus(to: song.id)
                // As if the map had opened on it: Fit once the hop there has landed.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(900))
                    app.requestMap(.fit)
                }
            }
        case "StarhopSort":
            if let sort = SongSort(storageValue: value) { app.sort = sort }
        case "StarhopSearch":
            app.searchText = value
        case "StarhopInspector":
            if DebugFlags.bool(flag) { app.isInspectorPresented = true }
        case "StarhopSong":
            let shown = await shownLibrary(showing)
            if let song = shown.song(titleContaining: value) {
                if let delay = DebugFlags.double("StarhopSongDelay") {
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(delay))
                        app.showSong(song.id)
                    }
                } else {
                    app.showSong(song.id)
                }
            }
        case "StarhopVanish":
            // Another device deleting the song while a page shows it: it's deleted through the editor after
            // `-StarhopVanishDelay` seconds (5 by default), once whatever the other flags opened is up.
            guard let song = library.song(titleContaining: value), let editor = library.database?.editor else { break }
            let delay = DebugFlags.double("StarhopVanishDelay") ?? 5
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(delay))
                _ = try? editor.deleteSongs(ids: [song.id])
            }
        case "StarhopRekey":
            // The Apple Music backfill (or a sync from another device) re-keying songs while a page shows them:
            // after `-StarhopRekeyDelay` seconds (5), each song, by title, moves to an `am:` ID in the store,
            // as the backfill does: its transitions and set slots move, the old song is tombstoned and an
            // alias is left. Titles are separated by `|`. Nothing tells the app's own backfill queue.
            guard let database = library.database else { break }
            let songs = value.split(separator: "|").compactMap { library.song(titleContaining: String($0)) }
            let delay = DebugFlags.double("StarhopRekeyDelay") ?? 5
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(delay))
                for (index, song) in songs.enumerated() {
                    let candidate = CatalogCandidate(appleMusicId: "99000\(index)", title: song.title, artist: song.artist)
                    _ = try? database.songs.replace(song.id, with: Song(candidate: candidate, at: Date()), at: Date())
                }
            }
        case "StarhopPlay":
            if let song = library.song(titleContaining: value) { player.play(song, from: DebugFlags.double("StarhopPlayFrom")) }
        case "StarhopPlayThen":
            if let song = library.song(titleContaining: value) {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2))
                    player.play(song)
                }
            }
        case "StarhopDemoLinks":
            await addDemoLinks(around: value, library: library)
        case "StarhopDemoTransitions":
            if let count = Int(value) { await setDemoTransitions(count, library: library) }
        case "StarhopPlans":
            if let reason = plansReason(value) { app.presentPlans(reason) }
        case "StarhopDemoSet":
            if DebugFlags.bool(flag) { await addDemoSet(library: library) }
        case "StarhopDemoChain":
            if DebugFlags.bool(flag) { await addDemoChain(library: library) }
        case "StarhopDemoMixSet":
            if DebugFlags.bool(flag) { await addDemoMixSet(library: library) }
        case "StarhopDemoEmptySet":
            if DebugFlags.bool(flag) { await addDemoEmptySet(library: library) }
        case "StarhopDemoNoBeat":
            if DebugFlags.bool(flag) { await addDemoNoBeat(library: library) }
        case "StarhopDemoKeyless":
            let pending = value.lowercased() == "pending"
            guard pending || DebugFlags.bool(flag) else { break }
            await addDemoKeyless(library: library, pending: pending)
        case "StarhopDemoFiles":
            if let mode = DebugFileStates.Mode(rawValue: value.lowercased()), let fileReading {
                await DebugFileStates.add(mode, library: library, files: fileReading)
            }
        case "StarhopSet":
            let shown = await shownLibrary(showing)
            // The set list arrives from its own observation, a moment after the library is ready.
            for _ in 0..<50 where shown.setlists.isEmpty {
                try? await Task.sleep(for: .milliseconds(40))
            }
            if let setlist = shown.setlists.first(where: { $0.name.localizedStandardContains(value) }) {
                // On iPad and the Mac the detail stack drops a page pushed in the same turn as its section
                // comes in, so bring the section in first and push the page once it has settled.
                app.show(.sets)
                try? await Task.sleep(for: .milliseconds(400))
                app.showSet(setlist.id)
                if let row = Int(DebugFlags.string("StarhopSetRow") ?? ""), setlist.items.indices.contains(row - 1) {
                    try? await Task.sleep(for: .milliseconds(400))
                    app.selectedSetItemID = setlist.items[row - 1].itemID
                }
            }
        case "StarhopAbout":
            #if os(iOS)
            guard aboutMode != nil else { break }
            try? await Task.sleep(for: .milliseconds(500))
            app.debugSurface = .about
            #endif
        case "StarhopTapTempo":
            guard DebugFlags.bool(flag), let title = DebugFlags.string("StarhopSong") else { break }
            let shown = await shownLibrary(showing)
            await waitForLibrary(shown, songs: 1)
            guard let song = shown.song(titleContaining: title) else { break }
            // After the Song page is up, so the sheet sits over it.
            try? await Task.sleep(for: .milliseconds(900))
            app.debugSurface = .tapTempo(song)
        case "StarhopPicker":
            let shown = await shownLibrary(showing)
            await waitForLibrary(shown, songs: 1)
            let song = DebugFlags.string("StarhopFocus").flatMap { shown.song(titleContaining: $0)?.id } ?? app.focusID
            guard let song else { break }
            try? await Task.sleep(for: .milliseconds(900))
            switch value.lowercased() {
            case "after": app.requestPicker(.next(from: song))
            case "before": app.requestPicker(.before(to: song))
            default: break
            }
        case "StarhopIdeaLookup":
            guard DebugFlags.bool(flag) else { break }
            let shown = await shownLibrary(showing)
            await waitForLibrary(shown, songs: 1)
            for _ in 0..<50 where shown.ideas.isEmpty {
                try? await Task.sleep(for: .milliseconds(40))
            }
            try? await Task.sleep(for: .milliseconds(500))
            app.debugSurface = .ideaLookup(shown.ideas.first?.text ?? "Radw → Joost?")
        case "StarhopTransition":
            let shown = await shownLibrary(showing)
            await waitForLibrary(shown, songs: 1)
            for _ in 0..<50 where shown.transitions.isEmpty {
                try? await Task.sleep(for: .milliseconds(40))
            }
            let titles = value.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if titles.count == 2, let from = shown.song(titleContaining: titles[0]),
               let to = shown.song(titleContaining: titles[1]),
               var transition = shown.transitions.first(where: { $0.from == from.id && $0.to == to.id }) {
                if let cue = DebugFlags.double("StarhopCueIn"), let database = shown.database {
                    transition.inAt = cue
                    try? database.transitions.save(transition)
                    for _ in 0..<50 where shown.transition(transition.id)?.inAt != cue {
                        try? await Task.sleep(for: .milliseconds(40))
                    }
                }
                app.editTransition(transition.id)
            }
        case "StarhopGoToSong":
            if DebugFlags.bool("StarhopGoToSong") {
                app.section = .map
                try? await Task.sleep(for: .milliseconds(600))
                app.isGoToSongPresented = true
            }
        case "StarhopFileReview":
            try? await Task.sleep(for: .milliseconds(500))
            // `longest` names the library's songs: wait for the import at launch to bring them (10s at most).
            if value.lowercased() == "longest" {
                for _ in 0..<40 where library.songs.isEmpty {
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
            importer.review = ImportReviewFixtures.review(value, songs: library.songs)
        case "StarhopImportMusic":
            try? await Task.sleep(for: .milliseconds(500))
            importer.importFiles(value.split(separator: "|").map { fileURL(String($0)) })
        case "StarhopPasteNotes":
            if DebugFlags.bool(flag) {
                try? await Task.sleep(for: .milliseconds(500))
                app.isPasteNotesPresented = true
            }
        case "StarhopPlaylistImportDone":
            // The Apple Music import's done page, as if these playlists had come in as sets: the sheet opens and
            // goes straight there (`PlaylistImportView`, `PlaylistImportModel.debugFinish`).
            try? await Task.sleep(for: .milliseconds(500))
            app.isPlaylistImportPresented = true
        case "StarhopReadScreenshots":
            // `-StarhopReadScreenshots "a.png|b.png"`: Read Screenshots with these images (paths, or names in
            // the app's tmp folder), as if picked; the package's test fixtures are made for it
            // (Packages/StarhopSources/Tests/StarhopSourcesTests/Screenshots/Fixtures).
            try? await Task.sleep(for: .milliseconds(500))
            app.readScreenshots(value.split(separator: "|").compactMap { try? Data(contentsOf: fileURL(String($0))) })
        case "StarhopRoute":
            // `-StarhopRoute "<title>|<title>"`: Find a Path between two songs, in the library the window shows (the
            // sample's, under `-StarhopSample`): with neither found, Find a Path opens Go to Song for From.
            let shown = await shownLibrary(showing)
            let titles = value.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            try? await Task.sleep(for: .milliseconds(500))
            app.routeRequest = AppModel.RouteRequest(
                fromID: titles.first.flatMap { shown.song(titleContaining: $0)?.id },
                toID: titles.count > 1 ? shown.song(titleContaining: titles[1])?.id : nil
            )
        case "StarhopJot":
            // `-StarhopJot open` opens Jot a Transition; "<from title>|<into title>" opens it with both songs
            // in, as Try Next does; any other value is typed into From.
            await waitForLibrary(library, songs: 1)
            try? await Task.sleep(for: .milliseconds(500))
            let titles = value.split(separator: "|").map(String.init)
            if value == "open", TakeDirector.selected?.name == .jotType {
                app.jotRequest = AppModel.JotRequest(fromSongID: nil)
            } else if titles.count == 2, let from = library.song(titleContaining: titles[0]), let into = library.song(titleContaining: titles[1]) {
                app.jotRequest = AppModel.JotRequest(fromSongID: from.id, toSongID: into.id)
            } else {
                app.jotRequest = AppModel.JotRequest(fromSongID: app.jotStartSongID, text: value == "open" ? nil : value)
            }
        case "StarhopLibraryScroll":
            let shown = await shownLibrary(showing)
            await waitForLibrary(shown, songs: 1)
            try? await Task.sleep(for: .milliseconds(800))
            if let song = shown.song(titleContaining: value) { app.libraryScrollTarget = [song.id] }
        case "StarhopFits":
            // `-StarhopFits <title text>`: the Library's Fits filter on that song.
            let shown = await shownLibrary(showing)
            await waitForLibrary(shown, songs: 1)
            if let song = shown.song(titleContaining: value) { app.showFits(song.id) }
        case "StarhopUnreadFiles":
            // `-StarhopUnreadFiles YES`: the Couldn't Read list, as opening the notice shows it.
            if DebugFlags.bool(flag) { app.showUnreadFiles() }
        case "StarhopSpotlight":
            await waitForLibrary(library, songs: 1)
            let titles = value.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            let songs = titles.compactMap { library.song(titleContaining: $0) }
            let link: StarhopLink?
            if songs.count == 2 {
                link = library.transitions.first { $0.from == songs[0].id && $0.to == songs[1].id }.map { .transition($0.id) }
            } else {
                link = songs.first.map { .song($0.id) }
            }
            guard let link else { break }
            let activity = NSUserActivity(activityType: CSSearchableItemActionType)
            activity.userInfo = [CSSearchableItemActivityIdentifier: link.url.absoluteString]
            try? await Task.sleep(for: .milliseconds(500))
            if let followed = StarhopLink(activity: activity) { await app.open(followed, library: library) }
        case "StarhopSpotlightFind":
            // Waits up to 45 seconds for the indexer to send the library. After a test runner's reinstall the
            // phone's search daemon spends about 23s deleting the old runner's items, and the app's own
            // delete waits behind it (2026-11-18).
            await waitForLibrary(library, songs: 1)
            for _ in 0..<90 {
                if let identifier = await spotlightItems(titled: value).first, let link = StarhopLink(string: identifier) {
                    await app.open(link, library: library)
                    break
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
        case "StarhopLink":
            try? await Task.sleep(for: .milliseconds(500))
            if let link = StarhopLink(string: value) { await app.open(link, library: library) }
        case "StarhopOpenShare":
            if let url = await SharedLinkDebug.url(for: value, library: library) {
                await app.open(.shared(url), library: library)
            }
        case "StarhopTryNextOpen":
            for _ in 0..<40 {
                if let pair = TryNextStore.read()?.pair(on: .now), library.song(pair.from.id) != nil {
                    await app.open(pair.link, library: library)
                    break
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
        case "StarhopHop":
            let shown = await shownLibrary(showing)
            if let song = shown.song(titleContaining: value) {
                let delay = DebugFlags.double("StarhopHopDelay") ?? 2.5
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(delay))
                    app.focus(on: song.id)
                }
            }
        case "StarhopShowInStarMap":
            let shown = await shownLibrary(showing)
            if let song = shown.song(titleContaining: value) {
                let delay = DebugFlags.double("StarhopShowInStarMapDelay") ?? 2.5
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(delay))
                    app.showOnMap(song.id)
                }
            }
        default:
            break
        }
    }

    /// `-StarhopDemoLinks`: made-up transitions around one song, between songs of the library, so the map
    /// shows a busy focus: five after it, four into it, and a few one step further, with mixed ratings and
    /// statuses. Debug builds only, in the database the shots start from scratch.
    private static func addDemoLinks(around title: String, library: LibraryModel) async {
        guard let center = library.song(titleContaining: title), let database = library.database else { return }
        // Songs with no transitions first, then the rest, so the made-up links read as new neighbours.
        let unlinked = library.songs.filter { song in
            song.id != center.id && library.graph.outEdges(song.id).isEmpty && library.graph.inEdges(song.id).isEmpty
        }
        let linked = library.songs.filter { song in song.id != center.id && !unlinked.contains { $0.id == song.id } }
        let others = unlinked + linked
        guard others.count >= 12 else { return }
        let after = Array(others.prefix(5)), before = Array(others.dropFirst(5).prefix(4))
        let further = Array(others.dropFirst(9))
        let statuses: [TransitionStatus] = [.played, .tested, .idea, .heard, .tested]
        var links: [StarhopCore.Transition] = []
        for (i, song) in after.enumerated() {
            links.append(StarhopCore.Transition(from: center.id, to: song.id, rating: Rating([4, 3, 0, 0, 2][i]), status: statuses[i]))
        }
        for (i, song) in before.enumerated() {
            links.append(StarhopCore.Transition(from: song.id, to: center.id, rating: Rating([5, 0, 2, 0][i]), status: statuses[(i + 1) % 5]))
        }
        links.append(StarhopCore.Transition(from: after[0].id, to: further[0].id, rating: 3, status: .tested))
        links.append(StarhopCore.Transition(from: after[0].id, to: further[1].id, status: .idea))
        links.append(StarhopCore.Transition(from: after[1].id, to: further[2].id, kind: .mashup, status: .idea))
        links.append(StarhopCore.Transition(from: further[0].id, to: before[0].id, rating: 1, status: .tested))
        let count = library.transitions.count
        for link in links { try? database.transitions.save(link) }
        for _ in 0..<50 where library.transitions.count < count + links.count {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    /// `-StarhopDemoTransitions <n>`: exactly n live transitions, for the free plan's limit. Made-up ones go in
    /// between the library's songs, in order, and between made-up songs once those run out of pairs; past n,
    /// the last ones listed are deleted. Debug builds only.
    private static func setDemoTransitions(_ target: Int, library: LibraryModel) async {
        guard target >= 0, let database = library.database, let live = try? database.transitions.all() else { return }
        if live.count > target {
            for transition in live.suffix(live.count - target) { _ = try? database.transitions.delete(id: transition.id) }
        } else if live.count < target {
            var songIDs = ((try? database.songs.songs()) ?? []).map(\.id)
            var taken = Set(live.map(\.id))
            var made: [StarhopCore.Transition] = []
            var extra = 0
            while live.count + made.count < target {
                let open = songIDs.lazy.flatMap { from in songIDs.lazy.map { (from, $0) } }
                    .first { $0.0 != $0.1 && !taken.contains(TransitionID.make(from: $0.0, to: $0.1, kind: .transition)) }
                guard let (from, to) = open else {
                    extra += 1
                    let song = Song(id: "debug-limit-\(extra)", title: "Made-up Song \(extra)", artist: "Starhop Demo", addedAt: Date())
                    guard (try? database.songs.save(song)) != nil else { return }
                    songIDs.append(song.id)
                    continue
                }
                let transition = StarhopCore.Transition(from: from, to: to, status: .idea)
                taken.insert(transition.id)
                made.append(transition)
            }
            for transition in made { try? database.transitions.save(transition) }
        }
        for _ in 0..<100 where library.transitions.count != target {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    /// `-StarhopPlans <reason>`'s reason.
    private static func plansReason(_ value: String) -> PlansReason? {
        if value.hasPrefix("bigImport:"), let count = Int(value.dropFirst("bigImport:".count)) {
            return .bigImport(transitions: count)
        }
        switch value {
        case "onboarding": return .onboarding
        case "transitionLimit": return .transitionLimit
        case "setLimit": return .setLimit
        case "paths": return .paths
        case "booth": return .booth
        case "export": return .export
        case "sync": return .sync
        case "upgrade": return .upgrade
        default: return nil
        }
    }

    /// `-StarhopDemoSet`: the longest chain from the start of the map as a set, through the existing
    /// repository, so the Sets screens have something to show. Once: a database that already holds a set
    /// of that name is left as it is. Debug builds only.
    private static func addDemoSet(library: LibraryModel) async {
        let name = "Longest chain"
        guard let start = library.chainStartID, let database = library.database else { return }
        // Asked of the database, not `library.setlists`, which may not have arrived yet.
        if let existing = try? database.setlists.all(), existing.contains(where: { $0.name == name }) { return }
        let chain = library.graph.longestChain(from: start)
        let setlist = Setlist(kind: .set, name: name, items: chain.nodes.map { SetItem(songID: $0) })
        guard (try? database.setlists.save(setlist)) != nil else { return }
        for _ in 0..<50 where library.setlist(setlist.id) == nil {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    /// `-StarhopDemoChain`: a chain "Into Ritual" of brand new chanel$, Wasted and Ritual, so the Sets list
    /// shows both kinds. Songs that aren't in the library fall back to the start of the longest chain.
    /// Once: a database that already holds a chain of that name is left as it is. Debug builds only.
    private static func addDemoChain(library: LibraryModel) async {
        let name = "Into Ritual"
        guard let database = library.database else { return }
        if let existing = try? database.setlists.all(), existing.contains(where: { $0.name == name }) { return }
        let titled = ["brand new chanel$", "Wasted", "Ritual"].compactMap { library.song(titleContaining: $0)?.id }
        var songIDs = titled
        if titled.count < 3 {
            guard let start = library.chainStartID else { return }
            songIDs = Array(library.graph.longestChain(from: start).nodes.prefix(3))
        }
        guard !songIDs.isEmpty else { return }
        let chain = Setlist(kind: .chain, name: name, items: songIDs.map { SetItem(songID: $0) })
        guard (try? database.setlists.save(chain)) != nil else { return }
        for _ in 0..<50 where library.setlist(chain.id) == nil {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    /// A set named "Mix check" of four songs with no transitions between them, so every line between two
    /// songs shows the mix check: Wasted, Messy, Say My Name and Get Lucky (or the four songs after the
    /// first in title order when the library hasn't those). Once.
    private static func addDemoMixSet(library: LibraryModel) async {
        let name = "Mix check"
        guard let database = library.database else { return }
        if let existing = try? database.setlists.all(), existing.contains(where: { $0.name == name }) { return }
        var songIDs = ["Wasted", "Messy", "Say My Name", "Get Lucky"].compactMap { library.song(titleContaining: $0)?.id }
        if songIDs.count < 4 {
            songIDs = Array(library.songs.dropFirst().prefix(4).map(\.id))
        }
        guard !songIDs.isEmpty else { return }
        let set = Setlist(kind: .set, name: name, items: songIDs.map { SetItem(songID: $0) })
        guard (try? database.setlists.save(set)) != nil else { return }
        for _ in 0..<50 where library.setlist(set.id) == nil {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    /// `-StarhopDemoEmptySet`: "Friday warm-up", a set with no songs, so its page shows the empty state.
    private static func addDemoEmptySet(library: LibraryModel) async {
        let name = "Friday warm-up"
        guard let database = library.database else { return }
        if let existing = try? database.setlists.all(), existing.contains(where: { $0.name == name }) { return }
        let set = Setlist(kind: .set, name: name, items: [])
        guard (try? database.setlists.save(set)) != nil else { return }
        for _ in 0..<50 where library.setlist(set.id) == nil {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    /// `-StarhopDemoNoBeat`: "Drift Glass", a song whose preview was read for a tempo and had no steady beat:
    /// a key and energy estimated from the preview at the current analyzer version, and no BPM.
    private static func addDemoNoBeat(library: LibraryModel) async {
        guard let database = library.database, library.song("debug-no-beat") == nil else { return }
        let date = Date(timeIntervalSince1970: 1_763_400_000)
        let song = Song(
            id: "debug-no-beat", title: "Drift Glass", artist: "Starhop Demo",
            key: ResolvedValue(value: Camelot.fromCamelot(CamelotKey(number: 4, letter: .a)), source: .previewEstimate,
                               confidence: 0.7, date: date, analyzerVersion: Analyzer.version),
            energy: ResolvedValue(value: 3, source: .previewEstimate, confidence: 0.7, date: date, analyzerVersion: Analyzer.version),
            addedAt: date
        )
        try? database.songs.save(song)
        for _ in 0..<50 where library.song(song.id) == nil {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    /// `-StarhopDemoKeyless`: songs with no transitions, eight with keys and five with none (no preview, so
    /// nothing analyses them), through the existing repository, in the database the shots start from. With
    /// `pending`, the five read as waiting (`KeyFinding.debugWaitingIDs`); `-StarhopDemoKeyArrives` later
    /// gives the first a key, as an analysis would.
    private static func addDemoKeyless(library: LibraryModel, pending: Bool) async {
        guard let database = library.database else { return }
        let date = Date(timeIntervalSince1970: 1_763_400_000)
        func key(_ number: Int, _ letter: CamelotKey.Letter, bpm: Double) -> (ResolvedValue<MusicalKey>, ResolvedValue<Double>) {
            (
                ResolvedValue(value: Camelot.fromCamelot(CamelotKey(number: number, letter: letter)), source: .previewEstimate, confidence: 0.8, date: date),
                ResolvedValue(value: bpm, source: .previewEstimate, confidence: 0.8, date: date)
            )
        }
        let keyed: [(String, Int, CamelotKey.Letter, Double)] = [
            ("Harbour Lights", 1, .b, 122), ("Paper Moons", 3, .a, 124), ("Slow Satellite", 5, .b, 118),
            ("Glass Garden", 7, .a, 126), ("Afterhours Tram", 8, .b, 128), ("Velvet Static", 10, .a, 120),
            ("Northern Signal", 11, .b, 125), ("Low Tide Radio", 12, .a, 123),
        ]
        let keyless = ["Neon Weather", "Quiet Engines", "Saltwater Tape", "Midnight Ferry", "Copper Skyline"]
        var songs: [Song] = []
        for (i, entry) in keyed.enumerated() {
            let values = key(entry.1, entry.2, bpm: entry.3)
            songs.append(Song(
                id: "debug-unlinked-\(i + 1)", title: entry.0, artist: "Starhop Demo", bpm: values.1, key: values.0,
                addedAt: date
            ))
        }
        for (i, title) in keyless.enumerated() {
            songs.append(Song(id: "debug-keyless-\(i + 1)", title: title, artist: "Starhop Demo", addedAt: date))
        }
        // Before the songs arrive, so the first look at them already reads them as waiting.
        if pending {
            KeyFinding.debugWaitingIDs = Set(keyless.indices.map { "debug-keyless-\($0 + 1)" })
        }
        let have = Set(library.songs.map(\.id))
        let count = library.songs.count
        let fresh = songs.filter { !have.contains($0.id) }
        for song in fresh { try? database.songs.save(song) }
        for _ in 0..<50 where library.songs.count < count + fresh.count {
            try? await Task.sleep(for: .milliseconds(40))
        }
        if let delay = DebugFlags.double("StarhopDemoKeyArrives") {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(delay))
                guard var song = library.song("debug-keyless-1"), song.effectiveKey == nil else { return }
                let values = key(9, .b, bpm: 121)
                song.key = values.0
                song.bpm = values.1
                song.updatedAt = Date()
                KeyFinding.debugWaitingIDs.remove(song.id)
                try? database.songs.save(song)
            }
        }
    }

    /// The identifiers of this app's Spotlight items titled exactly `title`, from Core Spotlight's own index
    /// (`-StarhopSpotlightFind`).
    /// Nonisolated, with Sendable handlers: CoreSpotlight calls them on its own queue, and a closure that
    /// inherited the main actor trapped there (`dispatch_assert_queue`).
    private nonisolated static func spotlightItems(titled title: String) async -> [String] {
        final class Found: @unchecked Sendable {
            let lock = NSLock()
            var identifiers: [String] = []
        }
        let found = Found()
        let escaped = title.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let context = CSSearchQueryContext()
        context.fetchAttributes = ["title"]
        let query = CSSearchQuery(queryString: "title == \"\(escaped)\"", queryContext: context)
        let identifiers = await withCheckedContinuation { continuation in
            query.foundItemsHandler = { @Sendable items in
                found.lock.withLock { found.identifiers += items.map(\.uniqueIdentifier) }
            }
            query.completionHandler = { @Sendable _ in
                continuation.resume(returning: found.lock.withLock { found.identifiers })
            }
            query.start()
        }
        // The query runs only while something holds it.
        withExtendedLifetime(query) {}
        return identifiers
    }

    /// A path, or a file name in the app's tmp folder.
    private static func fileURL(_ value: String) -> URL {
        value.hasPrefix("/")
            ? URL(fileURLWithPath: value)
            : FileManager.default.temporaryDirectory.appending(path: value, directoryHint: .notDirectory)
    }

    /// The observation delivers an import a moment after it commits.
    private static func waitForLibrary(_ library: LibraryModel, songs: Int) async {
        for _ in 0..<50 where library.songs.count < songs {
            try? await Task.sleep(for: .milliseconds(40))
        }
    }
}
#endif
