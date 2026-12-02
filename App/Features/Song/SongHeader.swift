import StarhopCore
import SwiftUI

/// The top of Song (docs/design/m0-screens.md, Song, 1): the art, the stored title (the header keeps
/// "(feat. ...)"), the artist, and the album and year. On the page the art is 220 and centred, with the
/// title in `.title2` bold; in the inspector it's 96 at the leading edge, the title beside it in `.title3`
/// semibold, and at accessibility sizes the words go under the art, with no line limits, so none are cut
/// off (gate round 3). The art plays the preview, one tap from any artwork (docs/spec/legal.md); VoiceOver
/// gets the same action from the Preview button just below.
struct SongHeader: View {
    let song: Song
    let layout: SongDetail.Layout
    /// Where the title's bottom edge sits in the header, for the page's inline title.
    var onTitleBottomChange: ((CGFloat) -> Void)?

    @Environment(PreviewPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        switch layout {
        case .page: page
        case .inspector: inspector
        }
    }

    private var page: some View {
        VStack(spacing: 0) {
            art(size: 220, cornerRadius: 20)
                .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                .padding(.bottom, 18)
            Text(verbatim: song.title)
                .font(.title2.bold())
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                // The page's heading, so VoiceOver's rotor finds it as it finds Mixes Into and Try Next.
                .accessibilityAddTraits(.isHeader)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.frame(in: .named(Self.space)).maxY
                } action: { bottom in
                    onTitleBottomChange?(bottom)
                }
            Text(verbatim: song.artist)
                .font(.body)
                .foregroundStyle(.ink2)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
            if let albumYear {
                albumYear
                    .font(.footnote)
                    .foregroundStyle(.ink2)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .coordinateSpace(.named(Self.space))
    }

    private nonisolated static let space = "song-header"

    private var inspector: some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        return layout {
            art(size: 96, cornerRadius: 14)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: song.title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(large ? nil : 4)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: song.artist)
                    .font(.body)
                    .foregroundStyle(.ink2)
                    .lineLimit(large ? nil : 3)
                if let albumYear {
                    albumYear
                        .font(.footnote)
                        .foregroundStyle(.ink2)
                        .lineLimit(large ? nil : 2)
                        .padding(.top, 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func art(size: CGFloat, cornerRadius: CGFloat) -> some View {
        Button {
            player.toggle(song)
        } label: {
            ArtworkView(template: song.artworkURL, size: size, key: song.effectiveKey, cornerRadius: cornerRadius)
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!player.canPlay(song))
        .accessibilityHidden(true)
    }

    /// "A Town Called Paradise · 2014", the album alone, the year alone, or nothing.
    private var albumYear: Text? {
        let album = song.album.trimmingCharacters(in: .whitespaces)
        let year = song.releaseDate.map { $0.formatted(.dateTime.year()) }
        switch (album.isEmpty ? nil : album, year) {
        case let (album?, year?): return Text(.songHeaderAlbumYear(album, year))
        case let (album?, nil): return Text(verbatim: album)
        case let (nil, year?): return Text(verbatim: year)
        case (nil, nil): return nil
        }
    }
}

/// Song's three actions (docs/design/rows.md, 4): Preview, Show in Star Map and Apple Music, each a glyph
/// over a word on the night, sharing the row in equal columns, at least 56pt tall. No tile, no glass, no
/// fill: the glyph is 20pt, gold for Preview and Show in Star Map and `ink1` for Apple Music, and the word
/// 13pt medium `ink1`. Preview with no preview is the same at 40%. At accessibility sizes they stack, the
/// glyph beside the word, each at least 44pt tall.
struct SongActions: View {
    let song: Song

    @Environment(AppModel.self) private var app
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isSampleSky) private var isSampleSky

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        layout {
            if showsCatalogActions { previewAction }
            GlyphWordButton(title: Text(.commandShowOnMap), stacked: stacked) {
                app.showOnMap(song.id)
            } glyph: {
                Image.symbol(AppSection.map.systemImage)
                    .foregroundStyle(Color.goldText)
            }
            if showsCatalogActions {
                GlyphWordButton(title: Text(.songActionAppleMusic), stacked: stacked) {
                    if let url = song.appleMusicURL { openURL(url) }
                } glyph: {
                    Image(systemName: "arrow.up.forward.app")
                        .foregroundStyle(Color.ink1)
                }
                .disabled(song.appleMusicURL == nil)
                .accessibilityLabel(Text(.commandOpenInAppleMusic))
            }
        }
    }

    /// The Preview and Apple Music actions. The demo store's songs (the store screenshots) have neither a
    /// preview nor an Apple Music link, and no store picture shows Apple Music
    /// (docs/marketing/store/visual-system.md), so Debug builds with `-StarhopDemoStore YES` leave both out.
    private var showsCatalogActions: Bool {
        // The sample sky's songs have neither either (docs/design/sample-sky.md, Nothing plays).
        if isSampleSky { return false }
        #if DEBUG
        return !DebugFlags.isDemoStore
        #else
        return true
        #endif
    }

    private var phase: PreviewGlyph.Phase {
        switch player.state(for: song.id) {
        case .playing: .playing
        case .loading: .loading
        case .failed: .failed
        case .paused, .idle, .none: .stopped
        }
    }

    private var previewAction: some View {
        let phase = phase
        let canPlay = player.canPlay(song)
        // "Play" for an Apple Music subscriber's whole song, "Preview" for everyone else's 30 seconds.
        let title: LocalizedStringResource = !canPlay ? .previewNone
            : phase == .playing ? .previewPause : player.playsInFull(song) ? .songActionPlay : .previewPlay
        let spoken: LocalizedStringResource = !canPlay ? .previewNone
            : phase == .failed ? .actionTryAgain : player.toggleLabel(for: song, playing: phase == .playing)
        return GlyphWordButton(title: Text(title), stacked: dynamicTypeSize.isAccessibilitySize) {
            player.toggle(song)
        } glyph: {
            PreviewActionGlyph(phase: phase)
                .foregroundStyle(Color.goldText)
        }
        .disabled(!canPlay)
        .accessibilityLabel(Text(spoken))
    }
}

/// One of Song's actions: its glyph (20pt) over its word (13pt medium, `ink1`) in an equal column, at least
/// 56pt tall, on the night; at accessibility sizes the glyph beside the word, at least 44pt tall. Disabled
/// at 40%. Pressed, it dims, and on iPad and the Mac the pointer lifts it a little.
private struct GlyphWordButton<Glyph: View>: View {
    let title: Text
    let stacked: Bool
    let action: () -> Void
    @ViewBuilder let glyph: Glyph

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            label
                .contentShape(Rectangle())
        }
        .buttonStyle(GlyphWordButtonStyle())
        .opacity(isEnabled ? 1 : 0.4)
    }

    @ViewBuilder
    private var label: some View {
        if stacked {
            HStack(spacing: 12) {
                glyph
                    .font(.title3.weight(.medium))
                    .frame(minWidth: 28)
                title
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.ink1)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        } else {
            VStack(spacing: 6) {
                glyph
                    .font(.system(size: 20, weight: .medium))
                    .frame(height: 24)
                title
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.ink1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
        }
    }
}

/// The actions' press: the glyph and word dim while held, and brighten back over the standard time.
private struct GlyphWordButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(Motion.standard, value: configuration.isPressed)
    }
}

/// Play, pause or retry, and a spinner in `goldText` after 150ms of loading.
private struct PreviewActionGlyph: View {
    let phase: PreviewGlyph.Phase

    @State private var showsSpinner = false

    var body: some View {
        ZStack {
            if phase == .loading && showsSpinner {
                ProgressView()
                    .controlSize(.small)
                    .tint(.goldText)
            } else {
                Image(systemName: symbol)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .task(id: phase) {
            showsSpinner = false
            guard phase == .loading else { return }
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled { showsSpinner = true }
        }
    }

    private var symbol: String {
        switch phase {
        case .playing: "pause.fill"
        case .failed: "arrow.clockwise"
        case .stopped, .loading: "play.fill"
        }
    }
}
