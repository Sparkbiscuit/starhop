import StarhopCore
import SwiftUI

/// The Library (docs/design/m0-screens.md, Library): every song, sorted and searchable. A `List` of
/// `SongRow`s on iPhone; a `Table` with BPM, Key, Energy, Links and Added columns on iPad and the Mac.
///
/// The order is `AppModel.sort` (kept in UserDefaults, so it lasts between launches and across size
/// changes), set from the Sort menu or the table's column headers. Search matches title and artist without
/// accents, a key ("8A", "Am") and a tempo within 3 BPM (`LibraryQuery`). ⌘F focuses the search field,
/// and while it has focus Space types a space instead of playing. While a search is on, the subtitle says
/// how many of the songs it shows ("2 of 32 songs"). A search that hides the selected song leaves it
/// selected, with the inspector still on it, as Mail and Music do: it's still the song the Song menu and
/// Space act on, and clearing the search brings its row back selected. The shell shows the empty state
/// itself, so this only ever runs with songs.
struct LibraryScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        @Bindable var app = app
        let query = LibraryQuery(app.searchText)
        let graph = library.graph
        let songs = query.filter(app.sort.order.sorted(library.songs) { id in
            let degree = graph.degree(of: id)
            return degree.incoming + degree.outgoing
        })
        Group {
            if app.isCompact {
                LibraryList(songs: songs)
            } else {
                LibraryTable(songs: songs)
            }
        }
        .overlay {
            if songs.isEmpty && !query.isEmpty {
                ContentUnavailableView.search(text: app.searchText.trimmingCharacters(in: .whitespaces))
            }
        }
        .background(Color.nightNavy)
        .navigationTitle(Text(.sectionLibrary))
        .navigationSubtitle(subtitle(showing: songs.count, searching: !query.isEmpty))
        .modifier(LibrarySearch(text: $app.searchText, isCompact: app.isCompact))
        .searchFocused($isSearchFocused)
        .onChange(of: app.searchFocusRequest) {
            isSearchFocused = true
        }
        .onChange(of: isSearchFocused) { _, focused in
            app.isEditingText = focused
        }
        .onDisappear {
            app.isEditingText = false
        }
        #if os(iOS)
        // iPad keeps the title in the bar, inline, whatever the content (an empty search once made it large).
        .navigationBarTitleDisplayMode(app.isCompact ? .large : .inline)
        #endif
        .toolbar {
            if app.isCompact {
                ToolbarItem(placement: .primaryAction) {
                    LibrarySortMenu()
                }
                ToolbarItem(placement: .primaryAction) {
                    OpenBackupToolbarButton()
                }
            } else {
                // Open Backup…, Sort, then the inspector toggle last, as on the Map, in one capsule.
                ToolbarItemGroup(placement: .primaryAction) {
                    OpenBackupToolbarButton()
                    LibrarySortMenu()
                    InspectorToolbarButton()
                }
            }
        }
    }

    /// "32 songs"; while a search is on, how many it shows of them: "2 of 32 songs".
    private func subtitle(showing shown: Int, searching: Bool) -> Text {
        searching
            ? Text(.libraryCountFiltered(shown, total: library.songs.count))
            : Text(.libraryCount(library.songs.count))
    }
}

/// The Library's search field: always showing under the large title on iPhone, so it's one tap away and
/// never left half drawn while the list settles; in the toolbar on iPad and the Mac.
private struct LibrarySearch: ViewModifier {
    @Binding var text: String
    let isCompact: Bool

    func body(content: Content) -> some View {
        #if os(iOS)
        if isCompact {
            content.searchable(
                text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(.librarySearchPrompt)
            )
        } else {
            content.searchable(text: $text, prompt: Text(.librarySearchPrompt))
        }
        #else
        content.searchable(text: $text, prompt: Text(.librarySearchPrompt))
        #endif
    }
}
