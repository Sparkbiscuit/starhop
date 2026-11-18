import StarhopCore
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
    /// has no tab for, so `AppModel` moves to Library when the window goes compact on either (with Ideas
    /// pushed on it, as the Library's Ideas row does).
    static let compactTabs: [AppSection] = [.map, .library, .sets]

    /// The View menu's places, ⌘1 to ⌘5, in order (docs/design/navigation.md, Menus). The sidebar shows the
    /// places and Sets as its own section, with every set listed under All Sets. Add Songs is a place again:
    /// every way songs come in, visible rather than behind the pencil's menu (docs/design/usability-1.md, 5).
    /// In the order the sidebar shows them, Add Songs above Sets (usability-2, 9).
    static let sidebar: [AppSection] = [.map, .library, .ideas, .importing, .sets]

    /// The sidebar's places, above the Sets section.
    static let places: [AppSection] = [.map, .library, .ideas, .importing]

    /// Whether the iPhone has a tab for it.
    var isCompactTab: Bool {
        Self.compactTabs.contains(self)
    }

    /// Whether the inspector has anything to show beside this section (a song or a transition): not beside
    /// Ideas or Import.
    var hasInspector: Bool {
        switch self {
        case .map, .library, .sets: true
        case .ideas, .importing: false
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .map: .sectionMap
        case .library: .sectionLibrary
        case .sets: .sectionSets
        case .ideas: .sectionIdeas
        case .importing: .sectionAddSongs
        }
    }

    var systemImage: String {
        switch self {
        case .map: Image.hopSymbolName
        case .library: "music.note.list"
        case .sets: "list.number"
        case .ideas: "lightbulb"
        case .importing: "plus.circle"
        }
    }
}

extension Image {
    /// The hop, standing in for the four-point sparkle everywhere the Star Map is named (desk
    /// 2026-11-17-whole-app, item 2): `Tools/icon/hop-glyph.svg` as a template image ("Hop" in the asset
    /// catalog), so it takes the surrounding colour like a symbol.
    static let hopSymbolName = "starhop.hop"

    /// A system symbol by name, or the hop for `hopSymbolName`.
    static func symbol(_ name: String) -> Image {
        name == hopSymbolName ? Image("Hop") : Image(systemName: name)
    }
}

extension Setlist.Kind {
    /// A set's glyph is the Sets section's; a chain's row uses `link` (docs/design/m1-screens.md, Shell).
    var systemImage: String {
        switch self {
        case .set: AppSection.sets.systemImage
        case .chain: "link"
        }
    }
}

/// A screen pushed onto a navigation stack (`navigationDestination(for: AppRoute.self)`): on the iPhone,
/// each tab's stack holds these; on iPad and the Mac only the Sets section pushes, set pages in the detail
/// column's stack (songs open in the inspector there). A transition isn't a route: it's a sheet on the
/// iPhone (`AppModel.presentedTransition`) and the inspector elsewhere.
enum AppRoute: Hashable, Sendable {
    /// Song, by song ID.
    case song(String)
    /// A set or chain's page, by setlist ID.
    case set(String)
    /// The ideas list, pushed from the iPhone Library's Ideas row (iPad and the Mac have a section).
    case ideas
    /// Add Songs, pushed from the iPhone Library's Add Songs row (iPad and the Mac have a section).
    case addSongs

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
