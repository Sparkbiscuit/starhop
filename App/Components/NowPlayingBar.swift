import StarhopCore
import SwiftUI

/// The player (docs/design/m0-screens.md, Preview playback). It shows only while a song is loaded. Tapping
/// the song opens it.
/// - **A preview:** art 32, the title and artists, play/pause (44pt), the Apple Music link, and a 2pt gold
///   progress line along the bottom.
/// - **A full song** (Apple Music subscribers): the same row, one line for the title and artists, and under
///   it the song's place: elapsed, a gold line to drag or tap (the playhead), and the time left. Same
///   height as the preview's, so nothing around the bar moves when one plays.
/// - `.accessory`: inside the iPhone tab bar's bottom accessory, which supplies the glass (tinted night
///   here too). When the tab bar minimizes, the inline form shows the art and play/pause only.
/// - `.capsule`: its own glass capsule, at most 480 wide, for iPad, the Mac and the iPhone fallback, tinted
///   night so rows scrolling under it don't fight its words (the whole-app audit, item 6).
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
            bar(song)
                // One container, so the UI tests can treat the bar's glass as they do the tab bar's.
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("player.bar")
        }
    }

    @ViewBuilder
    private func bar(_ song: Song) -> some View {
        switch style {
        case .accessory:
            content(song)
                .padding(.horizontal, isInline ? 4 : 10)
                // The accessory's own glass, tinted night so rows under it don't show through its words (the
                // whole-app audit, item 6). The tab bar accessory's glass is lighter than the capsule's, so
                // 0.9 here where the capsule needs 0.72 (desk 2026-11-17-full-songs).
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.nightNavy.opacity(0.9), in: .capsule)
        case .capsule:
            content(song)
                .padding(.leading, 8)
                .padding(.trailing, 6)
                .padding(.vertical, 6)
                .frame(maxWidth: 480)
                .glassEffect(.regular.tint(Color.nightNavy.opacity(0.72)), in: .capsule)
        }
    }

    private func content(_ song: Song) -> some View {
        let isFullSong = player.kind == .fullSong
        return HStack(spacing: 10) {
            if isFullSong && !isInline {
                fullSongInfo(song)
            } else {
                previewInfo(song)
            }
            playPause(song)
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
            if !isInline && !isFullSong {
                ProgressLine(progress: player.progress)
                    .padding(.horizontal, style == .capsule ? 14 : 4)
                    .offset(y: style == .capsule ? 6 : 2)
            }
        }
        .animation(Motion.standard, value: isFullSong)
    }

    // MARK: - A preview

    private func previewInfo(_ song: Song) -> some View {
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
        .accessibilityInputLabels([Text(verbatim: song.display.title)])
        .accessibilityHint(Text(.playerOpenSongHint))
    }

    @ViewBuilder
    private func subtitle(_ song: Song) -> some View {
        switch player.state {
        case .failed(_, .offline): Text(.previewOffline)
        case .failed: Text(.previewFailed)
        default: Text(verbatim: song.display.artists)
        }
    }

    // MARK: - A full song

    /// The whole 44pt strip of art and words opens the song, as a preview's does; the scrubber lies over
    /// the slot left for it under the title, so it takes its own touches.
    private func fullSongInfo(_ song: Song) -> some View {
        Button {
            app.showSong(song.id)
        } label: {
            HStack(spacing: 10) {
                ArtworkView(template: song.artworkURL, size: 32, key: song.effectiveKey)
                VStack(alignment: .leading, spacing: 3) {
                    Text(Self.titleLine(song))
                        .lineLimit(1)
                    Color.clear
                        .frame(height: Scrubber.height)
                        .anchorPreference(key: ScrubberSlot.self, value: .bounds) { $0 }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: song.display.title + ", " + song.display.artists))
        .accessibilityInputLabels([Text(verbatim: song.display.title)])
        .accessibilityHint(Text(.playerOpenSongHint))
        .overlayPreferenceValue(ScrubberSlot.self) { slot in
            GeometryReader { proxy in
                if let slot {
                    let frame = proxy[slot]
                    Scrubber(elapsed: player.elapsed, duration: player.duration) { player.seek(to: $0) }
                        .accessibilityIdentifier("player.position")
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                }
            }
        }
    }

    /// "Wasted  Tiësto, Matthew Koma": the title, then the artists in `ink2`, on one line.
    private static func titleLine(_ song: Song) -> AttributedString {
        var title = AttributedString(song.display.title)
        title.font = .subheadline.weight(.semibold)
        var artists = AttributedString("  " + song.display.artists)
        artists.font = .subheadline
        artists.foregroundColor = Color.ink2
        return title + artists
    }

    // MARK: - Play and pause

    private func playPause(_ song: Song) -> some View {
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
        .accessibilityLabel(Text(phase == .failed ? .actionTryAgain : player.toggleLabel(for: song, playing: phase == .playing)))
        .accessibilityIdentifier("player.playPause")
    }
}

