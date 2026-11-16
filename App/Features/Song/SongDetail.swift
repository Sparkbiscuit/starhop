import StarhopCore
import SwiftUI

/// Song: STUB. The Library worker replaces this file (docs/design/m0-screens.md, Song): pushed on iPhone
/// (`.page`), in the inspector on iPad and the Mac (`.inspector`).
///
/// The shell routes to it: `navigationDestination(for: SongRoute.self)` on iPhone, and the inspector,
/// which shows `AppModel.inspectorSongID`.
struct SongDetail: View {
    enum Layout: Sendable {
        case page
        case inspector
    }

    let id: String
    var layout: Layout

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library

    var body: some View {
        if let song = library.song(id) {
            List {
                VStack(spacing: 14) {
                    ArtworkView(template: song.artworkURL, size: layout == .page ? 220 : 96, key: song.effectiveKey)
                    VStack(spacing: 4) {
                        Text(verbatim: song.title)
                            .font(layout == .page ? .title2.bold() : .title3.weight(.semibold))
                        Text(verbatim: song.artist)
                            .font(.body)
                            .foregroundStyle(.ink2)
                    }
                    .multilineTextAlignment(.center)
                    HStack(spacing: 10) {
                        PreviewButton(song: song, style: .prominent)
                        Button {
                            app.showOnMap(song.id)
                        } label: {
                            Text(.commandShowOnMap).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden)
            .background(Color.nightNavy)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }
}
