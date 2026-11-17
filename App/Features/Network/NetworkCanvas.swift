import StarhopCore
import SwiftUI

/// The Network in the Map (docs/design/m1-network.md): the star chart once it's laid out, the empty state
/// when Linked Songs has nothing to show, or the sky alone while a big chart is laid out.
struct NetworkLayer: View {
    let model: NetworkModel
    /// Show is All Songs.
    @Binding var show: NetworkShow
    /// Show in Tree: the song becomes the focus and the tree comes back.
    let onShowInTree: (String) -> Void

    var body: some View {
        ZStack {
            if model.isPlaced, let layout = model.layout {
                if layout.isEmpty {
                    NetworkEmptyState(show: $show)
                        .transition(.opacity)
                } else {
                    NetworkCanvas(model: model, layout: layout, onShowInTree: onShowInTree)
                }
            }
        }
        .animation(Motion.standard, value: model.layout?.isEmpty)
    }
}

/// Songs but no transitions, under Linked Songs: "No transitions yet", and a button that shows every song.
private struct NetworkEmptyState: View {
    @Binding var show: NetworkShow

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(.networkEmptyTitle)
            } icon: {
                Image(systemName: "sparkles")
            }
        } actions: {
            Button {
                show = .all
            } label: {
                Text(.networkEmptyShowAll)
            }
            .buttonStyle(.bordered)
            .goldToolbarTint()
        }
    }
}

/// The chart's canvas: a two-way `ScrollView` over the layout, with the sky at half strength, the lines,
/// the stars and their labels, back to front, on the tree's canvas machinery (pinch, the scroll position,
/// the off-screen hold). Content is the layout's bounds times the zoom plus a viewport of room, half each
/// side, so any star can come to the middle.
///
/// Touch: a tap on a star shows it in the tree. Mac: a click rings it (the focus moves, the Network stays),
/// a double click or Return shows it in the tree, Space plays it, the arrow keys move the ring. A double
/// tap on the sky fits. Long press or right click: Play Preview, Show in Tree, Show Song, Open in Apple
/// Music.
struct NetworkCanvas: View {
    @Bindable var model: NetworkModel
    let layout: NetworkLayout
    let onShowInTree: (String) -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(PreviewPlayer.self) private var player
    @FocusState private var keyboardFocused: Bool
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 11

    /// The tree's sky seed: the same stars.
    private static let starSeed: UInt64 = 0x5354_4152_484F_5021

    private var ring: String? { model.ring(focus: app.focusID) }

    /// The ringed star, the playing one and the hovered one, in that order.
    private var labelPins: [String] {
        let playing = player.song.flatMap { player.isPlaying($0.id) ? $0.id : nil }
        return [ring, playing, model.hovered].compactMap { $0 }
    }

