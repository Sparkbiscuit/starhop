import StarhopCore
import SwiftUI

/// The transition editor (packet D fills it in): `.sheet` on iPhone, from wherever it's opened
/// (`AppModel.presentedTransition`), and `.inspector` on iPad and the Mac. A stub the shell can navigate
/// to: the two songs' titles and an empty state, and Done on the sheet.
struct TransitionEditor: View {
    enum Layout: Sendable {
        case sheet
        case inspector
    }

    let id: String
    var layout: Layout

    @Environment(LibraryModel.self) private var library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch layout {
        case .sheet:
            NavigationStack {
                content
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button {
                                dismiss()
                            } label: {
                                Text(.actionDone)
                            }
                        }
                    }
            }
        case .inspector:
            content
        }
    }

    @ViewBuilder
    private var content: some View {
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