/// A full song's place, under its title: elapsed, the line, and the time left ("1:12", "−2:22"), in
/// monospaced digits in columns that don't change width as the numbers do. The line is a 3pt track with the
/// played part in gold and an 8pt gold playhead, which grows while it's dragged. A tap or a drag anywhere on
/// it moves the song there when it's let go. VoiceOver reads it as an adjustable position, 15 seconds a
/// swipe.
private struct Scrubber: View {
    /// The row's height: the times and the track.
    static let height: CGFloat = 14

    let elapsed: TimeInterval
    let duration: TimeInterval
    let onSeek: (TimeInterval) -> Void

    /// Where a drag has got to, 0 to 1, until it's let go.
    @State private var dragFraction: Double?

    private var canSeek: Bool { duration > 0 }

    var body: some View {
        let fraction = dragFraction ?? (canSeek ? min(max(elapsed / duration, 0), 1) : 0)
        let shown = canSeek ? fraction * duration : elapsed
        let template = duration >= 3600 ? "\(RelationWords.minus)0:00:00" : "\(RelationWords.minus)00:00"
        HStack(spacing: 8) {
            time(PlaybackClock.text(shown), template: template, alignment: .leading)
            track(fraction)
            time(canSeek ? RelationWords.minus + PlaybackClock.text(max(0, duration.rounded(.down) - shown.rounded(.down))) : "",
                 template: template, alignment: .trailing)
        }
        .font(.caption2.monospacedDigit())
        .foregroundStyle(Color.ink2)
        .accessibilityElement()
        .accessibilityLabel(Text(.playerPosition))
        .accessibilityValue(Text(.playerPositionValue(PlaybackClock.spoken(elapsed), PlaybackClock.spoken(duration))))
        .accessibilityAdjustableAction { direction in
            guard canSeek else { return }
            switch direction {
            case .increment: onSeek(elapsed + 15)
            case .decrement: onSeek(elapsed - 15)
            @unknown default: break
            }
        }
    }

    private func time(_ text: String, template: String, alignment: Alignment) -> some View {
        Text(verbatim: template)
            .hidden()
            .overlay(alignment: alignment) {
                Text(verbatim: text)
                    .lineLimit(1)
                    .fixedSize()
            }
    }

    private func track(_ fraction: Double) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let isDragging = dragFraction != nil
            let knob: CGFloat = isDragging ? 12 : 8
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.2))
                    .frame(height: 3)
                Capsule()
                    .fill(Color.starGold)
                    .frame(width: max(0, width * fraction), height: 3)
                if canSeek {
                    Circle()
                        .fill(Color.starGold)
                        .frame(width: knob, height: knob)
                        .offset(x: min(max(0, width * fraction - knob / 2), max(0, width - knob)))
                }
            }
            .frame(maxHeight: .infinity)
            .animation(Motion.press, value: isDragging)
            // Taller than it looks, so a thumb finds it: the bar's padding below it, and a little above.
            .contentShape(Rectangle().inset(by: -8))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard canSeek, width > 0 else { return }
                        dragFraction = min(max(value.location.x / width, 0), 1)
                    }
                    .onEnded { value in
                        guard canSeek, width > 0 else { return }
                        let end = min(max(value.location.x / width, 0), 1)
                        onSeek(end * duration)
                        dragFraction = nil
                    }
            )
        }
        .frame(height: Self.height)
    }
}

/// Where the scrubber goes in the full song's strip: the slot under the title.
private struct ScrubberSlot: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Times in the player bar: "1:12", or "1:02:03" from an hour. Whole seconds, rounded down.
enum PlaybackClock {
    static func text(_ seconds: TimeInterval) -> String {
        let total = Int(min(max(0, seconds), 359_999).rounded(.down))
        let hours = total / 3600, minutes = total / 60 % 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }

    /// "1 minute, 12 seconds", for VoiceOver.
    static func spoken(_ seconds: TimeInterval) -> String {
        Duration.seconds(Int(min(max(0, seconds), 359_999).rounded(.down)))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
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
