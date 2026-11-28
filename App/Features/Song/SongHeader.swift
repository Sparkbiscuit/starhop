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

/// Song's three actions (docs/design/m0-screens.md, Song, 2), equal widths: Preview (gold), Show on Map
/// and Apple Music (glass). Each is an icon over a short label, as a Maps place card does, so all three fit
/// side by side in a 320pt inspector; at accessibility sizes they stack, icon beside label. They share one
/// glass container.
struct SongActions: View {
    let song: Song

    @Environment(AppModel.self) private var app
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        GlassEffectContainer(spacing: 10) {
            layout {
                if showsCatalogTiles { previewTile }
                ActionTile(title: Text(.commandShowOnMap), stacked: stacked) {
                    app.showOnMap(song.id)
                } icon: {
                    Image.symbol(AppSection.map.systemImage)
                }
                if showsCatalogTiles {
                    ActionTile(title: Text(.songActionAppleMusic), stacked: stacked) {
                        if let url = song.appleMusicURL { openURL(url) }
                    } icon: {
                        Image(systemName: "arrow.up.forward.app")
                    }
                    .disabled(song.appleMusicURL == nil)
                    .accessibilityLabel(Text(.commandOpenInAppleMusic))
                }
            }
        }
    }

    /// The Preview and Apple Music tiles. The demo store's songs (the store screenshots) have neither a preview
    /// nor an Apple Music link, and no store picture shows Apple Music (docs/marketing/store/visual-system.md), so
    /// Debug builds with `-StarhopDemoStore YES` leave both out.
    private var showsCatalogTiles: Bool {
        #if DEBUG
        !DebugFlags.isDemoStore
        #else
        true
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

    private var previewTile: some View {
        let phase = phase
        let canPlay = player.canPlay(song)
        // "Play" for an Apple Music subscriber's whole song, "Preview" for everyone else's 30 seconds.
        let title: LocalizedStringResource = !canPlay ? .previewNone
            : phase == .playing ? .previewPause : player.playsInFull(song) ? .songActionPlay : .previewPlay
        let spoken: LocalizedStringResource = !canPlay ? .previewNone
            : phase == .failed ? .actionTryAgain : player.toggleLabel(for: song, playing: phase == .playing)
        return ActionTile(title: Text(title), prominent: canPlay, stacked: stacked) {
            player.toggle(song)
        } icon: {
            TileGlyph(phase: phase)
        }
        .disabled(!canPlay)
        .accessibilityLabel(Text(spoken))
    }

    private var stacked: Bool {
        dynamicTypeSize.isAccessibilitySize
    }
}

/// One of Song's actions: a glass tile, gold with `goldInk` for the prominent one.
private struct ActionTile<Icon: View>: View {
    let title: Text
    var prominent = false
    let stacked: Bool
    let action: () -> Void
    @ViewBuilder let icon: Icon

    @Environment(\.isEnabled) private var isEnabled
    @ScaledMetric(relativeTo: .caption) private var tileHeight: CGFloat = 58

    var body: some View {
        #if os(macOS)
        // The Mac's glass button style draws a small fixed radius whatever the border shape says; drawn
        // here instead, the tiles get the continuous 12 that sits beside the strip's 16.
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        if prominent && isEnabled {
            Button(action: action) {
                label
                    .foregroundStyle(Color.goldInk)
                    .frame(maxWidth: .infinity, minHeight: stacked ? 44 : tileHeight - 16)
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(.starGold).interactive(), in: shape)
        } else {
            secondaryButton(cornerRadius: 12)
        }
        #else
        iosBody
        #endif
    }

    #if os(iOS)
    @ViewBuilder
    private var iosBody: some View {
        if prominent && isEnabled {
            Button(action: action) {
                label
                    .foregroundStyle(Color.goldInk)
                    .frame(maxWidth: .infinity, minHeight: stacked ? 44 : tileHeight - 16)
            }
            .buttonBorderShape(.roundedRectangle(radius: 16))
            // The small size's narrower padding leaves "Show on Map" room in a 320pt inspector.
            .controlSize(stacked ? .regular : .small)
            .buttonStyle(.glassProminent)
            .tint(.starGold)
        } else {
            secondaryButton(cornerRadius: 16)
        }
    }
    #endif

    /// A secondary tile: `surface2`, an `ink1` title and a gold glyph (desk 2026-11-17-whole-app, item 3).
    /// Only Preview fills gold.
    private func secondaryButton(cornerRadius: CGFloat) -> some View {
        Button(action: action) {
            label
                .frame(maxWidth: .infinity, minHeight: stacked ? 44 : tileHeight - 16)
        }
        .buttonStyle(.secondary(cornerRadius: cornerRadius))
    }

    /// The glyph: `goldInk` on the gold fill, `goldText` on a secondary tile, `ink3` when disabled.
    private var iconStyle: Color {
        guard isEnabled else { return .ink3 }
        return prominent ? .goldInk : .goldText
    }

    @ViewBuilder
    private var label: some View {
        if stacked {
            HStack(spacing: 10) {
                icon.font(.body.weight(.semibold)).foregroundStyle(iconStyle)
                title.font(.body.weight(.semibold))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        } else {
            VStack(spacing: 5) {
                icon
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(iconStyle)
                    .frame(height: 22)
                title
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.vertical, 8)
        }
    }
}

/// Play, pause or retry, and a spinner in `goldInk` after 150ms of loading (never white on gold).
private struct TileGlyph: View {
    let phase: PreviewGlyph.Phase

    @State private var showsSpinner = false

    var body: some View {
        ZStack {
            if phase == .loading && showsSpinner {
                ProgressView()
                    .controlSize(.small)
                    .tint(.goldInk)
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
