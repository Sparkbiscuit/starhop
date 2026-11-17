import SwiftUI

/// One set or chain (packet E1 fills it in). A stub the shell can navigate to: the set's name and an empty
/// state. The page can open a moment before `LibraryModel.setlists` holds a set created just now, so it
/// copes with finding nothing.
struct SetPage: View {
    let id: String

    @Environment(LibraryModel.self) private var library

    var body: some View {
        let setlist = library.setlist(id)
        let name = setlist?.name ?? ""
        ContentUnavailableView {
            Label { Text(verbatim: name) } icon: { Image(systemName: (setlist?.kind ?? .set).systemImage) }
        }
        .background(Color.nightNavy)
        .navigationTitle(Text(verbatim: name))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