    var body: some View {
        let content = model.content(for: layout, zoom: model.zoom)
        let ring = ring
        ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
                sky(content)
                NetworkChart(
                    model: model, layout: layout, zoom: model.zoom, content: content, ring: ring,
                    labels: model.labels, isLive: true, onTap: tap, onShowInTree: showInTree
                )
                .opacity(model.chartOpacity)
            }
            .frame(width: content.size.width, height: content.size.height, alignment: .topLeading)
            .simultaneousGesture(magnify)
            .scaleEffect(model.liveScale, anchor: model.liveAnchor)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(.networkSpoken(NetworkText.counts(layout))))
        }
        .scrollIndicators(.hidden)
        #if os(macOS)
        .scrollEdgeEffectStyle(.soft, for: .top)
        #endif
        .defaultScrollAnchor(model.startAnchor(in: layout), for: .initialOffset)
        .scrollPosition($model.position)
        .onScrollGeometryChange(for: CGPoint.self) { geometry in
            geometry.contentOffset
        } action: { _, offset in
            model.scrollReported(offset)
        }
        .onScrollPhaseChange { _, phase in
            if phase == .interacting { model.userMoved() }
        }
        .overlay {
            if let ghost = model.ghost {
                NetworkGhostView(model: model, ghost: ghost)
                    .id(ghost.id)
            }
        }
        .focusable()
        .focused($keyboardFocused)
        .focusEffectDisabled()
        .onKeyPress(.upArrow) { moveRing(.up) }
        .onKeyPress(.downArrow) { moveRing(.down) }
        .onKeyPress(.leftArrow) { moveRing(.left) }
        .onKeyPress(.rightArrow) { moveRing(.right) }
        .onKeyPress(.return) {
            guard let ring else { return .ignored }
            showInTree(ring)
            return .handled
        }
        .onKeyPress(.space) {
            guard let ring, let song = library.song(ring), song.hasPreview else { return .ignored }
            player.toggle(song)
            return .handled
        }
        .onKeyPress(.escape) {
            guard model.keyRing != nil else { return .ignored }
            model.keyRing = nil
            return .handled
        }
        // Space in the Song menu plays the ringed star.
        .onChange(of: ring, initial: true) { _, ring in
            app.mapRingSongID = ring
        }
        // The ringed, playing and hovered stars are named first, whatever the room.
        .onChange(of: labelPins, initial: true) { _, pins in
            model.setLabelPins(pins)
        }
        .onChange(of: NetworkChart.labelFontSize(labelSize), initial: true) { _, size in
            model.setLabelFontSize(size)
        }
        .onAppear {
            model.appeared()
            #if os(macOS)
            keyboardFocused = true
            #endif
        }
        .onDisappear {
            model.disappeared()
            if app.mapRingSongID == ring { app.mapRingSongID = nil }
        }
    }

    /// The sky at half strength, panning with the chart: double tap fits.
    private func sky(_ content: MapContent) -> some View {
        Color.clear
            .frame(width: content.size.width, height: content.size.height)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { model.fit(animated: true) }
            .overlay(alignment: .topLeading) {
                StarField(
                    seed: Self.starSeed, size: content.size, origin: content.origin, world: model.world,
                    zoom: model.zoom
                )
                .opacity(0.5)
            }
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                model.pinchChanged(magnification: value.magnification, anchor: value.startAnchor)
            }
            .onEnded { _ in
                model.pinchEnded()
            }
    }

    private func moveRing(_ direction: NetworkNavigation.Direction) -> KeyPress.Result {
        model.moveRing(direction, focus: app.focusID)
        return .handled
    }

    /// Touch: the press shows, the ring comes to the star, then it opens in the tree. Mac: the click rings
    /// it, as the focus, and the Network stays.
    private func tap(_ id: String) {
        #if os(macOS)
        guard app.focusID != id else {
            model.keyRing = nil
            return
        }
        model.clicked(id)
        app.focus(on: id)
        #else
        model.keyRing = id
        model.press(id)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Motion.systemReduceMotion ? 0 : 140))
            model.press(nil)
            onShowInTree(id)
        }
        #endif
    }

    private func showInTree(_ id: String) {
        onShowInTree(id)
    }
}

/// The chart's layers, back to front: the lines (and the brighter lines of the ringed and hovered stars,
/// fading in and out as they change), the stars, then the labels over everything. Its pieces are the
/// canvas's own children, so VoiceOver reads the stars in `NetworkOrder` inside the canvas.
///
/// The canvas draws it live; a `NetworkGhost` draws a frozen copy of an old chart while it fades.
struct NetworkChart: View {
    let model: NetworkModel
    let layout: NetworkLayout
    let zoom: Double
    let content: MapContent
    let ring: String?
    /// The named stars and their sides (`NetworkModel.labels`, or the ghost's own).
    let labels: [String: NetworkLabels.Side]
    let isLive: Bool
    var onTap: ((String) -> Void)?
    var onShowInTree: ((String) -> Void)?

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(LibraryActions.self) private var actions
    @Environment(\.openURL) private var openURL
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 11

    private var highContrast: Bool { contrast == .increased }

