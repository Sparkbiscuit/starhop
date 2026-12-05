import Foundation
import Observation
import StarhopCore

/// What one window shows (docs/design/m0-screens.md, Shell): the section, the map's focus and its
/// history, the Library's selection, sort and search, and whether the inspector is open. Both roots read
/// it, so resizing between compact and regular loses nothing. Each window has its own.
@Observable @MainActor
final class AppModel {
    var section: AppSection = .map {
        didSet {
            guard section != oldValue else { return }
            // A song or transition open in the inspector belongs to the section it was opened in: on Sets,
            // Ideas or Import an old map song would otherwise take Space, N and the inspector.
            inspectedTransitionID = nil
            inspectedSongID = nil
        }
    }

    /// The song in the middle of the map.
    private(set) var focusID: String?
    private(set) var backHistory: [String] = []
    private(set) var forwardHistory: [String] = []

    /// The Library's selected rows (iPad and Mac). Choosing a row shows its song in the inspector, so it
    /// also closes a transition the inspector was showing.
    var selection: Set<String> = [] {
        didSet {
            guard selection != oldValue else { return }
            inspectedTransitionID = nil
            // A song opened in the inspector lasts while its row is selected.
            if section == .library, let inspectedSongID, !selection.contains(inspectedSongID) {
                self.inspectedSongID = nil
            }
        }
    }
    var sort: SongSort {
        didSet { UserDefaults.standard.set(sort.storageValue, forKey: Self.sortKey) }
    }
    var searchText = ""
    /// The Library's "fits the selected song" filter (docs/spec/design.md, Library): while set, the Library
    /// shows only the songs the mix check says could come next after this one, best first.
    var fitsSongID: String?

    /// Filters the Library to the songs that could come next after `id`, and shows it.
    func showFits(_ id: String) {
        fitsSongID = id
        showsUnreadFiles = false
        if isCompact {
            libraryPath.removeAll()
        }
        section = .library
    }

    /// The Library's Couldn't Read filter (docs/design/analyzer-states.md, 16): only the songs whose music
    /// files couldn't be read, in the user's sort.
    var showsUnreadFiles = false

    /// Filters the Library to the songs whose files couldn't be read, and shows it.
    func showUnreadFiles() {
        showsUnreadFiles = true
        fitsSongID = nil
        if isCompact {
            libraryPath.removeAll()
        }
        section = .library
    }

    /// Locate File…: the song whose music file the file picker is finding. The picker shows while it's set.
    var locatingFileSongID: String?

    /// Bumped to ask the Library to focus its search field (⌘F).
    private(set) var searchFocusRequest = 0

    /// The inspector on iPad and Mac: a song or a transition. Never open at launch.
    var isInspectorPresented = false
    /// A song opened in the inspector (`showSong`): the focus card's ›, a neighbour's Show Song, the player
    /// bar. It lasts until what's on screen changes: the section, the map's song (the focus in One Song, the
    /// selected star in the sky), the Library's selection, or the set page's.
    private(set) var inspectedSongID: String?
    /// The transition the inspector shows instead of a song, set by `editTransition`. It lasts until
    /// another section or Library row is chosen, or something sets it back to nil (the editor's way back
    /// to the song).
    var inspectedTransitionID: String?

    /// The transition the iPhone's sheet shows, set by `editTransition` and cleared by the sheet's Done (or
    /// by anything that sets it back to nil). A sheet, since editing is a modal task, from whichever tab
    /// opened it. Going regular moves it to the inspector.
    var presentedTransition: PresentedTransition?

    struct PresentedTransition: Identifiable, Hashable, Sendable {
        /// The transition's ID.
        let id: String
    }

    /// A path shown in the sky (Find a Path's Show in the Sky): its stars lit, the rest dim. Nil for none.
    var skyRoute: [String]?
    /// The Star Map is showing the sky (not a song's tree), and the star selected there, if any. MapScreen
    /// keeps these, so Jot and Find a Path start from the selected star.
    var isSkyShowing = false {
        didSet { if isSkyShowing != oldValue { inspectedSongID = nil } }
    }
    var skySelectionID: String? {
        didSet { if skySelectionID != oldValue { inspectedSongID = nil } }
    }

    /// The song the Star Map is on (docs/design/usability-1.md, 1): the selected star in the sky, the focus in
    /// One Song. The inspector, the Song menu and Jot follow it.
    var mapSongID: String? {
        isSkyShowing ? skySelectionID : focusID
    }

    /// Find a Path (`RouteSheet`), up while this is set: from a song, or between two.
    var routeRequest: RouteRequest?

