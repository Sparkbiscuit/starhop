import StarhopCore
import StarhopStore
import SwiftUI

/// One song in the iPhone Library (docs/design/m0-screens.md, SongRow): the art, which plays the preview,
/// then the title and artists, then the key badge and the BPM in fixed right-aligned columns, so every row
/// lines up. At least 60pt tall. Tapping it pushes Song; swiping right or the context menu shows it on the
/// map. When the text is too big for the columns (accessibility sizes), the badge and BPM move under the
/// artist.
struct SongRow: View {
    let song: Song
    /// While the Library fits a song: what the mix check says about this one after it, shown after the
    /// artist (the band, or a proven link's flames).
    var fit: MixCheckResult?
    /// In the Couldn't Read list: why its music file wasn't read, after the artist ("Dom Dolla · File not
    /// found"). Its context menu then leads with the file's action.
    var fileReason: LocalizedStringResource?

    @Environment(AppModel.self) private var app
    @Environment(PreviewPlayer.self) private var player
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(FullTrackQueue.self) private var fileReading: FullTrackQueue?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var keyColumn: CGFloat = 40
    @ScaledMetric(relativeTo: .subheadline) private var bpmColumn: CGFloat = 48
    /// The least room the names need before the columns give way to the stacked layout.
    @ScaledMetric(relativeTo: .body) private var namesMinimum: CGFloat = 120

    var body: some View {
        HStack(alignment: dynamicTypeSize.isAccessibilitySize ? .top : .center, spacing: 12) {
            PreviewButton(song: song, style: .artwork, artSize: 48)
            Button {
                app.showSong(song.id)
            } label: {
                ViewThatFits(in: .horizontal) {
                    columns
                    stacked
                }
                // The row's full 60pt height opens the song, not just the two lines of text.
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                .contentShape(Rectangle())
                // The row keeps its own colours rather than the button's tint.
                .foregroundStyle(Color.primary)
            }
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            .accessibilityAction(named: Text(.commandShowOnMap)) {
                app.showOnMap(song.id)
            }
        }
        .frame(minHeight: 60)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                app.showOnMap(song.id)
            } label: {
                Label {
                    Text(.commandShowOnMap)
                } icon: {
                    Image.symbol(AppSection.map.systemImage)
                }
            }
            .tint(.swipeSlate)
        }
        .contextMenu {
            SongMenuItems(
                song: song, app: app, player: player, library: library, actions: actions, files: fileReading,
                fileActionFirst: fileReason != nil
            )
        }
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: song.display.title)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(1)
            HStack(spacing: 6) {
                // The artist truncates first; the band and the reason keep their words.
                Text(verbatim: song.display.artists)
                    .font(.subheadline)
                    .foregroundStyle(.ink2)
                    .lineLimit(1)
                if let fileReason {
                    LibraryFileReason(reason: fileReason)
                        .foregroundStyle(.ink2)
                        .layoutPriority(1)
                }
                if let fit {
                    LibraryFitMark(result: fit)
                        .layoutPriority(1)
                }
            }
        }
    }

    /// Names, then the key and BPM columns.
    private var columns: some View {
        HStack(spacing: 8) {
            names
                .frame(minWidth: 0, idealWidth: namesMinimum, maxWidth: .infinity, alignment: .leading)
            SongRowFacts(song: song)
        }
    }

    /// Accessibility sizes: names over the badge and BPM, wrapping instead of truncating.
    private var stacked: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: song.display.title)
                .font(.body)
                .foregroundStyle(.primary)
            Text(verbatim: song.display.artists)
                .font(.subheadline)
                .foregroundStyle(.ink2)
            if let fileReason {
                LibraryFileReason(reason: fileReason, leadingDot: false)
                    .foregroundStyle(.ink2)
            }
            if let fit {
                LibraryFitMark(result: fit)
            }
            SongRowFacts(song: song)
                .padding(.top, 2)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// What a song's context menu offers, in a row or the table: Show on Map, the preview, Add Next… (the Song
/// Picker), Add to Set ▸, Apple Music, then while it applies Read File Again or Locate File… for its music
/// file (first instead, in the Couldn't Read list). The models come in as values: the Mac builds a table's
/// menu where the scene's models can't be found.
struct SongMenuItems: View {
    let song: Song
    let app: AppModel
    let player: PreviewPlayer
    let library: LibraryModel
    let actions: LibraryActions
    var files: FullTrackQueue?
    /// The Couldn't Read list: the file's action leads.
    var fileActionFirst = false

    @Environment(\.openURL) private var openURL

    var body: some View {
        let hasFileAction = FileActions.available(for: song, files: files) != nil
        if hasFileAction, fileActionFirst {
            SongFileMenuItem(song: song, files: files, library: library, app: app)
            Divider()
        }
        items
        if hasFileAction, !fileActionFirst {
            Divider()
            SongFileMenuItem(song: song, files: files, library: library, app: app)
        }
    }

    @ViewBuilder
    private var items: some View {
        Button {
            app.showOnMap(song.id)
        } label: {
            Label {
                Text(.commandShowOnMap)
            } icon: {
                Image.symbol(AppSection.map.systemImage)
            }
        }
        Button {
            player.toggle(song)
        } label: {
            let playing = player.isPlaying(song.id)
            Label {
                Text(player.toggleLabel(for: song, playing: playing))
            } icon: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
            }
        }
        .disabled(!player.canPlay(song))
        Button {
            app.requestPicker(.next(from: song.id))
        } label: {
            Label { Text(.commandAddNext) } icon: { Image(systemName: "plus") }
        }
        Button {
            app.requestJot(AppModel.JotRequest(fromSongID: song.id))
        } label: {
            Label { Text(.jotTitle) } icon: { Image(systemName: "square.and.pencil") }
        }
        Button {
            app.findPath(from: song.id)
        } label: {
            Label { Text(.commandFindPath) } icon: { Image(systemName: "point.topleft.down.to.point.bottomright.curvepath") }
        }
        Button {
            app.showFits(song.id)
        } label: {
            Label { Text(.libraryFitsShow) } icon: { Image(systemName: "line.3.horizontal.decrease") }
        }
        SongAddToSetMenu(songID: song.id, library: library, actions: actions, gate: app.proGate)
        if let url = song.appleMusicURL {
            Button {
                openURL(url)
            } label: {
                Label {
                    Text(.commandOpenInAppleMusic)
                } icon: {
                    Image(systemName: "arrow.up.forward.app")
                }
            }
        }
    }
}

extension Color {
    /// The leading swipe's fill: the night slate of `surface3` in its dark form, in both appearances, so
    /// its white label reads (13:1) and it's never system blue or white on gold.
    static let swipeSlate = Color(.sRGB, red: 0x23 / 255, green: 0x2B / 255, blue: 0x3C / 255)
}

/// The iPhone Library: a plain list over the night, with a large title.
struct LibraryList: View {
    let songs: [Song]

    var body: some View {
        List(songs) { song in
            SongRow(song: song)
                // No line between the search field and the first song.
                .listRowSeparator(song.id == songs.first?.id ? .hidden : .automatic, edges: .top)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                .listRowSeparatorTint(.hairline)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
    }
}
