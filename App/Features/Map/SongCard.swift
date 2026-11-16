import StarhopCore
import SwiftUI

/// A song on the map (docs/design/m0-screens.md, Map): the focus card (hero on iPad and Mac, compact on
/// iPhone) or a node card. Map cards use fixed type sizes that scale with the zoom, not Dynamic Type.
///
/// `scale` is the committed zoom and is animatable, so a zoom change redraws the card at each step, crisp
/// all the way. A refocus swaps a node for the focus card (or back); the card shape and the art carry
/// `matchedGeometryEffect` ids ("card-" and "art-" plus the card's identity), so they grow and shrink
/// between the two. The outgoing role's layer leaves in 0.12s and the incoming one shows at once, so the
/// growing card and art are seen whole, not as two ghosts; during a hop the incoming text fades in once
/// the card has mostly grown, so it never sits outside a card still on its way.
struct SongCard: View, Animatable {
    let card: MapLayout.Card
    let song: Song
    /// The table's sizes at zoom 1.
    let metrics: MapMetrics
    let axis: MapAxis
    /// The committed zoom, for fetching artwork at the size it ends up.
    let zoom: Double
    /// The zoom drawn now; animates.
    var scale: Double
    let namespace: Namespace.ID
    let isPlaying: Bool
    let isRinged: Bool
    /// True while a hop runs: a card's role layer that appears now holds its text back a moment.
    var isHopping = false

    nonisolated var animatableData: Double {
        get { scale }
        set { scale = newValue }
    }

    var body: some View {
        Group {
            if card.isFocus {
                FocusCardBody(
                    card: card, song: song, metrics: metrics, zoom: zoom, scale: scale, namespace: namespace,
                    isPlaying: isPlaying, revealsText: isHopping
                )
                .transition(Self.roleSwap)
            } else {
                NodeCardBody(
                    card: card, song: song, metrics: metrics, axis: axis, zoom: zoom, scale: scale, namespace: namespace,
                    isPlaying: isPlaying, revealsText: isHopping
                )
                .transition(Self.roleSwap)
            }
        }
        .overlay {
            if isRinged {
                // The keyboard ring sits just outside the card, so it reads apart from the playing ring.
                let radius = (card.isFocus ? 24 : 16) * scale + 4
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.starGold, lineWidth: 2)
                    .padding(-4)
                    .allowsHitTesting(false)
            }
        }
    }

    /// Between the focus and node layers of one card: the new one at once, the old one gone in 0.12s.
    private static let roleSwap = AnyTransition.asymmetric(
        insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.12))
    )
}

/// The text of a role layer that appears mid-hop: hidden, then in over 0.2s once the card has mostly
/// grown (the hop is a 0.5s spring).
private let textReveal = Animation.easeOut(duration: 0.2).delay(0.24)

// MARK: - The focus card

private struct FocusCardBody: View {
    let card: MapLayout.Card
    let song: Song
    let metrics: MapMetrics
    let zoom: Double
    let scale: Double
    let namespace: Namespace.ID
    let isPlaying: Bool

    @State private var textShown: Bool

    init(
        card: MapLayout.Card, song: Song, metrics: MapMetrics, zoom: Double, scale: Double, namespace: Namespace.ID,
        isPlaying: Bool, revealsText: Bool
    ) {
        self.card = card
        self.song = song
        self.metrics = metrics
        self.zoom = zoom
        self.scale = scale
        self.namespace = namespace
        self.isPlaying = isPlaying
        _textShown = State(initialValue: !revealsText)
    }

    private var size: CGSize {
        CGSize(width: metrics.focusSize.width * scale, height: metrics.focusSize.height * scale)
    }