    struct RouteRequest: Identifiable, Hashable, Sendable {
        let id = UUID()
        var fromID: String?
        var toID: String?
    }

    /// Find a Path, from the song you're on (or the one song selected), to one you'll pick.
    func findPath(from fromID: String? = nil, to toID: String? = nil) {
        // Booth's cover is up: a sheet on the window under it would wait there until End Night.
        guard !isBoothPresented else { return }
        // Paths to a request are Pro: every way in (the menus, the map, the Library, Song) comes through here.
        guard allows(.feature(.paths)) else { return }
        routeRequest = RouteRequest(fromID: fromID ?? jotStartSongID, toID: toID)
    }

    /// Booth's full-screen cover (iPhone and iPad; the Mac opens its Booth window instead). While it's up the
    /// player bar is hidden, and Booth stopped the preview as it opened: Booth never makes sound.
    var isBoothPresented = false

    /// Paste Notes (`PasteNotesSheet`): rough notes in, reviewed, imported.
    var isPasteNotesPresented = false

    /// Read Screenshots' picker (docs/design/screenshot-import.md): Photos on iPhone and iPad, an open panel
    /// on the Mac.
    var isScreenshotPickerPresented = false

    /// Screenshots picked or dropped, waiting for Paste Notes' sheet to read them.
    var pendingScreenshots: ScreenshotBatch?

    struct ScreenshotBatch: Identifiable {
        let id = UUID()
        let images: [Data]
    }

    /// Reads screenshots (the first ten) in Paste Notes' sheet, opening it if it isn't up.
    func readScreenshots(_ images: [Data]) {
        guard !images.isEmpty, !isBoothPresented else { return }
        pendingScreenshots = ScreenshotBatch(images: Array(images.prefix(ScreenshotReading.limit)))
        isPasteNotesPresented = true
    }

    /// A set or path opened from a share link (docs/design/share-links.md): the shared sheet, over wherever the
    /// window is (`ReceivedShareSheet`).
    var receivedShare: ReceivedShare?

    struct ReceivedShare: Identifiable {
        let id = UUID()
        let url: URL
        let reading: SharedLink.Reading
    }

    /// Add from Apple Music (`PlaylistImportView`): his library playlists, into the library and a set.
    var isPlaylistImportPresented = false

    /// Jot a Transition (`JotSheet`), up while this is set: Add's tap, ⌘N, the Home Screen quick action.
    var jotRequest: JotRequest?

    /// Listen asked for from outside while Jot is already open: the open sheet listens in its first empty
    /// field (`JotSheet`).
    var jotListenNudge: UUID?

    struct JotRequest: Identifiable, Hashable, Sendable {
        let id = UUID()
        /// The song the jot starts from: the one you're on, when there is one.
        let fromSongID: String?
        /// Text to start From with, as if typed (the debug harness; later, what Apple Music is playing).
        var text: String?
        /// The song the jot goes into, when it's already chosen (Try Next on the Song page).
        var toSongID: String?
        /// From starts listening as Jot opens (`starhop://listen`, the Listen quick action and control).
        var listens = false
    }

    /// Opens Jot a Transition, starting from the song you're on: the map's focus while the tree shows, or
    /// the one song selected in the Library.
    func jot() {
        requestJot(JotRequest(fromSongID: jotStartSongID))
    }

    /// Opens Jot with `request`, unless the free plan is full (the plans sheet comes up instead). Every way
    /// into Jot comes through here: Add, ⌘N, a song's Jot, Try Next, the links, Siri, the quick action and
    /// the controls (`jotFromOutside`).
    func requestJot(_ request: JotRequest) {
        // Bought from the plans sheet: Jot opens as asked.
        guard allows(.newTransition, onPro: { [weak self] in self?.jotRequest = request }) else { return }
        jotRequest = request
    }

    /// The song a jot starts from here, if any.
    var jotStartSongID: String? {
        switch section {
        case .map: !mapPath.isEmpty ? nil : mapSongID
        case .library: selection.count == 1 ? selection.first : nil
        case .sets, .ideas, .importing: nil
        }
    }

    /// The iPhone navigation stacks, one per tab. On iPad and the Mac only `setsPath` is used, by the
    /// detail column's stack while Sets shows; songs and transitions open in the inspector there.
    var mapPath: [AppRoute] = []
    var libraryPath: [AppRoute] = []
    var setsPath: [AppRoute] = [] {
        didSet {
            // A selected song belongs to the set page it was selected on.
            if setsPath.last != oldValue.last {
                selectedSetItemID = nil
                inspectedSongID = nil
            }
        }
    }