    var body: some View {
        let keys = layout.stars.map { library.song($0.id)?.effectiveKey }
        let hovered = isLive ? model.hovered : nil
        let lit = Set([ring, hovered].compactMap { $0 })
        let litIndices = Set(lit.compactMap { layout.index(of: $0) })
        let litLines = layout.lines.filter { litIndices.contains($0.from) || litIndices.contains($0.to) }
        let starScale = NetworkMetrics.starScale(zoom: zoom)
        NetworkLines(
            layout: layout, lines: layout.lines, transitions: model.transitions, keys: keys,
            opacity: highContrast ? 1 : Self.lineOpacity, highContrast: highContrast, size: content.size,
            zoom: zoom, origin: content.origin
        )
        // The ringed and hovered stars' lines, brighter (45% to 90%), fading as the ring moves.
        if !litLines.isEmpty, !highContrast {
            NetworkLines(
                layout: layout, lines: litLines, transitions: model.transitions, keys: keys,
                opacity: Self.litOverlayOpacity, highContrast: false, size: content.size, zoom: zoom, origin: content.origin
            )
            .id(lit.sorted().joined(separator: "|"))
            .transition(.opacity.animation(Motion.standard.animation(reduceMotion: reduceMotion)))
        }
        ForEach(layout.stars) { star in
            starView(star, key: keys[layout.index(of: star.id) ?? 0], scale: starScale, hovered: hovered)
        }
        ForEach(layout.stars) { star in
            labelView(star, side: .below, scale: starScale, hovered: hovered)
            labelView(star, side: .above, scale: starScale, hovered: hovered)
        }
    }

    /// Lines at rest, and the extra opacity over them that brings a lit line to 90%.
    private static let lineOpacity = 0.45
    private static let litOverlayOpacity = 1 - (1 - 0.9) / (1 - lineOpacity)

    private func point(_ star: NetworkLayout.Star) -> CGPoint {
        CGPoint(x: star.position.x * zoom + content.origin.x, y: star.position.y * zoom + content.origin.y)
    }

