import Foundation
import Observation

/// What one window shows (docs/design/m0-screens.md, Shell): the section, the map's focus and its
/// history, the Library's selection, sort and search, and whether the inspector is open. Both roots read
/// it, so resizing between compact and regular loses nothing. Each window has its own.
@Observable @MainActor
final class AppModel {
    var section: AppSection = .map

    /// The song in the middle of the map.
    private(set) var focusID: String?
    private(set) var backHistory: [String] = []
    private(set) var forwardHistory: [String] = []

    /// The Library's selected rows (iPad and Mac).
    var selection: Set<String> = []
    var sort: SongSort {
        didSet { UserDefaults.standard.set(sort.storageValue, forKey: Self.sortKey) }
    }
    var searchText = ""
    /// Bumped to ask the Library to focus its search field (⌘F).
    private(set) var searchFocusRequest = 0

    /// The Song inspector on iPad and Mac. Never open at launch.
    var isInspectorPresented = false
    /// The song the inspector shows when nothing in the Library is selected, such as the focus card tapped.
    var inspectedSongID: String?

    /// The iPhone navigation stacks, one per tab.
    var mapPath: [SongRoute] = []
    var libraryPath: [SongRoute] = []

    /// Go to Song (⌘K): a sheet on iPhone, a popover elsewhere. The Map shows it.
    var isGoToSongPresented = false

    /// A file is being dragged over the window: the drop overlay shows (over the detail column on iPad
    /// and the Mac, over the whole window on iPhone).
    var isDropTargeted = false

    /// A one-off request for the map, such as Fit Map (⌘0); the map handles it and clears it.
    var mapRequest: MapRequest?

    /// True while a text field has focus, so the Song menu's Space shortcut stands aside and the field gets
    /// the space. Screens with text fields set it from their `@FocusState`.
    var isEditingText = false

    /// Set by the root from the size class: compact pushes Song, regular opens the inspector.
    var isCompact = false

    /// The song under the map's keyboard ring, so Space previews it.
    var mapRingSongID: String?

    struct MapRequest: Equatable, Sendable {
        enum Kind: Sendable {
            case zoomIn
            case zoomOut
            case fit
            /// "Show Map" after an import: fit, then draw every line on.
            case reveal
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

    /// Picks the first focus once the library is there: the last one used, else the start of the longest
    /// chain. Also moves off a focus whose song has gone.
    func ensureFocus(in library: LibraryModel) {
        if let focusID, library.song(focusID) != nil { return }
        let last = UserDefaults.standard.string(forKey: Self.lastFocusKey)
        let start = last.flatMap { library.song($0) != nil ? $0 : nil } ?? library.chainStartID
        resetFocus(to: start)
    }

    private func setFocus(_ id: String?) {
        focusID = id
        if let id { UserDefaults.standard.set(id, forKey: Self.lastFocusKey) }
    }

    // MARK: - Songs

    /// The song the Song menu acts on: the Library's selection, or the song the inspector or the focus
    /// shows.
    var commandSongID: String? {
        if section == .library, selection.count == 1, let selected = selection.first { return selected }
        if section == .library, let last = libraryPath.last { return last.id }
        if section == .map, let last = mapPath.last { return last.id }
        if section == .map, let ring = mapRingSongID { return ring }
        return section == .map ? (inspectedSongID ?? focusID) : inspectedSongID
    }

    /// The song the inspector shows.
    var inspectorSongID: String? {
        if section == .library, selection.count == 1, let selected = selection.first { return selected }
        return inspectedSongID ?? (section == .map ? focusID : nil)
    }

    /// Opens Song: pushed on iPhone, in the inspector on iPad and Mac.
    func showSong(_ id: String) {
        if isCompact {
            switch section {
            case .map: mapPath.append(SongRoute(id: id))
            case .library: libraryPath.append(SongRoute(id: id))
            }
        } else {
            inspectedSongID = id
            if section == .library { selection = [id] }
            isInspectorPresented = true
        }
    }

    /// Show on Map (⌘L): the song becomes the focus and the map comes forward.
    func showOnMap(_ id: String) {
        focus(on: id)
        mapPath.removeAll()
        section = .map
    }

    /// Find… (⌘F): the Library's search, or Go to Song on the map.
    func find() {
        switch section {
        case .library: searchFocusRequest += 1
        case .map: isGoToSongPresented = true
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