    var body: some View {
        let s = scale
        let shape = RoundedRectangle(cornerRadius: 24 * s, style: .continuous)
        ZStack(alignment: .topLeading) {
            shape
                .fill(Color.surface2)
                .overlay(shape.strokeBorder(Color.hairline, lineWidth: 1))
                .shadow(color: .black.opacity(0.5), radius: 30 * s, y: 16 * s)
                .matchedGeometryEffect(id: "card-" + card.id, in: namespace)
            switch metrics.focusStyle {
            case .hero: hero
            case .compact: compact
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay { if isPlaying { PlayingRing(cornerRadius: 24 * s, scale: s) } }
        .onAppear {
            if !textShown { withAnimation(textReveal) { textShown = true } }
        }
    }

    private var art: some View {
        let s = scale
        let side = metrics.focusArt * s
        return MapArtwork(
            song: song, size: side, requestSize: metrics.focusArt * zoom, cornerRadius: 16 * s,
            match: MapArtwork.Match(id: "art-" + card.id, namespace: namespace)
        )
            .overlay(alignment: .bottomTrailing) {
                // 44pt at zoom 1, smaller with the card when zoomed out (never under 32), so at low zoom it
                // doesn't cover a quarter of the art; the touch stays 44.
                PreviewButton(song: song, style: .overlay, overlayDiameter: min(44, max(32, 44 * s)))
                    .padding(8 * s)
            }
    }

    private var titleBlock: some View {
        let s = scale
        let parts = song.display
        return VStack(alignment: .leading, spacing: 2 * s) {
            Text(verbatim: parts.title)
                .font(.system(size: 17 * s, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .minimumScaleFactor(0.9)
            Text(verbatim: parts.artists)
                .font(.system(size: 14 * s))
                .foregroundStyle(Color.ink2)
                .lineLimit(1)
        }
    }

    private var stats: some View {
        let s = scale
        return HStack(spacing: 6 * s) {
            MapKeyBadge(key: song.effectiveKey, size: .large, scale: s)
            MapBPM(bpm: song.effectiveBPM, prominent: true, scale: s)
                .layoutPriority(-1)
            if metrics.focusStyle == .hero { Spacer(minLength: 0) }
            MapEnergyMeter(value: song.effectiveEnergy, scale: s)
        }
    }

    private var hero: some View {
        let s = scale
        return VStack(alignment: .leading, spacing: 0) {
            art
            titleBlock
                .padding(.top, 10 * s)
                .padding(.horizontal, 2 * s)
                .opacity(textShown ? 1 : 0)
            Spacer(minLength: 0)
            stats
                .padding(.horizontal, 2 * s)
                .opacity(textShown ? 1 : 0)
        }
        .padding(8 * s)
        .padding(.bottom, 2 * s)
    }

    /// iPhone: the art at the leading edge, the names and the stats beside it as one block centred against
    /// the art (until M1's action row fills the card's foot).
    private var compact: some View {
        let s = scale
        return HStack(alignment: .center, spacing: 12 * s) {
            art
            VStack(alignment: .leading, spacing: 14 * s) {
                titleBlock
                stats
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(textShown ? 1 : 0)
        }
        .padding(8 * s)
    }
}

// MARK: - A node card

private struct NodeCardBody: View {
    let card: MapLayout.Card
    let song: Song
    let metrics: MapMetrics
    let axis: MapAxis
    let zoom: Double
    let scale: Double
    let namespace: Namespace.ID
    let isPlaying: Bool

    @State private var textShown: Bool

    init(
        card: MapLayout.Card, song: Song, metrics: MapMetrics, axis: MapAxis, zoom: Double, scale: Double,
        namespace: Namespace.ID, isPlaying: Bool, revealsText: Bool
    ) {
        self.card = card
        self.song = song
        self.metrics = metrics
        self.axis = axis
        self.zoom = zoom
        self.scale = scale
        self.namespace = namespace
        self.isPlaying = isPlaying
        _textShown = State(initialValue: !revealsText)
    }

    private var size: CGSize {
        CGSize(width: metrics.nodeSize.width * scale, height: metrics.nodeSize.height * scale)
    }

    /// The rail faces the focus: leading or trailing on a horizontal map, top or bottom on a vertical one.
    private var railEdge: Edge {
        switch (axis, card.side) {
        case (.horizontal, .before): .trailing
        case (.horizontal, _): .leading
        case (.vertical, .before): .bottom
        case (.vertical, _): .top
        }
    }

    var body: some View {
        let s = scale
        let shape = RoundedRectangle(cornerRadius: 16 * s, style: .continuous)
        let rail = 3 * s
        ZStack(alignment: .topLeading) {
            shape
                .fill(Color.surface1)
                .overlay(alignment: Alignment(railEdge)) {
                    Rectangle()
                        .fill(railColor)
                        .frame(
                            width: railEdge == .leading || railEdge == .trailing ? rail : nil,
                            height: railEdge == .top || railEdge == .bottom ? rail : nil
                        )
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color.hairline, lineWidth: 1))
                .matchedGeometryEffect(id: "card-" + card.id, in: namespace)
            content
                .padding(railPadding)
                .padding(6 * s)
        }
        .frame(width: size.width, height: size.height)
        .opacity(card.step >= 2 ? 0.85 : 1)
        .overlay { if isPlaying { PlayingRing(cornerRadius: 16 * s, scale: s) } }
        .onAppear {
            if !textShown { withAnimation(textReveal) { textShown = true } }
        }
    }

    private var railColor: Color {
        song.effectiveKey.map(KeyPalette.base) ?? Color.ink3
    }

    private var railPadding: EdgeInsets {
        let rail = 3 * scale
        switch railEdge {
        case .leading: return EdgeInsets(top: 0, leading: rail, bottom: 0, trailing: 0)
        case .trailing: return EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: rail)
        case .top: return EdgeInsets(top: rail, leading: 0, bottom: 0, trailing: 0)
        case .bottom: return EdgeInsets(top: 0, leading: 0, bottom: rail, trailing: 0)
        }
    }

    /// Step 2's art is dimmed to 80% as well as the card's 85%, so one step further reads further away.
    private var art: some View {
        let s = scale
        return MapPreviewArt(
            song: song, size: metrics.nodeArt * s, requestSize: metrics.nodeArt * zoom, cornerRadius: 10 * s, scale: s,
            match: MapArtwork.Match(id: "art-" + card.id, namespace: namespace)
        )
        .opacity(card.step >= 2 ? 0.8 : 1)
    }

    private var names: some View {
        let s = scale
        let parts = song.display
        return VStack(alignment: .leading, spacing: 1 * s) {
            Text(verbatim: parts.title)
                .font(.system(size: 15 * s, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .allowsTightening(true)
            Text(verbatim: parts.artists)
                .font(.system(size: 12 * s))
                .foregroundStyle(Color.ink2)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var content: some View {
        let s = scale
        switch axis {
        case .vertical:
            HStack(alignment: .center, spacing: 8 * s) {
                art
                VStack(alignment: .leading, spacing: 3 * s) {
                    names
                    HStack(spacing: 5 * s) {
                        MapKeyBadge(key: song.effectiveKey, size: .small, scale: s)
                        MapBPM(bpm: song.effectiveBPM, prominent: false, scale: s)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(textShown ? 1 : 0)
            }
            .frame(maxHeight: .infinity)
        case .horizontal:
            HStack(alignment: .center, spacing: 8 * s) {
                art
                names
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(textShown ? 1 : 0)
                VStack(alignment: .trailing, spacing: 3 * s) {
                    MapKeyBadge(key: song.effectiveKey, size: .small, scale: s)
                    MapBPM(bpm: song.effectiveBPM, prominent: false, scale: s)
                }
                .fixedSize()
                .opacity(textShown ? 1 : 0)
            }
            .frame(maxHeight: .infinity)
        }
    }
}

private extension Alignment {
    init(_ edge: Edge) {
        switch edge {
        case .leading: self = .leading
        case .trailing: self = .trailing
        case .top: self = .top
        case .bottom: self = .bottom
        }
    }
}

// MARK: - The playing ring

/// The playing card's 2pt gold ring and its `waveform` badge, the app's only loop (still with Reduce
/// Motion).
private struct PlayingRing: View {
    let cornerRadius: CGFloat
    let scale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(Color.starGold, lineWidth: 2)
            .overlay(alignment: .topTrailing) {
                Image(systemName: "waveform")
                    .font(.system(size: 11 * scale, weight: .bold))
                    .foregroundStyle(Color.goldInk)
                    .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                    .frame(width: 24 * scale, height: 24 * scale)
                    .background(Color.starGold, in: Circle())
                    .offset(x: 7 * scale, y: -7 * scale)
            }
            .allowsHitTesting(false)
            .transition(.opacity)
            .accessibilityHidden(true)
    }
}

// MARK: - Pieces at fixed sizes

/// A key badge at the map's fixed sizes, scaled by the zoom: the Library's `KeyBadge` follows Dynamic
/// Type, map cards don't. Same colours: key-colour text on the key colour's fill, with a stroke (70% with
/// Increase Contrast).
struct MapKeyBadge: View {
    enum Size {
        case small
        case large
    }

    let key: MusicalKey?
    let size: Size
    let scale: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var metrics: (height: CGFloat, minWidth: CGFloat, font: CGFloat) {
        size == .small ? (18, 30, 11) : (30, 52, 17)
    }

    private var text: Color {
        guard let key else { return .ink2 }
        return KeyPalette.color(key, scheme: colorScheme)
    }

    private var fill: Color {
        guard let key else { return .clear }
        return KeyPalette.base(key).opacity(KeyPalette.fillOpacity(colorScheme))
    }

    private var stroke: Color {
        guard let key else { return .hairline }
        return KeyPalette.base(key).opacity(KeyPalette.strokeOpacity(highContrast: contrast == .increased))
    }

    var body: some View {
        let m = metrics
        let shape = RoundedRectangle(cornerRadius: 6 * scale, style: .continuous)
        let code: String = key.map(KeyName.code) ?? "?"
        Text(verbatim: code)
            .font(.system(size: m.font * scale, weight: .semibold, design: .monospaced))
            .foregroundStyle(text)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, m.height * 0.28 * scale)
            .frame(minWidth: m.minWidth * scale)
            .frame(height: m.height * scale)
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(stroke, lineWidth: 1))
            .accessibilityHidden(true)
    }
}

/// A tempo on a map card: the number in monospaced digits, with "BPM" beside it on the focus card.
struct MapBPM: View {
    let bpm: Double?
    let prominent: Bool
    let scale: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3 * scale) {
            Text(verbatim: bpm.map(BPMText.format) ?? "?")
                .font(.system(size: (prominent ? 22 : 12) * scale, weight: prominent ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(bpm == nil ? AnyShapeStyle(Color.ink2) : AnyShapeStyle(.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if prominent {
                Text(.bpmUnit)
                    .font(.system(size: 12 * scale, weight: .semibold))
                    .foregroundStyle(Color.ink2)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .accessibilityHidden(true)
    }
}

/// Energy as ten rising bars, at a fixed size for the focus card.
struct MapEnergyMeter: View {
    let value: Int?
    let scale: CGFloat

    var body: some View {
        let filled = min(max(value ?? 0, 0), 10)
        let height = 14 * scale, bar = 2.5 * scale
        HStack(alignment: .bottom, spacing: 1.5 * scale) {
            ForEach(0..<10, id: \.self) { index in
                RoundedRectangle(cornerRadius: bar / 2, style: .continuous)
                    .fill(index < filled ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.ink3.opacity(0.45)))
                    .frame(width: bar, height: height * (0.3 + 0.7 * Double(index) / 9))
            }
        }
        .frame(height: height, alignment: .bottom)
        .fixedSize()
        .accessibilityHidden(true)
    }
}

// MARK: - Artwork

/// Album art for the map. Unlike `ArtworkView` it never drops back to the placeholder once it has shown
/// a picture: while a zoom or a hop asks for a bigger size, it keeps the best cover it already has, so the
/// art grows out of the tapped card without a flash. `size` is drawn (and may animate); `requestSize` is
/// what's fetched, the committed size.
///
/// With a `match`, the picture itself carries the `matchedGeometryEffect`, inside its frame, so in a hop
/// it really grows and shrinks between the node and focus sizes rather than jumping to its new size.
struct MapArtwork: View {
    struct Match {
        let id: String
        let namespace: Namespace.ID
    }

    let song: Song
    let size: CGFloat
    let requestSize: CGFloat
    let cornerRadius: CGFloat
    var match: Match?

    @Environment(\.displayScale) private var displayScale
    @State private var loaded: CGImage?

    private var url: URL? {
        ArtworkLoader.url(template: song.artworkURL, points: requestSize, scale: displayScale)
    }

    var body: some View {
        let image = url.flatMap(ArtworkLoader.shared.cachedImage) ?? loaded ?? MapArtwork.anyCached(song.artworkURL, scale: displayScale)
        let picture = ZStack {
            ArtworkPlaceholder(key: song.effectiveKey, size: size)
            if let image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        Group {
            if let match {
                picture
                    .matchedGeometryEffect(id: match.id, in: match.namespace)
                    .frame(width: size, height: size)
            } else {
                picture
                    .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url else { return }
            if let cached = ArtworkLoader.shared.cachedImage(for: url) {
                loaded = cached
                return
            }
            guard let image = await ArtworkLoader.shared.image(for: url), !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { loaded = image }
        }
    }

    /// Any size of this cover already decoded this run, largest first.
    static func anyCached(_ template: String?, scale: CGFloat) -> CGImage? {
        guard template != nil else { return nil }
        for pixels in stride(from: 800, through: 100, by: -100) {
            if let url = ArtworkLoader.url(template: template, points: CGFloat(pixels) / scale, scale: scale),
               let image = ArtworkLoader.shared.cachedImage(for: url) {
                return image
            }
        }
        return nil
    }

    /// Starts loading the covers a hop is likely to need, so the art that grows is already sharp.
    static func prefetch(_ songs: [Song], points: CGFloat, scale: CGFloat) {
        for song in songs {
            guard let url = ArtworkLoader.url(template: song.artworkURL, points: points, scale: scale),
                  ArtworkLoader.shared.cachedImage(for: url) == nil else { continue }
            Task { _ = await ArtworkLoader.shared.image(for: url) }
        }
    }
}

/// A node card's art as its preview button (docs/spec/legal.md: play one tap from any artwork), drawn as
/// `PreviewButton(.artwork)` is: a scrim circle with the glyph at the bottom trailing corner, always on
/// touch, on hover or while playing with a pointer; gold while playing.
struct MapPreviewArt: View {
    let song: Song
    let size: CGFloat
    let requestSize: CGFloat
    let cornerRadius: CGFloat
    let scale: CGFloat
    var match: MapArtwork.Match?

    @Environment(PreviewPlayer.self) private var player
    @State private var isHovering = false

    private var phase: PreviewGlyph.Phase {
        switch player.state(for: song.id) {
        case .playing: .playing
        case .loading: .loading
        case .failed: .failed
        case .paused, .idle, .none: .stopped
        }
    }

    private var showsGlyph: Bool {
        guard song.hasPreview else { return false }
        #if os(macOS)
        return isHovering || player.state(for: song.id) != nil
        #else
        return true
        #endif
    }

    var body: some View {
        Button {
            player.toggle(song)
        } label: {
            MapArtwork(song: song, size: size, requestSize: requestSize, cornerRadius: cornerRadius, match: match)
                .overlay(alignment: .bottomTrailing) {
                    if showsGlyph {
                        ZStack {
                            Circle().fill(phase == .playing ? AnyShapeStyle(Color.starGold) : AnyShapeStyle(Color.black.opacity(0.55)))
                            PreviewGlyph(phase: phase, size: 10 * scale)
                                .foregroundStyle(phase == .playing ? Color.goldInk : Color.white)
                        }
                        .frame(width: 20 * scale, height: 20 * scale)
                        .padding(max(2, size * 0.06))
                        .transition(.opacity)
                    }
                }
                #if os(iOS)
                .contentShape(Rectangle().inset(by: min(0, (size - 44) / 2)))
                #endif
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!song.hasPreview)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: showsGlyph)
        .accessibilityHidden(true)
        .help(Text(phase == .playing ? .commandPausePreview : .commandPlayPreview))
    }
}
