import StarhopCore
import SwiftUI

/// A song on the map (docs/design/m0-screens.md, Map): the focus card (hero on iPad and Mac, compact on
/// iPhone) or a node card. Map cards use fixed type sizes that scale with the zoom, not Dynamic Type.
///
/// One view plays both roles, so a hop morphs a card rather than swapping one card for another (gate
/// round 2: the swap drew two copies of the art, a stretched rail, and blank cards for a quarter second).
/// `focusAmount` (0 a node, 1 the focus) and `size` animate in the hop's spring, with the position, so the
/// card, its one picture and its names grow out of the tapped card, or shrink into their slot, together:
/// the title is drawn in every frame. What only one role has (the stats rows) swaps over the first 120ms,
/// the old row out before the new one comes in; the play glyph grows with the art, and the focus's glass
/// button takes over as the card lands. A
/// card taking the focus drops its key rail at once; an old focus gets its rail back as it settles into
/// its slot.
///
/// `scale` is the committed zoom and animates too, so a zoom change redraws the card at each step, crisp all
/// the way.
struct SongCard: View, Animatable {
    let card: MapLayout.Card
    let song: Song
    /// The table's sizes at zoom 1.
    let metrics: MapMetrics
    let axis: MapAxis
    /// A node card's artist line and tempo: 12pt, or 13 on the iPad's wider sky.
    let nodeDetailSize: CGFloat
    /// Lines this song's title takes on the hero focus card (1 or 2), whose height is fitted to them at
    /// this zoom (`MapModel`); the title is drawn in no more, from halfway toward the focus, so an old
    /// focus keeps them while it's still big.
    let heroTitleLines: Int
    /// The committed zoom, for fetching artwork at the size it ends up.
    let zoom: Double
    /// The zoom drawn now; animates.
    var scale: Double
    /// The card's size on the map now (its layout frame); animates.
    var size: CGSize
    /// 0 for a node card, 1 for the focus card; animates through a hop.
    var focusAmount: Double
    let isPlaying: Bool
    let isRinged: Bool

    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(scale, focusAmount), AnimatablePair(size.width, size.height)) }
        set {
            scale = newValue.first.first
            focusAmount = newValue.first.second
            size = CGSize(width: newValue.second.first, height: newValue.second.second)
        }
    }

    private var t: CGFloat { min(max(focusAmount, 0), 1) }

    /// How far the card is toward the role it's taking: 0 as a hop starts, 1 once it's there (and at rest).
    private var progress: CGFloat { card.isFocus ? t : 1 - t }

    /// What only one role has crossfades along `progress`, so it follows the spring rather than a clock:
    /// nothing in the card animates on its own, and everything stays where the morph puts it.
    private func ramp(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
        let x = min(max((progress - from) / (to - from), 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// How much the focus card's own stats show, and the node card's: the role it's leaving goes over the
    /// spring's first 18% (about the hop's first 60ms), and only then does the role it's taking come in, by
    /// 50% (about 120ms), so the same key and tempo never read twice at two sizes (gate round 3).
    private var focusParts: CGFloat { card.isFocus ? ramp(0.18, 0.5) : 1 - ramp(0, 0.18) }
    private var nodeParts: CGFloat { card.isFocus ? 1 - ramp(0, 0.18) : ramp(0.18, 0.5) }

    /// The focus's glass play button shows only once the card has nearly landed (and goes at once on an
    /// old focus): Liquid Glass smooths its own shape, so mid-hop it trails the growing art. Until then the
    /// node's scrim play glyph grows with the art in its place.
    private var glassParts: CGFloat { card.isFocus ? ramp(0.8, 1) : 1 - ramp(0, 0.2) }

    /// The rail faces the focus: leading or trailing on a horizontal map, top or bottom on a vertical one.
    private var railEdge: Edge {
        switch (axis, card.side) {
        case (.horizontal, .before): .trailing
        case (.horizontal, _): .leading
        case (.vertical, .before): .bottom
        case (.vertical, _): .top
        }
    }

    private var morph: CardMorph {
        let s = CGFloat(scale)
        let rail = 3 * s
        let insets: EdgeInsets = switch railEdge {
        case .leading: EdgeInsets(top: 0, leading: rail, bottom: 0, trailing: 0)
        case .trailing: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: rail)
        case .top: EdgeInsets(top: rail, leading: 0, bottom: 0, trailing: 0)
        case .bottom: EdgeInsets(top: 0, leading: 0, bottom: rail, trailing: 0)
        }
        return CardMorph(
            size: size, t: t, scale: s, focusStyle: metrics.focusStyle, nodeAxis: axis, rail: insets,
            nodeArt: metrics.nodeArt * s, focusArt: metrics.focusArt * s
        )
    }

    var body: some View {
        let s = CGFloat(scale)
        let t = t
        let morph = morph
        let radius = (16 + 8 * t) * s
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let focusParts = focusParts, nodeParts = nodeParts, glassParts = glassParts
        CardMorphLayout(morph: morph) {
            CardArt(
                song: song, size: morph.artFrame.width,
                requestSize: (card.isFocus ? metrics.focusArt : metrics.nodeArt) * zoom,
                cornerRadius: (10 + 6 * t) * s, scale: s, focusAmount: t,
                overlayScale: min(1, morph.artFrame.width / max(1, morph.focusArt)),
                isFocus: card.isFocus, glassParts: glassParts, isDimmed: card.step >= 2
            )
            names(t: t, s: s)
            nodeStats(s: s)
                .opacity(nodeParts)
            focusStats(s: s)
                .opacity(focusParts)
        }
        .frame(width: size.width, height: size.height)
        // Mid-hop the hero card grows taller after its art has grown, so what's below the title shows as
        // the card opens rather than hanging out of it.
        .clipShape(shape)
        .background { background(shape: shape, t: t, s: s) }
        // Fainter with distance, 100, 85, 70 and 55% at steps 1 to 4 (m1-screens.md); it animates with a
        // hop, as a card moves a step nearer or farther. The playing ring and the keyboard ring stay whole.
        .opacity(MapMetrics.opacity(atStep: card.step))
        .overlay { if isPlaying { PlayingRing(cornerRadius: radius, scale: s) } }
        .overlay {
            if isRinged {
                // The keyboard ring sits just outside the card, so it reads apart from the playing ring.
                RoundedRectangle(cornerRadius: radius + 4, style: .continuous)
                    .strokeBorder(Color.starGold, lineWidth: 2)
                    .padding(-4)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: Pieces

    /// `surface1` turning `surface2`, the hairline, the focus card's shadow, and a node's key rail.
    private func background(shape: RoundedRectangle, t: CGFloat, s: CGFloat) -> some View {
        // A card taking the focus drops its rail at once; one becoming a node gets it back over the last
        // quarter of the hop, when it's nearly its own size, so it never stretches across a focus card.
        let railOpacity = card.isFocus ? 0 : min(max((0.25 - t) / 0.25, 0), 1)
        return shape
            .fill(Color.surface1)
            .overlay { shape.fill(Color.surface2).opacity(t) }
            .overlay {
                // One shape the card's size, so it goes where the card goes, frame by frame; only its edge
                // (which changes at once when a card changes sides) and its opacity skip the hop's spring.
                // (Gate final check: a rail laid out with no animation at all was left where its card would
                // land, a coloured bar across the gliding cards' titles.)
                CardRail(edge: railEdge, thickness: 3 * s)
                    .fill(railColor)
                    .animation(nil) { $0.opacity(railOpacity) }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.hairline, lineWidth: 1))
            .shadow(color: .black.opacity(0.5 * t), radius: t > 0.001 ? 30 * s : 0, y: 16 * s * t)
    }

    private var railColor: Color {
        song.effectiveKey.map(KeyPalette.base) ?? Color.ink3
    }

    /// The title and artists: one block in both roles, its type growing from the node's to the focus's.
    /// The compact card (iPhone) wraps its artists as they need. The hero card (iPad and the Mac) keeps them
    /// on one line, scaled down to fit (Nick, 2026-11-16: "It's cleaner"), and takes the title lines its
    /// height was fitted to. Drawn in more, a title that only just wraps at a smaller zoom ran into the
    /// stats under it (Mac gate); held to them, it shrinks a hair instead (`MapTextFit`).
    private func names(t: CGFloat, s: CGFloat) -> some View {
        let parts = song.display
        let towardFocus = t >= 0.5
        let isHero = metrics.focusStyle == .hero
        let titleLines = isHero ? min(max(heroTitleLines, 1), 2) : 2
        let artistLines = isHero ? 1 : 2
        // The compact focus card's › sits at the end of its title row: its stats row has no room to spare.
        // From halfway, as the title takes its focus lines.
        let titleChevron = card.isFocus && towardFocus && !isHero
        return VStack(alignment: .leading, spacing: (1 + t) * s) {
            HStack(alignment: .firstTextBaseline, spacing: 6 * s) {
                Text(verbatim: parts.title)
                    .font(.system(size: (15 + 2 * t) * s, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(towardFocus ? titleLines : 1)
                    .minimumScaleFactor(towardFocus ? 0.9 : 0.8)
                    .allowsTightening(!towardFocus)
                if titleChevron {
                    Spacer(minLength: 0)
                    FocusCardChevron(scale: s)
                }
            }
            Text(verbatim: parts.artists)
                .font(.system(size: (nodeDetailSize + (14 - nodeDetailSize) * t) * s))
                .foregroundStyle(Color.ink2)
                .lineLimit(towardFocus ? artistLines : 1)
                .minimumScaleFactor(towardFocus && isHero ? 0.8 : 1)
        }
    }

    /// The key the hop into this card plays it in, when not its own (desk 2026-11-17-keys, note 1): only the
    /// card a shifted hop arrives at says so; its rim and own badge stay its own key.
    private var arrivingPlayedKey: MusicalKey? {
        guard let edge = card.edge, edge.to == card.songID, let key = edge.toPlayedKey, key != song.effectiveKey else {
            return nil
        }
        return key
    }

    /// A node's key and tempo: under the names when the map runs top to bottom, trailing when left to right.
    @ViewBuilder
    private func nodeStats(s: CGFloat) -> some View {
        switch axis {
        case .vertical:
            HStack(spacing: 5 * s) {
                MapKeyBadge(key: song.effectiveKey, size: .small, scale: s)
                if let played = arrivingPlayedKey { MapPlayedKeyBadge(key: played, scale: s) }
                MapBPM(bpm: song.effectiveBPM, prominent: false, scale: s, compactSize: nodeDetailSize)
            }
            .fixedSize()
        case .horizontal:
            VStack(alignment: .trailing, spacing: 3 * s) {
                HStack(spacing: 4 * s) {
                    if let played = arrivingPlayedKey { MapPlayedKeyBadge(key: played, scale: s) }
                    MapKeyBadge(key: song.effectiveKey, size: .small, scale: s)
                }
                MapBPM(bpm: song.effectiveBPM, prominent: false, scale: s, compactSize: nodeDetailSize)
            }
            .fixedSize()
        }
    }

    /// The focus card's key, tempo and energy, in one row. On the hero card (iPad and the Mac) the row ends
    /// in the › that says a tap on the card opens the song's page, as the sky's nameplate says
    /// (docs/design/navigation.md, The rules); the compact card's is on its title row (`names`).
    private func focusStats(s: CGFloat) -> some View {
        HStack(spacing: 6 * s) {
            MapKeyBadge(key: song.effectiveKey, size: .large, scale: s)
            MapBPM(bpm: song.effectiveBPM, prominent: true, scale: s)
                .layoutPriority(-1)
            if metrics.focusStyle == .hero { Spacer(minLength: 0) }
            MapEnergyMeter(value: song.effectiveEnergy, scale: s)
            if metrics.focusStyle == .hero { FocusCardChevron(scale: s) }
        }
    }
}

/// The focus card's ›: a tap on the card opens the song's page.
private struct FocusCardChevron: View {
    let scale: CGFloat

    var body: some View {
        // Never smaller than the nameplate's 13pt: on iPad the card's scale shrank it to a speck.
        Image(systemName: "chevron.right")
            .font(.system(size: max(13, 13 * scale), weight: .semibold))
            .foregroundStyle(Color.ink2)
            .accessibilityHidden(true)
    }
}

/// A node card's key rail: a bar `thickness` thick along one edge of the card.
private struct CardRail: Shape {
    var edge: Edge
    var thickness: CGFloat

    func path(in rect: CGRect) -> Path {
        let bar: CGRect = switch edge {
        case .leading: CGRect(x: rect.minX, y: rect.minY, width: thickness, height: rect.height)
        case .trailing: CGRect(x: rect.maxX - thickness, y: rect.minY, width: thickness, height: rect.height)
        case .top: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: thickness)
        case .bottom: CGRect(x: rect.minX, y: rect.maxY - thickness, width: rect.width, height: thickness)
        }
        return Path(bar)
    }
}

// MARK: - The morph

/// Where a card's art, names and stats sit at `t` (0 a node, 1 the focus) in a box of `size`: each is
/// placed where the node card would put it in this box and where the focus card would, and drawn between
/// the two by `t`. Both arrangements are worked out in the box as it is now, so the content grows with the
/// card, never ahead of it or behind it.
struct CardMorph: Equatable {
    var size: CGSize
    var t: CGFloat
    var scale: CGFloat
    var focusStyle: MapMetrics.FocusStyle
    /// How the node card is arranged: names and stats beside the art (vertical) or stats trailing.
    var nodeAxis: MapAxis
    /// The node's rail, as padding on the edge facing the focus.
    var rail: EdgeInsets
    var nodeArt: CGFloat
    var focusArt: CGFloat

    /// The hero's art grows a little behind the card (t^1.5), because the card has to grow much taller
    /// than it grows wide before the art fits; the compact card's keeps pace.
    var artEase: CGFloat { focusStyle == .hero ? pow(t, 1.5) : t }

    /// The node's content area: inside the rail and its 6pt padding.
    var nodeContent: CGRect {
        let p = 6 * scale
        return CGRect(
            x: rail.leading + p, y: rail.top + p,
            width: max(0, size.width - rail.leading - rail.trailing - 2 * p),
            height: max(0, size.height - rail.top - rail.bottom - 2 * p)
        )
    }

    var nodeArtFrame: CGRect {
        let c = nodeContent
        return CGRect(x: c.minX, y: c.midY - nodeArt / 2, width: nodeArt, height: nodeArt)
    }

    var focusArtFrame: CGRect {
        let p = 8 * scale
        switch focusStyle {
        case .compact:
            let side = max(0, min(focusArt, size.height - 2 * p))
            return CGRect(x: p, y: (size.height - side) / 2, width: side, height: side)
        case .hero:
            let side = max(0, size.width - 2 * p)
            return CGRect(x: p, y: p, width: side, height: side)
        }
    }

    var artFrame: CGRect { nodeArtFrame.lerp(to: focusArtFrame, artEase) }
}

/// Lays out a card's art, names, node stats and focus stats (in that order) by its `CardMorph`.
struct CardMorphLayout: Layout {
    let morph: CardMorph

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        morph.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 4 else { return }
        let m = morph, s = m.scale, t = m.t
        let w = bounds.width, h = bounds.height
        func put(_ index: Int, _ rect: CGRect) {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: rect.width, height: rect.height)
            )
        }
        let names = subviews[1], nodeStats = subviews[2], focusStats = subviews[3]
        func namesHeight(_ width: CGFloat) -> CGFloat {
            names.sizeThatFits(ProposedViewSize(width: max(0, width), height: nil)).height
        }

        let art = m.artFrame
        put(0, art)

        // The node card's arrangement in this box.
        let content = m.nodeContent
        let nodeStatsSize = nodeStats.sizeThatFits(.unspecified)
        let nodeX = m.nodeArtFrame.maxX + 8 * s
        let nodeNames: CGRect, nodeStatsRect: CGRect
        switch m.nodeAxis {
        case .vertical:
            let width = max(0, content.maxX - nodeX)
            let height = namesHeight(width)
            let top = content.midY - (height + 3 * s + nodeStatsSize.height) / 2
            nodeNames = CGRect(x: nodeX, y: top, width: width, height: height)
            nodeStatsRect = CGRect(origin: CGPoint(x: nodeX, y: top + height + 3 * s), size: nodeStatsSize)
        case .horizontal:
            let width = max(0, content.maxX - nodeStatsSize.width - 8 * s - nodeX)
            let height = namesHeight(width)
            nodeNames = CGRect(x: nodeX, y: content.midY - height / 2, width: width, height: height)
            nodeStatsRect = CGRect(
                origin: CGPoint(x: content.maxX - nodeStatsSize.width, y: content.midY - nodeStatsSize.height / 2),
                size: nodeStatsSize
            )
        }

        // The focus card's arrangement in this box.
        let focusArt = m.focusArtFrame
        let focusNames: CGRect, focusStatsRect: CGRect
        switch m.focusStyle {
        case .compact:
            // Names and stats as one block, centred against the art.
            let x = focusArt.maxX + 12 * s
            let width = max(0, w - 8 * s - x)
            let height = namesHeight(width)
            let stats = focusStats.sizeThatFits(ProposedViewSize(width: width, height: nil))
            let top = h / 2 - (height + 14 * s + stats.height) / 2
            focusNames = CGRect(x: x, y: top, width: width, height: height)
            focusStatsRect = CGRect(origin: CGPoint(x: x, y: top + height + 14 * s), size: stats)
        case .hero:
            // Under the art, the stats right under the names: the card is as tall as its text.
            let x = 10 * s
            let width = max(0, w - 20 * s)
            let height = namesHeight(width)
            let stats = focusStats.sizeThatFits(ProposedViewSize(width: width, height: nil))
            let top = focusArt.maxY + 10 * s
            focusNames = CGRect(x: x, y: top, width: width, height: height)
            focusStatsRect = CGRect(x: x, y: top + height + 10 * s, width: width, height: stats.height)
        }

        var namesRect = nodeNames.lerp(to: focusNames, t)
        if m.focusStyle == .hero {
            // On its way from beside the art to under it, the title keeps below the growing art rather than
            // crossing it: the more it sits over the art's width, the further it's held under the art.
            let over = min(max((art.maxX + 8 * s - namesRect.minX) / (24 * s), 0), 1)
            let below = art.maxY + 10 * s * t
            if over > 0, namesRect.minY < below {
                namesRect.origin.y += (below - namesRect.minY) * over
            }
        }
        if m.focusStyle == .compact && t >= 0.5 {
            // From halfway the compact focus card's names take the lines they need at this width (its
            // artists can wrap to a second) rather than a height part-way between the two roles', so the
            // second line doesn't snap in as the card lands. Its stats are already placed for them.
            names.place(
                at: CGPoint(x: bounds.minX + namesRect.minX, y: bounds.minY + namesRect.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: namesRect.width, height: nil)
            )
        } else {
            put(1, namesRect)
        }
        if m.nodeAxis == .vertical, m.focusStyle == .compact {
            // Both rows sit under the names: each travels between its own place and the other row's, so
            // they crossfade in one spot.
            let nodeTo = CGRect(origin: focusStatsRect.origin, size: nodeStatsSize)
            let focusFrom = CGRect(origin: nodeStatsRect.origin, size: focusStatsRect.size)
            put(2, nodeStatsRect.lerp(to: nodeTo, t))
            put(3, focusFrom.lerp(to: focusStatsRect, t))
        } else {
            // The node's row is at the trailing edge and the focus's under the names, far apart, so neither
            // travels (it would cross the names): each crossfades where it is, the focus's right under the
            // title wherever the title is.
            let gap = (m.focusStyle == .compact ? 14 : 10) * s
            put(2, nodeStatsRect)
            put(3, CGRect(
                x: namesRect.minX, y: namesRect.maxY + gap, width: focusStatsRect.width, height: focusStatsRect.height
            ))
        }
    }
}

private extension CGRect {
    func lerp(to other: CGRect, _ t: CGFloat) -> CGRect {
        CGRect(
            x: minX + (other.minX - minX) * t, y: minY + (other.minY - minY) * t,
            width: width + (other.width - width) * t, height: height + (other.height - height) * t
        )
    }
}

// MARK: - The art

/// A card's art: one picture in both roles, so it grows and shrinks as itself. On a node card it's the
/// preview button (docs/spec/legal.md: play one tap from any artwork), drawn as `PreviewButton(.artwork)`
/// is, with a scrim circle and the glyph at the bottom trailing corner, always on touch, on hover or while
/// playing with a pointer. On the focus card a tap on it opens Song like the rest of the card, and it
/// carries the 44pt glass `PreviewButton(.overlay)` (smaller when zoomed out, never under 32).
private struct CardArt: View {
    let song: Song
    let size: CGFloat
    let requestSize: CGFloat
    let cornerRadius: CGFloat
    let scale: CGFloat
    /// 0 for a node card's art, 1 for the focus card's: the scrim glyph grows to the glass button's size.
    let focusAmount: CGFloat
    /// The art's size as a share of the focus art's: the glass button grows and shrinks with it.
    let overlayScale: CGFloat
    /// The role it's taking.
    let isFocus: Bool
    /// How much the focus's glass button shows; the scrim glyph shows the rest of the time.
    let glassParts: CGFloat
    /// From step 2 out the art is dimmed to 80% as well as the card's own fade, so a step further reads
    /// further away.
    let isDimmed: Bool

    @Environment(PreviewPlayer.self) private var player
    /// A finger works this window (iPhone, iPad, a touchscreen MacBook).
    @Environment(\.isTouchScreen) private var isTouchScreen
    @State private var isHovering = false

    private var phase: PreviewGlyph.Phase {
        switch player.state(for: song.id) {
        case .playing: .playing
        case .loading: .loading
        case .failed: .failed
        case .paused, .idle, .none: .stopped
        }
    }

    /// On touch, always; with a pointer, on hover or while it plays.
    private var showsGlyph: Bool {
        guard player.canPlay(song) else { return false }
        return isTouchScreen || isHovering || player.state(for: song.id) != nil
    }

    /// The glass button's diameter: 44pt at zoom 1, smaller zoomed out (never under 32), so it doesn't cover a
    /// quarter of the art.
    private var glassDiameter: CGFloat { min(44, max(32, 44 * scale)) }

    var body: some View {
        // The scrim glyph: 20pt on a node card, growing toward the glass button's size and place with the art.
        let glyph = 20 * scale + (glassDiameter - 20 * scale) * focusAmount
        let nodeInset = max(2, size * 0.06)
        let inset = nodeInset + (8 * scale - nodeInset) * focusAmount
        Button {
            player.toggle(song)
        } label: {
            MapArtwork(song: song, size: size, requestSize: requestSize, cornerRadius: cornerRadius)
                .opacity(isDimmed ? 0.8 : 1)
                .overlay(alignment: .bottomTrailing) {
                    if showsGlyph {
                        ZStack {
                            Circle().fill(phase == .playing ? AnyShapeStyle(Color.starGold) : AnyShapeStyle(Color.black.opacity(0.55)))
                            PreviewGlyph(phase: phase, size: glyph / 2)
                                .foregroundStyle(phase == .playing ? Color.goldInk : Color.white)
                        }
                        .frame(width: glyph, height: glyph)
                        .padding(inset)
                        .opacity(1 - glassParts)
                        .transition(.opacity)
                    }
                }
                .contentShape(Rectangle().inset(by: isTouchScreen ? min(0, (size - 44) / 2) : 0))
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!player.canPlay(song))
        // On the focus card the art is part of the card: a tap opens Song.
        .allowsHitTesting(!isFocus)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: showsGlyph)
        .help(Text(player.toggleLabel(for: song, playing: phase == .playing)))
        .overlay(alignment: .bottomTrailing) {
            if glassParts > 0.001 {
                // The touch stays 44.
                PreviewButton(song: song, style: .overlay, overlayDiameter: glassDiameter * overlayScale)
                    .padding(8 * scale * overlayScale)
                    .opacity(glassParts)
                    .allowsHitTesting(isFocus)
                    .transition(.identity)
            }
        }
        .accessibilityHidden(true)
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
        guard let key else { return contrast == .increased ? .ink3 : .clear }
        return KeyPalette.base(key).opacity(KeyPalette.strokeOpacity(highContrast: contrast == .increased))
    }

    var body: some View {
        let m = metrics
        let shape = RoundedRectangle(cornerRadius: 6 * scale, style: .continuous)
        if let key {
            Text(verbatim: KeyName.code(key))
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
        } else {
            // No key yet: the badge's shape, a blank chip, never a "?" (docs/design/usability-1.md, 2).
            EmptyKeyBadge.fill
                .clipShape(shape)
                .frame(width: m.minWidth * scale, height: m.height * scale)
                .overlay(shape.strokeBorder(stroke, style: EmptyKeyBadge.outline))
                .accessibilityHidden(true)
        }
    }
}