    /// The song selected on the set page on screen, by slot ID (`SetItem.itemID`), so the Set menu's Move
    /// Up, Move Down and Remove from Set and the Edit menu's Delete (⌫) act on it. The set page (packet E1)
    /// sets it from its List's selection; leaving the page clears it.
    var selectedSetItemID: String? {
        // Choosing a slot shows its song (`showSong`, after this); clearing it leaves the page with nothing
        // selected, which collapses the inspector (`inspectorShown`).
        didSet { if selectedSetItemID != oldValue { inspectedSongID = nil } }
    }

    /// The idea selected in Ideas, so Delete (⌫) deletes it. The Ideas screen (packet H) sets it from its
    /// List's selection.
    var selectedIdeaID: String?

    /// Rename (Set menu, and New Set's "ready to rename"): a one-off request the set page answers by
    /// starting its rename (`RenameButton`'s action, or focusing its title), then clears with
    /// `clearRenameSetRequest()`.
    private(set) var renameSetRequest: SetRequest?

    /// Delete Set (Set menu): a one-off request the set page answers with its `confirmationDialog`, then
    /// clears with `clearDeleteSetRequest()`. Deleting a set always asks (docs/design/m1-screens.md, Undo
    /// and deleting), so nothing deletes one without the page.
    private(set) var deleteSetRequest: SetRequest?

    struct SetRequest: Equatable, Identifiable, Sendable {
        /// The set or chain's ID.
        let setID: String
        let id = UUID()
    }

    /// Delete Song (a song's trailing swipe and context menu in the Library, ⌫ on its table): a one-off
    /// request the Library answers with its `confirmationDialog`, then clears with `clearDeleteSongRequest()`.
    /// Deleting a song always asks, since every transition touching it goes with it.
    private(set) var deleteSongRequest: SongRequest?

    struct SongRequest: Equatable, Identifiable, Sendable {
        /// The song's ID.
        let songID: String
        let id = UUID()
    }

    /// The Song Picker this window shows, or nil. `PickerHost` presents it (packet D maps it to the
    /// picker); anything can ask for one with `requestPicker(_:)`.
    var pickerIntent: PickerIntent?

    /// What the Song Picker is for (docs/design/m1-screens.md, Adding a transition).
    enum PickerIntent: Hashable, Identifiable, Sendable {
        /// Add Next…: a transition out of this song.
        case next(from: String)
        /// Add Before…: a transition into this song.
        case before(to: String)
        /// Add Songs…: slots at the end of this set or chain.
        case addToSet(setID: String)

        var id: Self { self }
    }

    /// What Delete (⌫, and Edit > Delete on the Mac) acts on (`LibraryActions.deletableSelection(in:)`).
    enum DeletableSelection: Hashable, Sendable {
        case setItem(setID: String, itemID: String)
        case idea(String)
        /// The Library's one selected song (iPad and the Mac), which asks first.
        case song(String)
    }

    /// Go to Song (⌘K): a sheet on iPhone, a popover elsewhere. The Map shows it.
    var isGoToSongPresented = false

    #if DEBUG
    /// The screen a debug launch flag opened over the window (`DebugSurfaceHost`, App/Debug).
    var debugSurface: DebugSurface?
    #endif

    // MARK: Starhop Pro (App/Pro)

    /// The window's plans sheet (`PlansHost`): `presentPlans` and every gate outside a sheet put their
    /// request here.
    let plans = PlansSlot()

    /// The free plan, asked at the window's entry points (`allows(_:)`). `RootView` sets it from the app's
    /// `ProStore` and the library; until then (previews) everything is allowed.
    @ObservationIgnored var proGate = ProGate.allowAll

    /// Redeem Code: the App Store's offer code sheet (the Library's More menu, the Mac's Starhop menu).
    var isRedeemCodePresented = false

    /// Show Welcome (Help on the Mac, the Library's More menu): onboarding again, ending without the plans
    /// screen (`OnboardingHost` takes the request and sets this back).
    var showsWelcome = false

    /// A file is being dragged over the window: the drop overlay shows (over the detail column on iPad
    /// and the Mac, over the whole window on iPhone).
    var isDropTargeted = false

    /// A one-off request for the map, such as Fit Map (⌘0); the map handles it and clears it.
    var mapRequest: MapRequest?

    /// True while a text field has focus, so the Song menu's Space shortcut stands aside and the field gets
    /// the space. Screens with text fields set it from their `@FocusState`.
    var isEditingText = false

