import SwiftUI

/// The app's top-level places: the tabs on iPhone and the sidebar rows on iPad and Mac. Booth arrives
/// later (docs/plans/m1-step1.md).
enum AppSection: String, Hashable, CaseIterable, Identifiable, Sendable {
    case map
    case library
    case sets
    case ideas
    /// The raw value is `import`, which is what `-StarhopSection import` says; `import` is a keyword.
    case importing = "import"

    var id: Self { self }

    /// The iPhone's tabs, in order. Ideas and Import have none: the `TabView` can't select a section it
    /// has no tab for, so `AppModel` moves to Library when the window goes compact on either.
    static let compactTabs: [AppSection] = [.map, .library, .sets]

    /// The iPad and Mac sidebar rows, in order, and the View menu's ⌘1 to ⌘5. One list: cutting a row is
    /// deleting it here.
    static let sidebar: [AppSection] = [.map, .library, .sets, .ideas, .importing]

    /// Whether the iPhone has a tab for it.
    var isCompactTab: Bool {
        Self.compactTabs.contains(self)
    }

    var title: LocalizedStringResource {
        switch self {
        case .map: .sectionMap
        case .library: .sectionLibrary
        case .sets: .sectionSets
        case .ideas: .sectionIdeas
        case .importing: .sectionImport
        }
    }

    var systemImage: String {
        switch self {
        case .map: "point.3.connected.trianglepath.dotted"
        case .library: "music.note.list"
        case .sets: "rectangle.stack"
        case .ideas: "lightbulb"
        case .importing: "square.and.arrow.down"
        }
    }
}

/// A screen pushed onto a navigation stack (`navigationDestination(for: AppRoute.self)`): on the iPhone,
/// each tab's stack holds these; on iPad and the Mac only the Sets section pushes, set pages in the detail
/// column's stack (songs and transitions open in the inspector there).
enum AppRoute: Hashable, Sendable {
    /// Song, by song ID.
    case song(String)
    /// The transition editor, by transition ID.
    case transition(String)
    /// A set or chain's page, by setlist ID.
    case set(String)

    /// The song this route shows, if it's a song.
    var songID: String? {
        if case let .song(id) = self { id } else { nil }
    }
}

/// What the inspector shows on iPad and the Mac.
enum InspectorItem: Hashable, Sendable {
    case song(String)
    case transition(String)
}

/// How the Library is ordered (docs/design/m0-screens.md, Library), kept across launches. Keys sort 1A, 1B,
/// 2A; missing values go last. The Library screen does the sorting.
struct SongSort: Hashable, Sendable {
    enum Key: String, CaseIterable, Sendable {
        case dateAdded
        case title
        case artist
        case bpm
        case key
        case links
        /// The iPad and Mac table's Energy column.
        case energy
    }

    var key: Key
    var ascending: Bool

    static let `default` = SongSort(key: .dateAdded, ascending: false)

    /// "title" or "title-desc", as UserDefaults and `-StarhopSort` hold it.
    var storageValue: String {
        ascending ? key.rawValue : key.rawValue + "-desc"
    }

    init(key: Key, ascending: Bool) {
        self.key = key
        self.ascending = ascending
    }

    init?(storageValue: String) {
        let descending = storageValue.hasSuffix("-desc")
        guard let key = Key(rawValue: descending ? String(storageValue.dropLast(5)) : storageValue) else { return nil }
        self.init(key: key, ascending: !descending)
    }
}
