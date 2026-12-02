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
/// the library until iCloud sync arrives. On iPhone and iPad it's the Library's More menu (…), with Sort a
/// submenu beside Back Up Library and Tempo Range (`TempoRangeMenu`), since they have no Settings screen, and
/// About Starhop at its foot; the Mac's is Sort, with Tempo Range and About in Settings. On iPhone and iPad, Share
/// This Week follows Sort while the week has a save (`WeekShareLink`); the Mac's is in the File menu.
struct LibrarySortMenu: View {
    @Environment(AppModel.self) private var app
    /// The sample sky: no Back Up Library (nothing shares from it), and Leave the Sample last.
    @Environment(\.isSampleSky) private var isSampleSky
    #if os(iOS)
    @Environment(LibraryModel.self) private var library
    /// Settings' tempo range, for the submenu at the foot (iPhone and iPad have no Settings screen).
    @State private var tempoRange = SyncedSettings.defaultTempoFoldRange
    /// About Starhop, from the More menu's foot.
    @State private var showingAbout = false
    #endif

    private var keys: [SongSort.Key] {
        SongSort.Key.menuKeys.contains(app.sort.key) ? SongSort.Key.menuKeys : SongSort.Key.menuKeys + [app.sort.key]
    }

    var body: some View {
        #if os(iOS)
        // iPhone and iPad: the place's More menu, as the Star Map's (…): Sort as a submenu showing the key it
        // sorts by, then Back Up Library and Tempo Range, which aren't sorting. They have no Settings screen
        // to go to; the Mac's Tempo Range is in Settings and its menu stays Sort.
        Menu {
            Menu {
                sortPickers
            } label: {
                Label {
                    Text(.librarySort)
                    Text(app.sort.key.title)
                } icon: {
                    Image(systemName: "arrow.up.arrow.down")
                }
            }
            .accessibilityIdentifier("library.sort")
            // Share This Week after the sort options, behind a divider, only when the week has a save and never in
            // the sample sky (docs/design/week-card.md, Where it's offered).
            if !isSampleSky, WeekCard.isOffered(in: library, now: .now) {
                Section {
                    WeekShareLink(library: library)
                }
            }
            Section {
                if !isSampleSky { BackupShareLink() }
                TempoRangeMenu(range: $tempoRange)
            }
            // Starhop Pro… after Tempo Range (docs/design/plans-screen.md, Ways in), and Redeem Code…: the
            // Mac's are in the Starhop menu.
            Section {
                Button {
                    app.presentPlans(.upgrade)
                } label: {
                    Text(.commandStarhopPro)
                }
                .accessibilityIdentifier("library.starhopPro")
                Button {
                    app.isRedeemCodePresented = true
                } label: {
                    Label { Text(.commandRedeemCode) } icon: { Image(systemName: "giftcard") }
                }
                .accessibilityIdentifier("library.redeemCode")
            }
            // The version, the links and the acknowledgements: iPhone and iPad have no Settings screen.
            Section {
                Button {
                    showingAbout = true
                } label: {
                    Label {
                        Text(.aboutTitle)
                    } icon: {
                        Image(systemName: "info.circle")
                    }
                }
                .accessibilityIdentifier("library.about")
                // Onboarding again, without the plans screen at its end (App/Onboarding).
                Button {
                    app.showsWelcome = true
                } label: {
                    Label {
                        Text(.commandShowWelcome)
                    } icon: {
                        Image(systemName: "sparkles")
                    }
                }
                .accessibilityIdentifier("library.showWelcome")
            }
            if isSampleSky {
                Section {
                    SampleLeaveButton()
                }
            }
        } label: {
            Label {
                Text(.mapMenuMore)
            } icon: {
                Image(systemName: "ellipsis")
            }
        }
        .accessibilityIdentifier("library.more")
        .help(Text(.mapMenuMore))
        .modifier(StoredTempoRange(range: $tempoRange, library: library))
        .sheet(isPresented: $showingAbout) {
            AboutSheet()
        }
        #else
        Menu {
            sortPickers
            // Its own section, outside the pickers: inside a Picker's content it was one more choice (a
            // `ShareLink` there never acted as a button), so Back Up Library didn't back up. Not in the sample sky.
            if !isSampleSky {
                Section {
                    BackupShareLink()
                }
            }
        } label: {
            Label {
                Text(.librarySort)
            } icon: {
                Image(systemName: "arrow.up.arrow.down")
            }
        }
        // With its chevron the Mac draws a menu in a capsule of its own, which split Open Backup…, Sort
        // and the inspector toggle into three circles; without it the three share one, as on the Map.
        .menuIndicator(.hidden)
        .help(Text(.librarySort))
        #endif
    }

    @ViewBuilder
    private var sortPickers: some View {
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