    /// Set by the root from the size class: compact pushes Song and presents a transition as a sheet,
    /// regular opens the inspector. The iPhone has no tab for Ideas or Import, so going compact on Ideas
    /// moves to Library with Ideas pushed on it, and on Import to Library. Going regular moves a transition
    /// the sheet was showing to the inspector. A window changes while it runs (an iPhone Duo folded or opened
    /// out, an iPad split resized), and what was open comes with it (`carryToCompact`, `carryToRegular`).
    var isCompact = false {
        didSet {
            // The root's first word is the window's launch layout, not a change.
            let changed = hasLayout && isCompact != oldValue
            hasLayout = true
            if changed {
                hasChangedLayout = true
                // The Library opens where it was: the other layout's list starts at the first song that
                // was showing.
                if section == .library, let shown = libraryShownIDs[oldValue], !shown.isEmpty {
                    libraryScrollTarget = shown
                }
            }
            if isCompact {
                switch section {
                case .ideas: showIdeas()
                case .importing: showAddSongs()
                case .map, .library, .sets: if changed { carryToCompact() }
                }
            } else if let presented = presentedTransition {
                presentedTransition = nil
                inspectedTransitionID = presented.id
                isInspectorPresented = true
            } else if changed {
                carryToRegular()
            }
        }
    }

    /// The root has said which layout the window has (`isCompact`).
    @ObservationIgnored private var hasLayout = false

    /// The Library's songs on screen, in the iPhone's list (`true`) and in the table (`false`), each kept
    /// by its own rows so the one going away when the window folds or opens out still says where it was.
    @ObservationIgnored private var libraryShownIDs: [Bool: Set<String>] = [:]
    /// Songs that were showing in the Library's other layout: the list or table that shows next scrolls to
    /// the first of them in its own order, then clears this.
    var libraryScrollTarget: Set<String>?

    /// A Library row came on screen or went off it (`libraryShownIDs`).
    func libraryRow(_ id: String, isShown: Bool, compact: Bool) {
        if isShown {
            libraryShownIDs[compact, default: []].insert(id)
        } else {
            libraryShownIDs[compact]?.remove(id)
        }
    }
    /// The window has changed between compact and regular since it opened, so a root appearing now is the
    /// window folding or opening out, not launching (`RegularRoot` brings its upright sidebar in only at a
    /// launch).
    private(set) var hasChangedLayout = false

    /// The window went compact: what its inspector showed comes as the iPhone shows it. A transition
    /// becomes the sheet. A song the person opened (a Library row, the focus card's ›, a set's song) becomes
    /// the page on top of its tab's stack, and a stack that already ends on that song (it was compact before)
    /// is kept whole, so a fold, an unfold and a fold come back to the same pages. A stack left from before
    /// that ends on a song the inspector has since let go of goes back to its root.
    private func carryToCompact() {
        let shown = isInspectorPresented && section.hasInspector
        if shown, let id = inspectedTransitionID {
            inspectedTransitionID = nil
            presentedTransition = PresentedTransition(id: id)
            return
        }
        switch section {
        case .map:
            mapPath = Self.compactPath(mapPath, song: shown ? inspectedSongID : nil)
        case .library:
            let selected = selection.count == 1 ? selection.first : nil
            libraryPath = Self.compactPath(libraryPath, song: shown ? (selected ?? inspectedSongID) : nil)
        case .sets:
            // The set's page is on this stack in both layouts; the song goes on top of it.
            if shown, let song = inspectedSongID, case .set? = setsPath.last {
                setsPath.append(.song(song))
            }
        case .ideas, .importing:
            break
        }
    }

    /// A tab's stack for the song the inspector showed, or none: kept if it ends on that song, else that
    /// song's page alone. With no song, a stack that ends on one goes back to its root.
    private static func compactPath(_ path: [AppRoute], song: String?) -> [AppRoute] {
        guard let song else { return path.last?.songID == nil ? path : [] }
        return path.last == .song(song) ? path : [.song(song)]
    }

    /// The window went regular: the page on top of the tab's stack opens where the split view shows it. A
    /// song's page is the inspector, beside the map, the list or the set; Ideas and Add Songs pushed on the
    /// Library are their own sections. The Map's and the Library's stacks are kept as they are (the split
    /// view doesn't show them), so folding again comes back to them (`carryToCompact`).
    private func carryToRegular() {
        switch section {
        case .map:
            if let song = mapPath.last?.songID { showSong(song) }
        case .library:
            switch libraryPath.last {
            case let .song(id)?:
                showSong(id)
            case .ideas?:
                libraryPath.removeAll()
                section = .ideas
            case .addSongs?:
                libraryPath.removeAll()
                section = .importing
            case .set?, nil:
                break
            }
        case .sets:
            // The detail column shows this stack, so the songs come off it into the inspector.
            guard let song = setsPath.last?.songID else { return }
            while setsPath.last?.songID != nil { setsPath.removeLast() }
            showSong(song)
        case .ideas, .importing:
            break
        }
    }

