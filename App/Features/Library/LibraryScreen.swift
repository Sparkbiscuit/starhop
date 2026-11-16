import StarhopCore
import SwiftUI

/// The Library: STUB. The Library worker replaces this file (docs/design/m0-screens.md, Library): `List`
/// on iPhone, `Table` on iPad and the Mac, sort, search and the rows.
///
/// What the shell gives it: `LibraryModel.songs` (by title), `song(_:)` and `graph`; `AppModel.selection`,
/// `sort` (kept in UserDefaults), `searchText`, `searchFocusRequest` (⌘F), `isEditingText` (set it from the
/// search field's focus so Space types a space), `showSong(_:)` and `showOnMap(_:)`. The shell shows the
/// empty state itself, so this only ever runs with songs.
struct LibraryScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library

    var body: some View {
        List(library.songs) { song in
            Button {
                app.showSong(song.id)
            } label: {
                HStack(spacing: 12) {
                    PreviewButton(song: song, style: .artwork, artSize: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: song.display.title)
                            .font(.body)
                            .lineLimit(1)
                        Text(verbatim: song.display.artists)
                            .font(.subheadline)
                            .foregroundStyle(.ink2)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    KeyBadge(song.effectiveKey)
                        .frame(width: 40, alignment: .trailing)
                    BPMText(song.effectiveBPM)
                        .frame(width: 48, alignment: .trailing)
                }
                .frame(minHeight: 60)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        .navigationTitle(Text(.sectionLibrary))
        .toolbar {
            // iPad and the Mac get Open Backup from the shell's toolbar.
            if app.isCompact {
                ToolbarItem(placement: .primaryAction) {
                    OpenBackupToolbarButton()
                }
            }
        }
    }
}
