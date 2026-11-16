import StarhopCore
import SwiftUI

/// The Map: STUB. The Map worker replaces this file with the real canvas (docs/design/m0-screens.md, Map).
///
/// What the shell gives it: `AppModel.focusID` (set by the shell to the last focus or the start of the
/// longest chain, and by Show Map after an import), `focus(on:)` / `goBack()` / `goForward()`,
/// `showSong(_:)` (push on iPhone, inspector elsewhere), `mapRequest` (Fit, zoom from the View menu),
/// `isGoToSongPresented` (⌘K), and `LibraryModel.graph`. The shell shows the empty state itself, so this
/// only ever runs with songs. It's always night.
struct MapScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library

    var body: some View {
        ZStack {
            Color.nightNavy.ignoresSafeArea()
            if let id = app.focusID, let song = library.song(id) {
                VStack(spacing: 16) {
                    ZStack(alignment: .bottomTrailing) {
                        ArtworkView(template: song.artworkURL, size: 200, key: song.effectiveKey, cornerRadius: 16)
                        PreviewButton(song: song, style: .overlay)
                            .padding(8)
                    }
                    VStack(spacing: 4) {
                        Text(verbatim: song.display.title)
                            .font(.title3.weight(.semibold))
                        Text(verbatim: song.display.artists)
                            .font(.subheadline)
                            .foregroundStyle(.ink2)
                    }
                    .multilineTextAlignment(.center)
                    HStack(spacing: 12) {
                        KeyBadge(song.effectiveKey, size: .large)
                        BPMText(song.effectiveBPM, style: .prominent)
                        EnergyMeter(song.effectiveEnergy)
                    }
                }
                .padding(20)
                .onTapGesture { app.showSong(id) }
            }
        }
        .environment(\.colorScheme, .dark)
        .navigationTitle(Text(.sectionMap))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