    /// The song under the map's keyboard ring, so Space previews it.
    var mapRingSongID: String?

    /// The window's width, from the root: the Map's toolbar measures its room by it (`MapToolbarRoom`).
    var windowWidth: CGFloat = 0

    struct MapRequest: Equatable, Sendable {
        enum Kind: Equatable, Sendable {
            case zoomIn
            case zoomOut
            case fit
            /// One Song on the focus: place it, then draw every line on (a star shown in One Song).
            case reveal
            /// Show in Star Map: the song's star in the sky, selected with its nameplate and in the middle.
            case showStar(String)
        }

        let kind: Kind
        let id = UUID()
    }

    static let sortKey = "librarySort"
    static let lastFocusKey = "lastFocusID"

    init() {
        sort = UserDefaults.standard.string(forKey: Self.sortKey).flatMap(SongSort.init(storageValue:)) ?? .default
    }

    // MARK: - Focus and history

    var canGoBack: Bool { !backHistory.isEmpty }
    var canGoForward: Bool { !forwardHistory.isEmpty }

    /// Makes `id` the map's focus. The old focus goes on the back history, and forward is cleared.
    func focus(on id: String) {
        guard id != focusID else { return }
        if let focusID { backHistory.append(focusID) }
        forwardHistory.removeAll()
        setFocus(id)
    }

    /// Sets the focus without touching the history: the first focus, or one after an import.
    func resetFocus(to id: String?) {
        backHistory.removeAll()
        forwardHistory.removeAll()
        setFocus(id)
    }

    func goBack() {
        guard let previous = backHistory.popLast() else { return }
        if let focusID { forwardHistory.append(focusID) }
        setFocus(previous)
    }

    func goForward() {
        guard let next = forwardHistory.popLast() else { return }
        if let focusID { backHistory.append(focusID) }
        setFocus(next)
    }

    /// On every library change: songs the window keeps follow a re-key to their new ID and let go of a song
    /// that's gone (`followSongs`). A focus song that's gone (deleted) gives way to the song before it in
    /// Back, else to a song it led to or came from, with the rest of the history kept. With no focus at all,
    /// the first focus: the last one used, else the start of the longest chain.
    func ensureFocus(in library: LibraryModel) {
        let gone = focusID.flatMap { library.liveSongID(for: $0) == nil ? $0 : nil }
        followSongs(library.liveSongID(for:))
        if let focusID, library.song(focusID) != nil { return }
        if let gone, let next = stepAway(from: gone, in: library) {
            setFocus(next)
            return
        }
        let last = UserDefaults.standard.string(forKey: Self.lastFocusKey).flatMap(library.liveSongID(for:))
        resetFocus(to: last ?? library.chainStartID)
    }

    /// Where the map goes when its focus song is deleted: back to the song before it (Back's last, gone songs
    /// already dropped), else to a song it led to, else one that led into it. Nil with neither.
    private func stepAway(from gone: String, in library: LibraryModel) -> String? {
        if let previous = backHistory.popLast() { return previous }
        // Its transitions went with it: the graph from before the change still knows them.
        let graph = library.previousGraph
        let neighbours = graph.outEdges(gone).map(\.to) + graph.inEdges(gone).map(\.from)
        return neighbours.lazy.compactMap(library.liveSongID(for:)).first { $0 != gone }
    }

