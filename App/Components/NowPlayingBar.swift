import StarhopCore
import SwiftUI

/// The preview player (docs/design/m0-screens.md, Preview playback): art 32, the title and artists,
/// play/pause (44pt), the Apple Music link, and a 2pt gold progress line along the bottom. It shows only
/// while a preview is loaded. Tapping it opens the song.
/// - `.accessory`: inside the iPhone tab bar's bottom accessory, which supplies the glass. When the tab
///   bar minimizes, the inline form shows the art and play/pause only.
/// - `.capsule`: its own glass capsule, at most 480 wide, for iPad, the Mac and the iPhone fallback.
struct NowPlayingBar: View {
    enum Style: Sendable {
        case accessory
        case capsule
    }

    let style: Style

    @Environment(PreviewPlayer.self) private var player
    @Environment(AppModel.self) private var app
    #if os(iOS)
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    #endif

    private var isInline: Bool {
        #if os(iOS)
        style == .accessory && placement == .inline
        #else
        false
        #endif
    }

    var body: some View {
        if let song = player.song {
            switch style {
            case .accessory:
                content(song)
                    .padding(.horizontal, isInline ? 4 : 10)
            case .capsule:
                content(song)
                    .padding(.leading, 8)
                    .padding(.trailing, 6)
                    .padding(.vertical, 6)
                    .frame(maxWidth: 480)
                    .glassEffect(.regular, in: .capsule)
            }
        }
    }

    private func content(_ song: Song) -> some View {
        HStack(spacing: 10) {
            Button {
                app.showSong(song.id)
            } label: {
                HStack(spacing: 10) {
                    ArtworkView(template: song.artworkURL, size: 32, key: song.effectiveKey)
                    if !isInline {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: song.display.title)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            subtitle(song)
                                .font(.caption)
                                .foregroundStyle(.ink2)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                // As tall as play/pause beside it, so the whole 44pt strip opens the song.
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: song.display.title + ", " + song.display.artists))
            .accessibilityHint(Text(.playerOpenSongHint))

            playPause
            if !isInline, let url = song.appleMusicURL {
                Link(destination: url) {
                    Image(systemName: "arrow.up.forward.app")
                        .font(.system(size: 17, weight: .medium))
                        // 44pt to touch, as play/pause beside it (docs/design/m0-screens.md, Targets).
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.ink2)
                .accessibilityLabel(Text(.commandOpenInAppleMusic))
                .help(Text(.commandOpenInAppleMusic))
            }
        }
        .overlay(alignment: .bottom) {
            if !isInline {
                ProgressLine(progress: player.progress)
                    .padding(.horizontal, style == .capsule ? 14 : 4)
                    .offset(y: style == .capsule ? 6 : 2)
            }
        }
    }

    @ViewBuilder
    private func subtitle(_ song: Song) -> some View {
        switch player.state {
        case .failed(_, .offline): Text(.previewOffline)
        case .failed: Text(.previewFailed)
        default: Text(verbatim: song.display.artists)
        }
    }

    private var playPause: some View {
        let phase: PreviewGlyph.Phase = switch player.state {
        case .playing: .playing
        case .loading: .loading
        case .failed: .failed
        case .paused, .idle: .stopped
        }
        return Button {
            player.toggleCurrent()
        } label: {
            PreviewGlyph(phase: phase, size: 17)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(phase == .playing ? .commandPausePreview : phase == .failed ? .actionTryAgain : .commandPlayPreview))
    }
}

/// The 2pt gold line along the bottom of the bar.
private struct ProgressLine: View {
    let progress: Double

    var body: some View {
        GeometryReader { geometry in
            Capsule()
                .fill(Color.starGold)
                .frame(width: geometry.size.width * progress, height: 2)
                .animation(.linear(duration: 0.1), value: progress)
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }
}

#if DEBUG
private struct NowPlayingBarGallery: View {
    @State private var player = PreviewPlayer()

    var body: some View {
        VStack(spacing: 20) {
            NowPlayingBar(style: .capsule)
            NowPlayingBar(style: .accessory)
        }
        .padding(20)
        .frame(width: 420)
        .background(Color.nightNavy)
        .environment(player)
        .environment(AppModel())
        .task { player.play(PreviewSamples.songs[0]) }
    }
}

#Preview("Dark") {
    NowPlayingBarGallery().preferredColorScheme(.dark)
}

#Preview("Light") {
    NowPlayingBarGallery().preferredColorScheme(.light)
}
#endif
