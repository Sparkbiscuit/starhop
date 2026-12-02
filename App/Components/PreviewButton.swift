import StarhopCore
import SwiftUI

/// Play one tap from any artwork (docs/spec/legal.md), in three styles (docs/design/m0-screens.md):
/// - `.artwork`: the art itself is the button, with a 20pt scrim circle and a 10pt glyph at the bottom
///   trailing corner (in proportion on covers over 50pt). Always shown on touch; with a pointer, on hover
///   or while it plays. 44pt hit area.
/// - `.overlay`: a 44pt glass circle, for the focus card's art.
/// - `.prominent`: a gold glass button reading "Preview" or "Pause".
///
/// A spinner shows after 150ms of loading. Playing is a gold fill with a `goldInk` glyph. No preview URL
/// disables it ("No Preview").
struct PreviewButton: View {
    enum Style: Sendable {
        case artwork
        case overlay
        case prominent
    }

    let song: Song
    var style: Style
    /// The art's size, for `.artwork`.
    var artSize: CGFloat = 48
    /// The art's corner radius, for `.artwork`; 18% of the size by default.
    var artCornerRadius: CGFloat?
    /// The glass circle's size, for `.overlay`: 44, or down to 32 on a zoomed-out map card. It still takes
    /// a 44pt touch.
    var overlayDiameter: CGFloat = 44
    /// Voice Control on the Mac names the song when several play buttons share a list.
    var isListRow: Bool

    init(
        song: Song, style: Style, artSize: CGFloat = 48, artCornerRadius: CGFloat? = nil,
        overlayDiameter: CGFloat = 44, isListRow: Bool = false
    ) {
        self.song = song
        self.style = style
        self.artSize = artSize
        self.artCornerRadius = artCornerRadius
        self.overlayDiameter = overlayDiameter
        self.isListRow = isListRow
    }

    @Environment(PreviewPlayer.self) private var player
    /// A finger works this window (iPhone, iPad, a touchscreen MacBook): the glyph always shows and the art
    /// takes a 44pt touch.
    @Environment(\.isTouchScreen) private var isTouchScreen
    /// The sample sky: its songs have no previews, so their play buttons aren't drawn (a play button that can't
    /// play is a dead control): the art alone, or nothing (docs/design/sample-sky.md, Nothing plays).
    @Environment(\.isSampleSky) private var isSampleSky
    @State private var isHovering = false

    /// A preview, or the whole song for an Apple Music subscriber.
    private var canPlay: Bool { player.canPlay(song) }

    private var phase: PreviewGlyph.Phase {
        switch player.state(for: song.id) {
        case .playing: .playing
        case .loading: .loading
        case .failed: .failed
        case .paused, .idle, .none: .stopped
        }
    }

    var body: some View {
        if isSampleSky, !canPlay {
            if style == .artwork {
                ArtworkView(template: song.artworkURL, size: artSize, key: song.effectiveKey, cornerRadius: artCornerRadius, showsCode: false)
                    .accessibilityHidden(true)
            }
        } else {
            button
        }
    }

    private var button: some View {
        Button {
            player.toggle(song)
        } label: {
            label
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!canPlay)
        .accessibilityLabel(accessibilityLabel)
        // A row's art says whose preview it plays ("Play Preview, Wasted"), where every row's once read
        // just "Play Preview". The focus card and Song's Preview button sit with the song's name already.
        .accessibilityValue(style == .artwork ? Text(verbatim: song.display.title) : Text(verbatim: ""))
        #if os(macOS)
        .accessibilityInputLabels([Text(.voiceControlPlay(song.display.title)), Text(accessibilityLabel)], isEnabled: isListRow)
        #endif
        .help(Text(accessibilityLabel))
    }

    @ViewBuilder
    private var label: some View {
        switch style {
        case .artwork:
            artworkLabel
        case .overlay:
            overlayLabel
        case .prominent:
            prominentLabel
        }
    }

    // MARK: - Styles