    /// Brings the window's songs up to date with the library: the focus, Back and Forward, the inspected
    /// song, the Library's selection and filter and the path in the sky each follow a re-keyed song (the Apple
    /// Music backfill moves songs to `am:` IDs) to where it lives now. Back and Forward let a gone song go, and
    /// a path through one goes. A gone focus is left for `ensureFocus` to replace. The inspected song and the
    /// selection keep an ID the library doesn't hold: it may be a song just written, ahead of the observation
    /// that brings it. `live` answers where a song lives now, or nil.
    func followSongs(_ live: (String) -> String?) {
        func moved(_ id: String) -> String { live(id) ?? id }
        if let focusID, let focus = live(focusID), focus != focusID {
            // The same song under its new ID: no hop in the history.
            self.focusID = focus
            UserDefaults.standard.set(focus, forKey: Self.lastFocusKey)
        }
        if let inspectedSongID, moved(inspectedSongID) != inspectedSongID { self.inspectedSongID = moved(inspectedSongID) }
        // Back and Forward never land on the song already shown.
        var back = SongTrail.following(backHistory, live: live)
        while let last = back.last, last == focusID { back.removeLast() }
        var forward = SongTrail.following(forwardHistory, live: live)
        while let next = forward.last, next == focusID { forward.removeLast() }
        if back != backHistory { backHistory = back }
        if forward != forwardHistory { forwardHistory = forward }
        let selected = Set(selection.map(moved))
        if selected != selection { selection = selected }
        if let fitsSongID, moved(fitsSongID) != fitsSongID { self.fitsSongID = moved(fitsSongID) }
        if let skyRoute {
            let route = SongTrail.followingPath(skyRoute, live: live)
            if route != skyRoute { self.skyRoute = route }
        }
    }

    private func setFocus(_ id: String?) {
        // A hop in One Song takes the inspector and the Song menu with it.
        if id != focusID { inspectedSongID = nil }
        focusID = id
        if let id { UserDefaults.standard.set(id, forKey: Self.lastFocusKey) }
    }

    // MARK: - Songs

    /// The song the Song menu acts on: the Library's selection, or the song the inspector or the map shows.
    var commandSongID: String? {
        if section == .library, selection.count == 1, let selected = selection.first { return selected }
        if let top = currentPath.last {
            if let id = top.songID { return id }
            // On the iPhone a set page or the ideas list is on screen, with no song to act on. Beside the
            // inspector the page is just the detail, and the inspector's song still counts.
            if isCompact { return nil }
        }
        if section == .map, let ring = mapRingSongID { return ring }
        return section == .map ? (inspectedSongID ?? mapSongID) : inspectedSongID
    }

    /// The song the inspector shows.
    var inspectorSongID: String? {
        if section == .library, selection.count == 1, let selected = selection.first { return selected }
        return inspectedSongID ?? (section == .map ? mapSongID : nil)
    }

    /// What the inspector shows: the transition `editTransition` opened, else the song.
    var inspectorItem: InspectorItem? {
        if let id = inspectedTransitionID { return .transition(id) }
        return inspectorSongID.map(InspectorItem.song)
    }

    /// The transition the Transition menu acts on: the one the iPhone's sheet shows, or the one in the open
    /// inspector (a line or a set page's between line selected shows it there too).
    var currentTransitionID: String? {
        if let presentedTransition { return presentedTransition.id }
        guard !isCompact, isInspectorPresented, case let .transition(id)? = inspectorItem else { return nil }
        return id
    }

    /// The set or chain whose page is on screen, for the Set menu: the top of the Sets stack while Sets
    /// shows. Nil on the iPhone once a song is pushed over the page.
    var currentSetID: String? {
        guard section == .sets, case let .set(id)? = setsPath.last else { return nil }
        return id
    }

    /// Whether the ideas list is on screen: the Ideas section, or pushed on the iPhone's Library.
    var isIdeasShowing: Bool {
        section == .ideas || (section == .library && libraryPath.last == .ideas)
    }

    /// The navigation stack the section on screen pushes onto (the iPhone's; Sets' on iPad and the Mac).
    private var currentPath: [AppRoute] {
        switch section {
        case .map: mapPath
        case .library: libraryPath
        case .sets: setsPath
        case .ideas, .importing: []
        }
    }

    /// Pushes onto the current tab's stack. The iPhone has no tab for Ideas or Import, so those go to
    /// Library, which is also where `isCompact` moves a window that was on one.
    private func push(_ route: AppRoute) {
        switch section {
        case .map: mapPath.append(route)
        case .library: libraryPath.append(route)
        case .sets: setsPath.append(route)
        case .ideas, .importing:
            section = .library
            libraryPath.append(route)
        }
    }

    /// Goes to a section. A compact window has no tab for Ideas or Import: Ideas opens pushed on the
    /// Library, and Import shows Library.
    func show(_ section: AppSection) {
        if section == .ideas {
            showIdeas()
        } else {
            self.section = isCompact && !section.isCompactTab ? .library : section
        }
    }

    // MARK: - Intents

    /// Where a song or transition opens when the window is on a section with no inspector (Ideas, Add
    /// Songs): the song in the Library, which lists it, and a transition on the Map, which draws it. A section
    /// that has an inspector stays where it is. A link from outside (a widget, Spotlight) opened nothing on
    /// iPad and the Mac from those two sections, since the inspector was set but never shown.
    private func leaveSectionWithoutInspector(for fallback: AppSection) {
        if !section.hasInspector { section = fallback }
    }