/// A tempo on a map card: the number in monospaced digits, with "BPM" beside it on the focus card. A node
/// card's is 12pt (`compactSize`), 13 on the iPad.
struct MapBPM: View {
    let bpm: Double?
    let prominent: Bool
    let scale: CGFloat
    var compactSize: CGFloat = 12

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3 * scale) {
            // No tempo is blank, never a "?" (docs/design/usability-1.md, 2). Whole, as every list shows it:
            // only the Song page's tile keeps the decimal (usability-2, 9).
            Text(verbatim: bpm.map(BPMText.whole) ?? BPMText.blank)
                .font(.system(size: (prominent ? 22 : compactSize) * scale, weight: prominent ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if prominent, bpm != nil {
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
            // @Sendable over plain values, as EnergyMeter: the card animates on every hop, and a main-actor
            // closure here would trap if SwiftUI laid it out on its async render thread.
            ForEach(0..<10, id: \.self) { @Sendable index in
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
/// art grows out of the tapped card without a flash. `size` is drawn (and animates through a hop);
/// `requestSize` is what's fetched, the committed size. The placeholder is drawn only while there's no
/// picture, so a card fading in or out (each piece takes the opacity on its own) never shows the note
/// through its cover (gate round 3).
struct MapArtwork: View {
    let song: Song
    let size: CGFloat
    let requestSize: CGFloat
    let cornerRadius: CGFloat

    @Environment(\.displayScale) private var displayScale
    @State private var loaded: CGImage?

    private var url: URL? {
        ArtworkLoader.url(template: song.artworkURL, points: requestSize, scale: displayScale)
    }

    var body: some View {
        let image = url.flatMap(ArtworkLoader.shared.cachedImage) ?? loaded ?? MapArtwork.anyCached(song.artworkURL, scale: displayScale)
        ZStack {
            if let image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    // A sharper copy replacing a smaller one (a hop asks for the focus size) swaps in place:
                    // animated, it would crossfade with a frozen copy of the old picture at its old size.
                    // The first picture still crossfades with the placeholder.
                    .animation(nil, value: ObjectIdentifier(image))
                    .transition(.opacity)
            } else {
                ArtworkPlaceholder(key: song.effectiveKey, size: size)
                    .transition(.opacity)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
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


/// "⑂ 2B" on a tree card: the key a hop plays the song in, in that key's colour on its 16% tint, as the
/// "in 2B" chip and Jot's capsule (the tuning fork means "played in" everywhere).
struct MapPlayedKeyBadge: View {
    let key: MusicalKey
    let scale: CGFloat

    var body: some View {
        let colour = KeyPalette.color(key, scheme: ColorScheme.dark)
        HStack(spacing: 2 * scale) {
            Image(systemName: "tuningfork")
                .font(.system(size: 9 * scale, weight: .semibold))
            Text(verbatim: KeyName.code(key))
                .font(.system(size: 11 * scale, weight: .semibold, design: .monospaced))
        }
        .foregroundStyle(colour)
        .padding(.horizontal, 5 * scale)
        .frame(height: 18 * scale)
        .background(colour.opacity(0.16), in: Capsule())
        .accessibilityHidden(true)
    }
}