    @ViewBuilder
    private func starView(_ star: NetworkLayout.Star, key: MusicalKey?, scale: Double, hovered: String?) -> some View {
        if let song = library.song(star.id) {
            let playing = player.isPlaying(song.id)
            let p = point(star)
            NetworkStar(
                links: star.links, key: key, scale: scale, isRinged: ring == star.id, isHovered: hovered == star.id,
                isPlaying: playing, isPressed: isLive && model.pressed == star.id, highContrast: highContrast
            )
            .contentShape(Circle())
            .onTapGesture { onTap?(star.id) }
            #if os(macOS)
            .simultaneousGesture(TapGesture(count: 2).onEnded { onShowInTree?(star.id) })
            #endif
            .onHover { inside in
                guard isLive else { return }
                if inside {
                    model.hovered = star.id
                } else if model.hovered == star.id {
                    model.hovered = nil
                }
            }
            .contextMenu {
                menu(song)
            } preview: {
                NetworkStarPreview(song: song)
                    .environment(player)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: isLive ? NetworkText.starLabel(song, links: star.links, isPlaying: playing) : ""))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onShowInTree?(star.id) }
            .accessibilityAction(named: Text(playing ? .commandPausePreview : .commandPlayPreview)) { player.toggle(song) }
            .accessibilityAction(named: Text(.mapShowSong)) { app.showSong(song.id) }
            .accessibilityAction(named: Text(.commandAddNext)) { app.requestPicker(.next(from: song.id)) }
            .accessibilitySortPriority(-Double(model.readingRank[star.id] ?? Int.max / 2))
            .allowsHitTesting(isLive)
            .position(p)
        }
    }

    @ViewBuilder
    private func menu(_ song: Song) -> some View {
        Button {
            player.toggle(song)
        } label: {
            Label {
                Text(player.isPlaying(song.id) ? .commandPausePreview : .commandPlayPreview)
            } icon: {
                Image(systemName: player.isPlaying(song.id) ? "pause.fill" : "play.fill")
            }
        }
        .disabled(!song.hasPreview)
        Button {
            onShowInTree?(song.id)
        } label: {
            Label { Text(.networkCommandShowInTree) } icon: { Image(systemName: "point.3.connected.trianglepath.dotted") }
        }
        Button {
            app.showSong(song.id)
        } label: {
            Label { Text(.mapShowSong) } icon: { Image(systemName: "music.note") }
        }
        Button {
            app.requestPicker(.next(from: song.id))
        } label: {
            Label { Text(.commandAddNext) } icon: { Image(systemName: "plus") }
        }
        SongAddToSetMenu(songID: song.id, library: library, actions: actions)
        if let url = song.appleMusicURL {
            Button {
                openURL(url)
            } label: {
                Label { Text(.commandOpenInAppleMusic) } icon: { Image(systemName: "arrow.up.forward.app") }
            }
        }
    }

    /// The labels' size on screen: 11pt, growing with Dynamic Type to 15.
    static func labelFontSize(_ scaled: CGFloat) -> CGFloat {
        min(scaled, 15)
    }

    /// The title, 5pt under the core or over it as `NetworkLabels` placed it, a fixed 11pt on screen (to 15
    /// with Dynamic Type), one line in at most 120pt. It fades in and out as the placement changes (the model
    /// changes `labels` with `Motion.standard`), and is gone, not just hidden, once it has faded.
    @ViewBuilder
    private func labelView(_ star: NetworkLayout.Star, side: NetworkLabels.Side, scale: Double, hovered: String?) -> some View {
        if labels[star.id] == side, let song = library.song(star.id) {
            let ringed = ring == star.id, isHovered = hovered == star.id
            let core = NetworkMetrics.coreDiameter(links: star.links) * scale
            let p = point(star)
            let offset = core / 2 + NetworkLabels.gap + Self.labelBox / 2
            Text(verbatim: song.display.title)
                .font(.system(size: Self.labelFontSize(labelSize), weight: .medium))
                .foregroundStyle(ringed || isHovered || highContrast ? Color.primary : Color.ink2)
                .lineLimit(1)
                .truncationMode(.tail)
                .shadow(color: .nightNavy, radius: 2)
                .shadow(color: .nightNavy, radius: 2)
                .frame(width: NetworkLabels.maximumWidth, height: Self.labelBox, alignment: side == .below ? .top : .bottom)
                .position(x: p.x, y: side == .below ? p.y + offset : p.y - offset)
                .transition(.opacity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private static let labelBox: CGFloat = 24
}

/// One star (docs/design/m1-network.md, Stars): a core, key-coloured, sized by its links; a soft static
/// halo; and a ring when it's ringed (white), hovered (fainter) or playing (gold, with the `waveform`
/// badge). Unlinked songs are the core alone at 60%. Increase Contrast drops the halo for a 1pt rim. The
/// view is the star's hit area: 44pt on touch, whatever its drawn size.
struct NetworkStar: View {
    let links: Int
    let key: MusicalKey?
    /// The zoom, held between 0.85 and 1.3.
    let scale: Double
    let isRinged: Bool
    let isHovered: Bool
    let isPlaying: Bool
    let isPressed: Bool
    let highContrast: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var core: CGFloat { NetworkMetrics.coreDiameter(links: links) * scale }
    private var ringDiameter: CGFloat { core + 8 + 3 }

    #if os(macOS)
    private static let minimumTarget: CGFloat = 20
    #else
    private static let minimumTarget: CGFloat = 44
    #endif

    private enum RingState: Equatable {
        case none, hovered, ringed, playing
    }

    private var ringState: RingState {
        if isPlaying { return .playing }
        if isRinged { return .ringed }
        if isHovered { return .hovered }
        return .none
    }

    var body: some View {
        let core = core
        let halo = core * NetworkMetrics.haloFactor
        ZStack {
            if links > 0, !highContrast {
                Circle()
                    .fill(RadialGradient(colors: [haloColor, haloColor.opacity(0)], center: .center, startRadius: 0, endRadius: halo / 2))
                    .frame(width: halo, height: halo)
            }
            coreView
                .frame(width: core, height: core)
                .opacity(links == 0 ? 0.6 : 1)
            ringView
        }
        .frame(width: max(Self.minimumTarget, ringDiameter + 4), height: max(Self.minimumTarget, ringDiameter + 4))
        .scaleEffect(isPressed && !reduceMotion ? Motion.pressScale : 1)
        .animation(Motion.standard.animation(reduceMotion: reduceMotion), value: ringState)
    }

    @ViewBuilder
    private var coreView: some View {
        if let key {
            Circle()
                .fill(RadialGradient(
                    stops: [
                        .init(color: .white.opacity(0.85), location: 0),
                        .init(color: KeyPalette.color(key, scheme: .dark), location: 0.6),
                        .init(color: KeyPalette.base(key), location: 1),
                    ],
                    center: .center, startRadius: 0, endRadius: core / 2
                ))
                .overlay {
                    if highContrast { Circle().strokeBorder(KeyPalette.base(key), lineWidth: 1) }
                }
        } else {
            Circle()
                .fill(Color.ink2)
                .overlay {
                    if highContrast { Circle().strokeBorder(Color.white, lineWidth: 1) }
                }
        }
    }

    private var haloColor: Color {
        guard let key else { return .white.opacity(0.08) }
        return KeyPalette.base(key).opacity(0.16)
    }

    private var ringView: some View {
        let state = ringState
        let color: Color = switch state {
        case .playing: .starGold
        case .ringed: .white.opacity(0.85)
        case .hovered: .white.opacity(0.45)
        case .none: .clear
        }
        return Circle()
            .strokeBorder(color, lineWidth: 1.5)
            .frame(width: ringDiameter, height: ringDiameter)
            .overlay {
                if state == .playing {
                    // At the ring's top trailing, as on a tree card.
                    Image(systemName: "waveform")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Color.goldInk)
                        .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                        .frame(width: 14, height: 14)
                        .background(Color.starGold, in: Circle())
                        .offset(x: ringDiameter / 2 * 0.707, y: -ringDiameter / 2 * 0.707)
                        .transition(.opacity)
                }
            }
            .opacity(state == .none ? 0 : 1)
            .accessibilityHidden(true)
    }
}

/// The lines (docs/design/m1-network.md, Lines), in one `Canvas`: a quadratic curve rim to rim, 3pt off
/// each core, bending 12% of its length to its right (so a pair saved both ways bows apart), a gradient
/// from the from-song's key colour to the to-song's, 1 + 0.4 × rating wide in screen points, dashed for an
/// idea or heard, dotted for a mashup (no end dot), solid once tested or played, and a 2.5pt dot in the
/// arriving song's colour at the end. No arrowheads.
///
/// Animatable by the zoom and the content's origin, so during an animated zoom or Fit the lines move in
/// step with the stars.
struct NetworkLines: View, Animatable {
    let layout: NetworkLayout
    let lines: [NetworkLayout.Line]
    let transitions: [String: StarhopCore.Transition]
    /// Each star's key, by its index in the layout.
    let keys: [MusicalKey?]
    let opacity: Double
    let highContrast: Bool
    let size: CGSize
    var zoom: Double
    var origin: CGPoint

    nonisolated var animatableData: AnimatablePair<Double, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(zoom, AnimatablePair(origin.x, origin.y)) }
        set {
            zoom = newValue.first
            origin = CGPoint(x: newValue.second.first, y: newValue.second.second)
        }
    }

    var body: some View {
        Canvas(opaque: false, rendersAsynchronously: false) { context, _ in
            for line in lines {
                draw(line, in: &context)
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ line: NetworkLayout.Line, in context: inout GraphicsContext) {
        // The curve `NetworkLabels` keeps labels off, moved onto the canvas.
        guard let curve = layout.curve(line, zoom: zoom) else { return }
        let transition = transitions[line.id] ?? line.transition
        let start = CGPoint(x: curve.start.x + origin.x, y: curve.start.y + origin.y)
        let end = CGPoint(x: curve.end.x + origin.x, y: curve.end.y + origin.y)
        let control = CGPoint(x: curve.control.x + origin.x, y: curve.control.y + origin.y)
        var path = Path()
        path.move(to: start)
        path.addQuadCurve(to: end, control: control)

        let isMashup = transition.kind == .mashup
        let dash: [CGFloat] = if isMashup {
            [0.01, 5]
        } else {
            switch transition.status {
            case .idea, .heard: [5, 5]
            case .tested, .played: []
            }
        }
        let width = max(highContrast ? 1.5 : 0, 1 + 0.4 * CGFloat(transition.rating.value))
        let fromColor = color(keys[line.from])
        let toColor = color(keys[line.to])
        context.stroke(
            path,
            with: .linearGradient(Gradient(colors: [fromColor, toColor]), startPoint: start, endPoint: end),
            style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash)
        )
        guard !isMashup else { return }
        let dot: CGFloat = 2.5
        context.fill(Path(ellipseIn: CGRect(x: end.x - dot, y: end.y - dot, width: dot * 2, height: dot * 2)), with: .color(toColor))
    }

    private func color(_ key: MusicalKey?) -> Color {
        guard let key else { return Color.ink2.opacity(opacity) }
        return KeyPalette.base(key).opacity(opacity)
    }
}