    /// Opens Song: pushed on iPhone, in the inspector on iPad and Mac (from Ideas or Add Songs, in the Library).
    func showSong(_ id: String) {
        if isCompact {
            push(.song(id))
        } else {
            leaveSectionWithoutInspector(for: .library)
            inspectedTransitionID = nil
            inspectedSongID = id
            if section == .library { selection = [id] }
            isInspectorPresented = true
        }
    }

    /// Opens a transition's editor: a sheet on iPhone, from wherever it's opened, and the inspector on iPad
    /// and Mac (from Ideas or Add Songs, on the Map). The section changes first: it clears the transition
    /// the inspector shows.
    func editTransition(_ id: String) {
        if isCompact {
            presentedTransition = PresentedTransition(id: id)
        } else {
            leaveSectionWithoutInspector(for: .map)
            inspectedTransitionID = id
            isInspectorPresented = true
        }
    }

    /// Opens the ideas list: pushed on the Library on iPhone (from its Ideas row), the Ideas section on
    /// iPad and the Mac.
    /// Add Songs: its section on iPad and the Mac, or pushed on the Library on iPhone, as Ideas is.
    func showAddSongs() {
        if isCompact {
            section = .library
            if libraryPath.last != AppRoute.addSongs { libraryPath = [.addSongs] }
        } else {
            section = .importing
        }
    }

    func showIdeas() {
        if isCompact {
            section = .library
            if libraryPath.last != AppRoute.ideas { libraryPath = [.ideas] }
        } else {
            section = .ideas
        }
    }

