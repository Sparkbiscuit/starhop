import SwiftUI

/// The app's top-level places: the tabs on iPhone and the sidebar rows on iPad and Mac. M1 adds sets,
/// booth, ideas and import sources.
enum AppSection: String, Hashable, CaseIterable, Identifiable, Sendable {
    case map
    case library

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .map: .sectionMap
        case .library: .sectionLibrary
        }
    }

    var systemImage: String {
        switch self {
        case .map: "point.3.connected.trianglepath.dotted"
        case .library: "music.note.list"
        }
    }
}

/// A song pushed onto an iPhone navigation stack (`navigationDestination(for: SongRoute.self)`).
struct SongRoute: Hashable, Sendable {
    let id: String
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
