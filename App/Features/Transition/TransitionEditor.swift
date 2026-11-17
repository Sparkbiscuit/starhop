import StarhopCore
import SwiftUI

/// The transition editor (packet D fills it in): `.page` pushed on iPhone, `.inspector` on iPad and the
/// Mac, as `SongDetail` is. A stub the shell can navigate to: the two songs' titles and an empty state.
struct TransitionEditor: View {
    enum Layout: Sendable {
        case page
        case inspector
    }

    let id: String
    var layout: Layout

    @Environment(LibraryModel.self) private var library

    var body: some View {
        if let transition = library.transitions.first(where: { $0.id == id }) {
            let from = library.song(transition.from)?.title ?? ""
            let to = library.song(transition.to)?.title ?? ""
            ContentUnavailableView {
                Label { Text(verbatim: from) } icon: { Image(systemName: "flame") }
            } description: {
                Text(verbatim: to)
            }
            .background(Color.nightNavy)
            .navigationTitle(Text(verbatim: from))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }
}