    /// Opens a set or chain's page: the Sets section, with the page on its stack (the iPhone's Sets tab,
    /// or the detail column on iPad and the Mac). The page may open a moment before `LibraryModel.setlists`
    /// holds a set created just now, since the observation delivers after the write.
    func showSet(_ id: String) {
        guard section != .sets, !isCompact else {
            section = .sets
            setsPath = [.set(id)]
            return
        }
        // On iPad and the Mac the detail stack drops a page pushed in the same turn as its section changes
        // (packet E1 found it with New Set from the Map), so the page goes on once Sets is showing.
        section = .sets
        setsPath = []
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard let self, self.section == .sets, self.setsPath.isEmpty else { return }
            self.setsPath = [.set(id)]
        }
    }

    /// Open Set, on the done page of an import that made sets (Add from Apple Music, a file's import, a backup,
    /// Paste Notes and Read Screenshots; 1.1.1): the set's page, as `showSet` opens it, once the import's sheet has
    /// gone (`importSheetDidDismiss`). With several, the first one's page (the art director's call, 2026-12-05):
    /// Back from it lands on the Sets list, where the import's sets sit at the top in the import's own order
    /// (`LibraryActions.newSets`), so the rest are a tap away. The caller closes its sheet after asking.
    func openMadeSets(_ setIDs: [String]) {
        guard let first = setIDs.first else { return }
        setAfterSheet = first
    }

    /// The set an import's Open Set asked for, waiting for its sheet to go. Pushed while the sheet was still on its
    /// way out, the iPad's set page came up without its toolbar (no Booth, Edit, Jot, inspector or title menu: the
    /// gate of 2026-12-05), so it's pushed from the sheet's own `onDismiss`, as `ImportModel.sheetDidDismiss` waits.
    /// Observed: while it waits, the Star Map under the leaving sheet isn't the payoff onboarding's plans follow.
    private(set) var setAfterSheet: String?

    /// An import's sheet has finished leaving: the set its Open Set asked for opens now.
    func importSheetDidDismiss() {
        guard let id = setAfterSheet else { return }
        setAfterSheet = nil
        showSet(id)
    }

    /// New Set and New Chain (⇧⌘N, ⌥⇧⌘N, the Sets list's New menu): makes "Untitled Set" or "Untitled
    /// Chain" (one undo step) and opens its page with its title ready to rename. Returns its ID, or nil if
    /// the library isn't open or the write failed.
    @discardableResult
    func newSet(kind: Setlist.Kind = .set, using actions: LibraryActions) -> String? {
        guard allows(.newSet), let setlist = actions.newSet(kind: kind) else { return nil }
        showSet(setlist.id)
        requestRenameSet(setlist.id)
        return setlist.id
    }

    /// Duplicate (the Set menu, a set's context menu, the set page's title menu): a copy named "Friday Late
    /// Copy", unless the free plan's one set is taken (the plans sheet comes up instead). With `opening`, the
    /// copy's page opens. Returns the copy's ID.
    @discardableResult
    func duplicateSet(_ setID: String, using actions: LibraryActions, opening: Bool = true) -> String? {
        guard allows(.newSet), let copy = actions.duplicateSet(setID) else { return nil }
        if opening { showSet(copy.id) }
        return copy.id
    }

    /// Opens the Song Picker (N, ⇧N, Add Songs…, the focus card's and Song page's add rows). Add Next… and Add
    /// Before… save a transition, so they ask the free plan first; Add Songs… only fills a set.
    func requestPicker(_ intent: PickerIntent) {
        // As `findPath`: nothing opens under Booth's cover.
        guard !isBoothPresented else { return }
        switch intent {
        case .next, .before: guard allows(.newTransition) else { return }
        case .addToSet: break
        }
        pickerIntent = intent
    }

    /// Closes the Song Picker: Cancel, Done, a pick that closes it, or the sheet swiped away.
    func dismissPicker() {
        pickerIntent = nil
    }

    func requestRenameSet(_ setID: String) {
        renameSetRequest = SetRequest(setID: setID)
    }

    func clearRenameSetRequest() {
        renameSetRequest = nil
    }

    func requestDeleteSet(_ setID: String) {
        deleteSetRequest = SetRequest(setID: setID)
    }

    func clearDeleteSetRequest() {
        deleteSetRequest = nil
    }

    func requestDeleteSong(_ songID: String) {
        deleteSongRequest = SongRequest(songID: songID)
    }

    func clearDeleteSongRequest() {
        deleteSongRequest = nil
    }

    /// Closes a transition's sheet or inspector, as deleting it does (docs/design/m1-screens.md,
    /// Transition). The inspector goes back to its song.
    func closeTransition(_ id: String) {
        if presentedTransition?.id == id { presentedTransition = nil }
        if inspectedTransitionID == id { inspectedTransitionID = nil }
    }

    /// A song the library no longer has while its page is open (another device deleted it): the page goes,
    /// from whichever stack holds it, and the inspector and the Library's selection let go of it.
    func closeSong(_ id: String) {
        mapPath.removeAll { $0 == .song(id) }
        libraryPath.removeAll { $0 == .song(id) }
        setsPath.removeAll { $0 == .song(id) }
        if inspectedSongID == id { inspectedSongID = nil }
        if selection.contains(id) { selection.remove(id) }
    }

    /// Show in Star Map (⌘L; docs/design/usability-1.md, 3): the Star Map comes forward (its tab or sidebar
    /// row) in Keys or Links, whichever the window was in (Links from One Song), with the song's star selected,
    /// its nameplate up and the camera on it; unlinked songs show if they were hidden and this is one. The
    /// song becomes the focus too, so One Song opens on it.
    func showOnMap(_ id: String) {
        focus(on: id)
        mapPath.removeAll()
        section = .map
        requestMap(.showStar(id))
    }

    /// The sample sky went from this window (App/Sample/SampleSky.swift): left, or their own library took its place.
    /// Every song, page, selection and sheet the window held was the sample's, so they go with it, and the window is
    /// on the Star Map: the empty welcome, or (`showOnMap`, after) their first song.
    func sampleWent() {
        backHistory = []
        forwardHistory = []
        focusID = nil
        selection = []
        fitsSongID = nil
        showsUnreadFiles = false
        searchText = ""
        inspectedSongID = nil
        inspectedTransitionID = nil
        presentedTransition = nil
        isInspectorPresented = false
        skyRoute = nil
        skySelectionID = nil
        mapRingSongID = nil
        routeRequest = nil
        pickerIntent = nil
        isGoToSongPresented = false
        isBoothPresented = false
        selectedSetItemID = nil
        selectedIdeaID = nil
        renameSetRequest = nil
        deleteSetRequest = nil
        deleteSongRequest = nil
        mapPath = []
        libraryPath = []
        setsPath = []
        section = .map
    }

    /// Whether Find… (⌘F) has anything to find: the Library's search, or Go to Song on the map.
    var canFind: Bool {
        section == .library || section == .map
    }

    /// Find… (⌘F): the Library's search, or Go to Song on the map.
    func find() {
        switch section {
        case .library: searchFocusRequest += 1
        case .map: isGoToSongPresented = true
        case .sets, .ideas, .importing: break
        }
    }

    func requestMap(_ kind: MapRequest.Kind) {
        mapRequest = MapRequest(kind: kind)
    }

    func toggleInspector() {
        guard !isCompact else { return }
        isInspectorPresented.toggle()
    }
}