    private var artworkLabel: some View {
        // No code on the placeholder's star: the play badge takes the corner it would reach, and every row
        // with this art has the key in its own column.
        ArtworkView(template: song.artworkURL, size: artSize, key: song.effectiveKey, cornerRadius: artCornerRadius, showsCode: false)
            .overlay(alignment: .bottomTrailing) {
                if showsArtworkGlyph {
                    let badge = Self.badgeSize(artSize)
                    ZStack {
                        Circle().fill(phase == .playing ? AnyShapeStyle(Color.starGold) : AnyShapeStyle(Color.black.opacity(0.55)))
                        PreviewGlyph(phase: phase, size: badge / 2)
                            .foregroundStyle(phase == .playing ? Color.goldInk : Color.white)
                    }
                    .frame(width: badge, height: badge)
                    .padding(max(2, artSize * 0.06))
                    .transition(.opacity)
                }
            }
            // 44pt to touch without changing the layout: a 24pt or 32pt cover keeps its size in a row.
            .contentShape(Rectangle().inset(by: isTouchScreen ? Self.hitInset(artSize) : 0))
            .onHover { isHovering = $0 }
            .animation(.easeOut(duration: 0.15), value: showsArtworkGlyph)
    }

    /// The play badge: 20pt on covers up to 50pt, then 40% of the cover, so it stays in proportion on the
    /// iPad table's covers at the largest text sizes (up to 64pt).
    private static func badgeSize(_ artSize: CGFloat) -> CGFloat {
        max(20, artSize * 0.4)
    }

    /// A negative inset that grows a small cover's hit area to 44pt on touch screens.
    private static func hitInset(_ size: CGFloat) -> CGFloat {
        min(0, (size - 44) / 2)
    }

    /// On touch, always: nothing waits for a hover a finger can't make. With a pointer, on hover or while
    /// it plays.
    private var showsArtworkGlyph: Bool {
        guard canPlay else { return false }
        return isTouchScreen || isHovering || player.state(for: song.id) != nil
    }

    private var overlayLabel: some View {
        let d = overlayDiameter
        return PreviewGlyph(phase: phase, size: 16 * d / 44)
            .foregroundStyle(phase == .playing ? Color.goldInk : Color.primary)
            .frame(width: d, height: d)
            .glassEffect(phase == .playing ? .regular.tint(.starGold).interactive() : .regular.interactive(), in: .circle)
            .contentShape(Circle().inset(by: min(0, (d - 44) / 2)))
    }

    private var prominentLabel: some View {
        HStack(spacing: 6) {
            if canPlay {
                PreviewGlyph(phase: phase, size: 14)
                Text(phase == .playing ? .previewPause : player.playsInFull(song) ? .songActionPlay : .previewPlay)
            } else {
                Text(.previewNone)
            }
        }
        .font(.body.weight(.semibold))
        .foregroundStyle(canPlay ? Color.goldInk : Color.ink2)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 36)
        .glassEffect(canPlay ? .regular.tint(.starGold).interactive() : .regular, in: .capsule)
    }

    private var accessibilityLabel: LocalizedStringResource {
        guard canPlay else { return .previewNone }
        switch phase {
        case .playing: return player.toggleLabel(for: song, playing: true)
        case .failed: return .actionTryAgain
        case .loading, .stopped: return player.toggleLabel(for: song, playing: false)
        }
    }
}

/// The preview glyph: play, pause (swapped with a symbol replace), a spinner after 150ms of loading, or a
/// retry arrow after a failure.
struct PreviewGlyph: View {
    enum Phase: Hashable {
        case stopped
        case loading
        case playing
        case failed
    }

    let phase: Phase
    var size: CGFloat

    @State private var showsSpinner = false

    var body: some View {
        ZStack {
            if phase == .loading && showsSpinner {
                ProgressView()
                    .controlSize(.mini)
                    .tint(.white)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: size, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .frame(width: size * 1.4, height: size * 1.4)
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

#if DEBUG
private struct PreviewButtonGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                PreviewButton(song: PreviewSamples.songs[0], style: .artwork, artSize: 56)
                PreviewButton(song: PreviewSamples.songs[1], style: .artwork, artSize: 40)
                PreviewButton(song: PreviewSamples.noPreview, style: .artwork, artSize: 40)
            }
            ZStack(alignment: .bottomTrailing) {
                ArtworkView(template: nil, size: 160, key: PreviewSamples.keys[2], cornerRadius: 16)
                PreviewButton(song: PreviewSamples.songs[0], style: .overlay).padding(8)
            }
            PreviewButton(song: PreviewSamples.songs[0], style: .prominent)
            PreviewButton(song: PreviewSamples.noPreview, style: .prominent)
        }
        .padding(20)
        .frame(width: 320)
        .background(Color.nightNavy)
        .environment(PreviewPlayer())
    }
}

#Preview("Dark") {
    PreviewButtonGallery().preferredColorScheme(.dark)
}

#Preview("Light") {
    PreviewButtonGallery().preferredColorScheme(.light)
}
#endif
