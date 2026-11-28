import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// "Add to Set" for a song (docs/design/m1-screens.md, Add to Set): one menu, New Set, a divider, then every
/// set and chain, newest change first, each with its glyph. Picking a set appends the song with a light tap
/// and nothing else: you stay where you are. New Set makes "Untitled Set" holding the song.
///
/// It's the submenu in the song context menus (the Library, the map's cards) and the iPhone Song page's
/// toolbar button, which shows the glyph alone. The models come in as values: the Mac builds a table's menu
/// where the scene's models can't be found. New Set asks the free plan (`gate`, the window's).
struct SongAddToSetMenu: View {
    let songID: String
    let library: LibraryModel
    let actions: LibraryActions
    let gate: ProGate

    var body: some View {
        Menu {
            Button {
                SongAddToSet.addToNewSet(songID, using: actions, gate: gate)
            } label: {
                Label { Text(.commandNewSet) } icon: { Image(systemName: "plus") }
            }
            if !library.setlists.isEmpty {
                Divider()
                ForEach(library.setlists) { setlist in
                    Button {
                        SongAddToSet.add(songID, to: setlist.id, using: actions)
                    } label: {
                        Label { Text(verbatim: setlist.name) } icon: { Image(systemName: setlist.kind.systemImage) }
                    }
                }
            }
        } label: {
            Label { Text(.commandAddToSet) } icon: { Image(systemName: Self.symbol) }
        }
        .accessibilityIdentifier("song.addToSet")
    }

    /// The glyph for Add to Set, wherever it shows.
    static let symbol = "text.badge.plus"
}

/// What Add to Set does, shared by its menu and the map's VoiceOver dialog.
@MainActor
enum SongAddToSet {
    /// Appends the song to the set or chain, with a light tap.
    static func add(_ songID: String, to setID: String, using actions: LibraryActions) {
        lightImpact()
        actions.addSongs([songID], toSet: setID)
    }

    /// Makes "Untitled Set" holding the song, with a light tap, unless the free plan's one set is taken (the
    /// plans sheet comes up instead).
    static func addToNewSet(_ songID: String, using actions: LibraryActions, gate: ProGate) {
        guard gate(.newSet) else { return }
        lightImpact()
        actions.newSet(kind: .set, songIDs: [songID])
    }

    private static func lightImpact() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }
}
