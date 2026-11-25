import StarhopCore
import SwiftUI

extension SongSort.Key {
    /// The package's field for this key (the same names).
    var field: LibraryOrder.Field {
        switch self {
        case .dateAdded: .dateAdded
        case .title: .title
        case .artist: .artist
        case .bpm: .bpm
        case .key: .key
        case .links: .links
        case .energy: .energy
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .dateAdded: .librarySortDateAdded
        case .title: .librarySortTitle
        case .artist: .librarySortArtist
        case .bpm: .librarySortBpm
        case .key: .librarySortKey
        case .links: .librarySortLinks
        case .energy: .librarySortEnergy
        }
    }

    /// What each way of this key is called in the Sort menu: "Newest First", "A to Z", "1A to 12B".
    func orderTitle(ascending: Bool) -> LocalizedStringResource {
        switch self {
        case .dateAdded: ascending ? .libraryOrderOldestFirst : .libraryOrderNewestFirst
        case .title, .artist: ascending ? .libraryOrderAToZ : .libraryOrderZToA
        case .bpm: ascending ? .libraryOrderSlowestFirst : .libraryOrderFastestFirst
        case .key: ascending ? .libraryOrderKeyUp : .libraryOrderKeyDown
        case .energy: ascending ? .libraryOrderLowestFirst : .libraryOrderHighestFirst
        case .links: ascending ? .libraryOrderFewestFirst : .libraryOrderMostFirst
        }
    }

    /// The Sort menu's keys, as the spec lists them. Energy sorts from the iPad and Mac table's column, and
    /// shows in the menu only while it's the order in use.
    static let menuKeys: [SongSort.Key] = [.dateAdded, .title, .artist, .bpm, .key, .links]
}

extension SongSort {
    var order: LibraryOrder {
        LibraryOrder(field: key.field, ascending: ascending)
    }
}

/// The table's column sort, kept in step with `AppModel.sort`. The Library sorts its rows with
/// `LibraryOrder`; `compare` is here for `SortComparator` and leaves link counts out.
struct SongComparator: SortComparator, Hashable, Sendable {
    var key: SongSort.Key
    var order: SortOrder

    init(_ key: SongSort.Key, order: SortOrder? = nil) {
        self.key = key
        self.order = order ?? (key.field.ascendsByDefault ? .forward : .reverse)
    }

    init(_ sort: SongSort) {
        self.init(sort.key, order: sort.ascending ? .forward : .reverse)
    }

    var sort: SongSort {
        SongSort(key: key, ascending: order == .forward)
    }

    func compare(_ lhs: Song, _ rhs: Song) -> ComparisonResult {
        sort.order.compare(lhs, rhs)
    }
}

/// The Sort menu: the keys, then which way they run, worded for the key ("Newest First", "A to Z").
/// Picking a new key starts it the way it reads best: newest, most links and highest energy first,
/// everything else up. Back Up Library follows in a section of its own: the only way to keep a copy of
/// the library until iCloud sync arrives. On iPhone and iPad, which have no Settings screen, Tempo Range
/// joins it there (`TempoRangeMenu`); the Mac's is in Settings.
struct LibrarySortMenu: View {
    @Environment(AppModel.self) private var app
    #if os(iOS)
    @Environment(LibraryModel.self) private var library
    /// Settings' tempo range, for the submenu at the foot (iPhone and iPad have no Settings screen).
    @State private var tempoRange = SyncedSettings.defaultTempoFoldRange
    #endif

    private var keys: [SongSort.Key] {
        SongSort.Key.menuKeys.contains(app.sort.key) ? SongSort.Key.menuKeys : SongSort.Key.menuKeys + [app.sort.key]
    }

    var body: some View {
        Menu {
            Picker(selection: keyBinding) {
                ForEach(keys, id: \.self) { key in
                    Text(key.title).tag(key)
                }
            } label: {
                Text(.librarySort)
            }
            .pickerStyle(.inline)

            Picker(selection: ascendingBinding) {
                let first = app.sort.key.field.ascendsByDefault
                ForEach([first, !first], id: \.self) { ascending in
                    Text(app.sort.key.orderTitle(ascending: ascending)).tag(ascending)
                }
            } label: {
                Text(.librarySortOrder)
            }
            .pickerStyle(.inline)

            // Its own section, outside the pickers: inside a Picker's content it was one more choice (a
            // `ShareLink` there never acted as a button), so Back Up Library didn't back up.
            Section {
                BackupShareLink()
                #if os(iOS)
                TempoRangeMenu(range: $tempoRange)
                #endif
            }
        } label: {
            Label {
                Text(.librarySort)
            } icon: {
                Image(systemName: "arrow.up.arrow.down")
            }
        }
        #if os(macOS)
        // With its chevron the Mac draws a menu in a capsule of its own, which split Open Backup…, Sort
        // and the inspector toggle into three circles; without it the three share one, as on the Map.
        .menuIndicator(.hidden)
        #endif
        .help(Text(.librarySort))
        #if os(iOS)
        .modifier(StoredTempoRange(range: $tempoRange, library: library))
        #endif
    }

    private var keyBinding: Binding<SongSort.Key> {
        Binding(
            get: { app.sort.key },
            set: { key in
                guard key != app.sort.key else { return }
                app.sort = SongSort(key: key, ascending: key.field.ascendsByDefault)
            }
        )
    }

    private var ascendingBinding: Binding<Bool> {
        Binding(
            get: { app.sort.ascending },
            set: { app.sort.ascending = $0 }
        )
    }
}