/// An old chart, frozen where it was on screen, fading out over the new one (`NetworkModel.swap`). It
/// never takes a touch and VoiceOver never meets it.
private struct NetworkGhostView: View {
    let model: NetworkModel
    let ghost: NetworkGhost

    @State private var isFading = false

    var body: some View {
        Color.clear
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    NetworkChart(
                        model: model, layout: ghost.layout, zoom: ghost.zoom, content: ghost.content, ring: nil,
                        labels: ghost.labels, isLive: false
                    )
                }
                .frame(width: ghost.content.size.width, height: ghost.content.size.height, alignment: .topLeading)
                .offset(x: -ghost.offset.x, y: -ghost.offset.y)
            }
            .clipped()
            .opacity(isFading ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task {
                withAnimation(.easeIn(duration: Motion.systemReduceMotion ? 0.2 : 0.15)) { isFading = true }
            }
    }
}

/// A star's long-press preview: the art (64, with its play glyph), the title, the artists, and the key and
/// tempo.
private struct NetworkStarPreview: View {
    let song: Song

    var body: some View {
        HStack(spacing: 14) {
            PreviewButton(song: song, style: .artwork, artSize: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: song.display.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(verbatim: song.display.artists)
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    KeyBadge(song.effectiveKey, size: .regular)
                    BPMText(song.effectiveBPM)
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
        .background(Color.surface2)
        .environment(\.colorScheme, .dark)
    }
}

/// The words the Network says, mostly to VoiceOver. Every piece comes from the string catalog.
@MainActor
enum NetworkText {
    /// "23 songs, 14 transitions".
    static func counts(_ layout: NetworkLayout) -> String {
        counts(songs: layout.stars.count, transitions: layout.lines.count)
    }

    static func counts(songs: Int, transitions: Int) -> String {
        String(localized: .networkSubtitle(
            String(localized: .libraryCount(songs)), String(localized: .networkCountTransitions(transitions))
        ))
    }

    /// "Wasted, Tiësto, Matthew Koma. 10B, D major. 112 BPM. 2 transitions."
    static func starLabel(_ song: Song, links: Int, isPlaying: Bool) -> String {
        var parts = [
            song.display.title + ", " + song.display.artists,
            KeyName.accessibilityLabel(song.effectiveKey),
            BPMText.accessibilityLabel(song.effectiveBPM),
            String(localized: .networkCountTransitions(links)),
        ]
        if isPlaying { parts.append(String(localized: .mapPlaying)) }
        return parts.filter { !$0.isEmpty }.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    }
}

/// The Network's own mask (docs/design/m1-network.md, the sky): stars, lines and labels fade to nothing
/// over `width` at the sides of the visible area and the canvas's bottom, never sliced. `leading` and
/// `trailing` are how far in from the canvas's edges the visible area starts and ends (the floating sidebar
/// on iPad), the same rect the camera frames in; nothing shows under a panel. Kept apart from the tree's
/// `EdgeFade`, which fades only the edges a tree crosses: the sky runs on past every edge.
struct NetworkEdgeFade: View {
    let leading: CGFloat
    let trailing: CGFloat
    /// 24 on iPhone, 40 on iPad and the Mac (`MapDevice.edgeFade`).
    let width: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Color.clear
                .frame(width: leading)
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: width)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: width)
            Color.clear
                .frame(width: trailing)
        }
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: width)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
