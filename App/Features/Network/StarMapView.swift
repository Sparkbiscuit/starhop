import StarhopCore
import SwiftUI

/// The Star Map in the Map (docs/design/star-map.md): the sky once the chart is laid out, or the empty state
/// when Linked Songs has nothing to show.
///
/// What the shell gives it:
/// - `show`: Linked Songs or All Songs.
/// - `arrangement`: Constellations or the Wheel. Without one, the model keeps its own (the Wheel at first),
///   and the View menu and the debug flag still switch it.
/// - `route`: song IDs in order (Find a Path). Its stars light, the rest dim, the path draws on and the
///   camera frames it.
/// - `onShowInTree`: One Song on the song, with its ID (a double tap on a star, Return, the star's menu).
/// - `onPathTo`: with a star selected, a long press on a second star asks for a path (from, to).
///
/// The selection is the model's: read `NetworkModel.selection`, set it with `select(_:)`.
struct NetworkLayer: View {
    let model: NetworkModel
    @Binding var show: NetworkShow
    var arrangement: Binding<NetworkArrangement>?
    var route: [String]?
    let onShowInTree: (String) -> Void
    var onPathTo: ((String, String) -> Void)?

    init(
        model: NetworkModel, show: Binding<NetworkShow>, arrangement: Binding<NetworkArrangement>? = nil,
        route: [String]? = nil, onShowInTree: @escaping (String) -> Void, onPathTo: ((String, String) -> Void)? = nil
    ) {
        self.model = model
        _show = show
        self.arrangement = arrangement
        self.route = route
        self.onShowInTree = onShowInTree
        self.onPathTo = onPathTo
    }

    private var arrangementBinding: Binding<NetworkArrangement> {
        arrangement ?? Binding(get: { model.arrangement }, set: { model.setArrangement($0) })
    }

    var body: some View {
        ZStack {
            if model.isPlaced, let layout = model.layout {
                if layout.isEmpty {
                    NetworkEmptyState(show: $show)
                        .transition(.opacity)
                } else {
                    StarMapCanvas(model: model, onShowInTree: onShowInTree)
                }
            }
        }
        .animation(Motion.standard, value: model.layout?.isEmpty)
        .onChange(of: arrangement?.wrappedValue, initial: true) { _, value in
            if let value { model.setArrangement(value, animated: model.isPlaced) }
        }
        .onChange(of: route, initial: true) { _, route in
            model.setRoute(route)
        }
        .onAppear {
            model.onShowInTree = onShowInTree
            model.onPathTo = onPathTo
            #if DEBUG
            applyDebug()
            #endif
        }
        .focusedSceneValue(\.starMapTidyUp, model.hasPins ? StarMapAction { model.tidyUp() } : nil)
    }

    #if DEBUG
    @MainActor private static var didApplyDebug = false

    /// Debug flags for the shots (DebugLaunch lists them): `-StarhopNetworkArrangement wheel|constellations`,
    /// `-StarhopNetworkSelect <title text>`, `-StarhopNetworkRoute "<title>|<title>|..."`,
    /// `-StarhopNetworkMorph YES` (2s after placing, switch arrangement once), `-StarhopNetworkDrag <title
    /// text>` (2s in, drag that star 120pt right and 70 down over a second, hold 2.5s, drop).
    private func applyDebug() {
        guard !Self.didApplyDebug else { return }
        Self.didApplyDebug = true
        if let value = DebugFlags.string("StarhopNetworkArrangement"),
           let debugArrangement = NetworkArrangement(rawValue: value.lowercased()) {
            arrangementBinding.wrappedValue = debugArrangement
        }
        let binding = arrangementBinding
        Task { @MainActor in
            for _ in 0..<100 where !model.isPlaced {
                try? await Task.sleep(for: .milliseconds(100))
            }
            try? await Task.sleep(for: .milliseconds(400))
            // The route first, then the selection: a route clears it (the store shot of a route has the end's
            // nameplate up).
            if let text = DebugFlags.string("StarhopNetworkRoute") {
                model.setRoute(text.split(separator: "|").compactMap { model.songID(matching: String($0)) })
                if DebugFlags.string("StarhopNetworkSelect") != nil { try? await Task.sleep(for: .seconds(2.5)) }
            }
            if let title = DebugFlags.string("StarhopNetworkSelect"), let id = model.songID(matching: title) {
                model.select(id)
            }
            if DebugFlags.bool("StarhopNetworkMorph") {
                try? await Task.sleep(for: .seconds(2))
                binding.wrappedValue = binding.wrappedValue.other
            }
            if let title = DebugFlags.string("StarhopNetworkDrag"), let id = model.songID(matching: title) {
                try? await Task.sleep(for: .seconds(1.6))
                await model.debugDrag(id)
            }
        }
    }
    #endif
}

/// Songs but no transitions, under Linked Songs: "No transitions yet", and a button that shows every song.
private struct NetworkEmptyState: View {
    @Binding var show: NetworkShow

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(.networkEmptyTitle)
            } icon: {
                // The hop, unlit: nothing charted here yet (desk 2026-11-17-whole-app, item 9).
                StarhopMark(animated: false, size: 56, lit: false)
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

/// The Star Map's sky (docs/design/star-map.md): the field, the vignette, the chart in one `Canvas`, a
/// surface that takes every touch, pointer and click (the model hit-tests the stars), the nameplate of the
/// selected star, and clear elements for VoiceOver where the stars are.
///
/// Touch: a tap selects, a double tap shows the song in One Song, the nameplate's › opens its page (pushed
/// on iPhone, the inspector on iPad and the Mac; docs/design/navigation.md, The rules), a drag on a star moves
/// it (Constellations: it stays, pinned; the Wheel: it springs home), a drag on the sky pans, a pinch zooms,
/// a long press selects (or, with another star selected, asks for a path there). The Mac: the same with
/// the pointer, hover lighting a star's lines, the scroll wheel panning (⌘ zooms), right click for the
/// menu, Return, Space, Escape and the arrow keys.
struct StarMapCanvas: View {
    @Bindable var model: NetworkModel
    let onShowInTree: (String) -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.displayScale) private var displayScale
    @Environment(\.starMapShowcase) private var showcase
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 11
    @FocusState private var keyboardFocused: Bool
    @GestureState private var isTouching = false

    private var highContrast: Bool { contrast == .increased }

    private var playingID: String? {
        player.song.flatMap { player.isPlaying($0.id) ? $0.id : nil }
    }

    // The layers that change every frame are views of their own holding only the model, so a frame
    // redraws the chart (and the nameplate while it shows), not the whole sky.
    var body: some View {
        let size = model.viewport.size
        ZStack(alignment: .topLeading) {
            StarMapSky(model: model)
            if !highContrast {
                vignette(size)
            }
            StarMapChart(model: model)
            StarAccessibilityLayer(model: model)
            surface
            StarNameplateLayer(model: model)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(.networkSpoken(NetworkText.counts(
            songs: model.looks.count - model.visitorIndices.count, transitions: model.lines.count
        ))))
        .focusable(!showcase)
        .focused($keyboardFocused)
        .focusEffectDisabled()
        .onKeyPress(.upArrow) { arrow(.up) }
        .onKeyPress(.downArrow) { arrow(.down) }
        .onKeyPress(.leftArrow) { arrow(.left) }
        .onKeyPress(.rightArrow) { arrow(.right) }
        .onKeyPress(.return) {
            guard let id = model.selection else { return .ignored }
            onShowInTree(id)
            return .handled
        }
        .onKeyPress(.space) {
            guard let id = model.selection, let song = library.song(id), player.canPlay(song) else { return .ignored }
            player.toggle(song)
            return .handled
        }
        .onKeyPress(.escape) {
            guard model.selection != nil else { return .ignored }
            model.select(nil)
            return .handled
        }
        // The inspector and the Song menu follow the selection through `AppModel.mapSongID`. Selecting a star
        // leaves One Song's focus and its history alone: arrowing across the sky had filled Back and Recent
        // and laid out the hidden tree on every press. One Song takes the star as it opens (`showInTree`).
        .onChange(of: model.selection, initial: true) { _, id in
            app.mapRingSongID = id
        }
        .onChange(of: playingID, initial: true) { _, id in
            model.setPlaying(id)
        }
        .onChange(of: min(labelSize, 15), initial: true) { _, size in
            model.setLabelFontSize(size)
        }
        .onChange(of: highContrast, initial: true) { _, value in
            model.highContrast = value
        }
        .onChange(of: reduceMotion, initial: true) { _, value in
            model.reduceMotion = value
        }
        .onChange(of: reduceTransparency, initial: true) { _, value in
            model.reduceTransparency = value
        }
        .onChange(of: displayScale, initial: true) { _, value in
            model.displayScale = Double(value)
        }
        .onChange(of: isTouching) { _, touching in
            if !touching { model.touchCancelled() }
        }
        .onAppear {
            model.appeared()
            #if os(macOS)
            if !showcase { keyboardFocused = true }
            #endif
        }
        .onDisappear {
            model.disappeared()
            if app.mapRingSongID == model.selection { app.mapRingSongID = nil }
        }
    }

    /// A radial darkening to the corners, static, over the field and under the chart.
    private func vignette(_ size: CGSize) -> some View {
        let half = hypot(size.width, size.height) / 2
        return RadialGradient(
            stops: [
                .init(color: .clear, location: 0.55),
                .init(color: Color.nightNavy.opacity(0.35), location: 1),
            ],
            center: .center, startRadius: 0, endRadius: max(half, 1)
        )
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Every touch, click and pointer move lands here; the model works out which star, if any.
    private var surface: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .updating($isTouching) { _, state, _ in state = true }
                    .onChanged { value in
                        model.touchChanged(location: value.location, start: value.startLocation)
                    }
                    .onEnded { value in
                        model.touchEnded(location: value.location)
                    }
            )
            .simultaneousGesture(
                MagnifyGesture(minimumScaleDelta: 0)
                    .onChanged { value in
                        model.pinchChanged(magnification: value.magnification, anchor: value.startLocation)
                    }
                    .onEnded { _ in
                        model.pinchEnded()
                    }
            )
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case let .active(point): model.hover(at: point)
                case .ended: model.hover(at: nil)
                }
            }
            #if os(macOS)
            .contextMenu {
                if let id = model.hovered, let song = library.song(id) {
                    StarMenu(song: song, onShowInTree: onShowInTree)
                }
            }
            .pointerStyle(model.dragged != nil ? .grabActive : (model.hovered != nil ? .grabIdle : nil))
            .background {
                StarMapScrollCatcher { delta, point, zooms in
                    model.scrolled(by: delta, at: point, zooms: zooms)
                }
            }
            #else
            .overlay {
                StarMapScrollCatcher { delta, point, zooms in
                    model.scrolled(by: delta, at: point, zooms: zooms)
                } onEnd: {}
            }
            #endif
            .accessibilityHidden(true)
    }

    private func arrow(_ direction: NetworkNavigation.Direction) -> KeyPress.Result {
        model.moveSelection(direction)
        return .handled
    }
}

/// The tree's star field at half strength, panning and zooming with the chart.
struct StarMapSky: View {
    let model: NetworkModel

    /// The tree's sky seed: the same stars.
    private static let starSeed: UInt64 = 0x5354_4152_484F_5021

    var body: some View {
        StarField(
            seed: Self.starSeed, size: model.viewport.size, origin: model.origin, world: .zero, zoom: CGFloat(model.zoom)
        )
        .opacity(0.5)
    }
}

/// The chart: one `Canvas`, drawn from this frame's `StarMapScene`, with its text as resolved symbols (the
/// labels, the dial's codes, the hub and the playing badge).
struct StarMapChart: View {
    let model: NetworkModel

    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 11

    private var highContrast: Bool { contrast == .increased }

    var body: some View {
        let scene = model.scene(size: model.viewport.size)
        Canvas(opaque: false, rendersAsynchronously: false) { context, _ in
            StarMapRenderer.draw(scene, in: &context)
        } symbols: {
            // Canvas symbols need IDs unique across all of them: the labels and the codes once both used
            // plain Ints, and Canvas trapped ("child view IDs must be unique") on every launch into the sky.
            ForEach(scene.labels, id: \.symbolID) { label in
                labelText(label)
                    .tag(StarMapSymbol.label(label.index))
            }
            if scene.wheelRadius != nil {
                ForEach(Array(CamelotKey.all.enumerated()), id: \.element) { k, key in
                    codeText(key)
                        .tag(StarMapSymbol.code(k))
                }
                if let song = model.hubSong, let key = song.key {
                    Text(verbatim: KeyName.code(key))
                        .font(.system(size: 28, weight: .semibold, design: .monospaced))
                        .foregroundStyle(KeyPalette.color(key, scheme: .dark).opacity(0.9))
                        .tag(StarMapSymbol.hubCode)
                    BPMText(song.bpm, style: .compactWhole)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Color.ink2)
                        .tag(StarMapSymbol.hubTempo)
                }
                if scene.noKeyCaption != nil {
                    Text(.starMapNoKeyYet)
                        .font(.system(size: model.captionFontSize))
                        .foregroundStyle(Color.ink2)
                        .lineLimit(1)
                        .fixedSize()
                        .shadow(color: .nightNavy, radius: 2)
                        .tag(StarMapSymbol.noKeyCaption)
                }
            }
            if scene.playing != nil {
                Image(systemName: "waveform")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Color.goldInk)
                    .frame(width: 14, height: 14)
                    .background(Color.starGold, in: Circle())
                    .tag(StarMapSymbol.badge)
            }
        }
        .frame(width: scene.size.width, height: scene.size.height)
        .drawingGroup()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func labelText(_ label: StarMapScene.Label) -> some View {
        let id = label.index < model.looks.count ? model.looks[label.index].id : ""
        let emphasized = highContrast || id == model.selection || id == model.hovered || id == model.dragged
        let alignment: Alignment = switch label.spot.alignment {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
        // The sky banner draws a picture far larger than any window, where Text's pixel snapping at a fractional scale
        // runs a label a few points past its measured width and the tail truncates it ("Velvet Sta..."). It draws every
        // title in full (docs/marketing/store/visual-system.md, The sky banner); the map itself is unchanged.
        #if DEBUG
        let fullTitles = SkyBanner.isRequested
        #else
        let fullTitles = false
        #endif
        return Text(verbatim: model.titles[id] ?? "")
            .font(.system(size: min(labelSize, 15), weight: .medium))
            .foregroundStyle(emphasized ? Color.primary : Color.ink2)
            .lineLimit(1)
            .truncationMode(.tail)
            .fixedSize(horizontal: fullTitles, vertical: false)
            .frame(width: label.spot.size.width, height: label.spot.size.height, alignment: alignment)
            .shadow(color: .nightNavy, radius: 2)
            .shadow(color: .nightNavy, radius: 2)
    }

    private func codeText(_ key: CamelotKey) -> some View {
        let musical = Camelot.fromCamelot(key)
        let isOuter = key.letter == .b
        // Quiet: the nebulae carry the colour (docs/design/desk/2026-11-17-nebula.md).
        let opacity = highContrast ? 1 : (isOuter ? 0.6 : 0.4)
        return Text(verbatim: key.code)
            .font(.system(size: isOuter ? 11 : 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(KeyPalette.color(musical, scheme: .dark).opacity(opacity))
    }
}

/// The stars for VoiceOver, Voice Control and Switch Control: clear 44pt elements where the stars were
/// when the map last came to rest, in reading order, under the touch surface.
private struct StarAccessibilityLayer: View {
    let model: NetworkModel

    @Environment(PreviewPlayer.self) private var player

    var body: some View {
        // Read once here and passed down as values, so a new selection or a song starting redraws the two
        // stars it changes, not all 2,000 (each read the selection and made its words again).
        let selection = model.selection
        let playing = player.song.flatMap { player.isPlaying($0.id) ? $0.id : nil }
        // A new key or title makes the words again (`accessibilityLabel(of:)`).
        let _ = model.looksRevision
        ZStack(alignment: .topLeading) {
            ForEach(model.accessibleStars) { star in
                StarAccessibilityElement(
                    star: star, label: model.accessibilityLabel(of: star.id), isSelected: star.id == selection,
                    isPlaying: star.id == playing, model: model
                )
            }
            // The Wheel's drawn codes and hub, read after the stars.
            ForEach(model.accessibleTexts) { text in
                Color.clear
                    .frame(width: text.frame.width, height: text.frame.height)
                    .position(x: text.frame.midX, y: text.frame.midY)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: text.label))
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilitySortPriority(-100_000)
            }
        }
        .frame(width: model.viewport.size.width, height: model.viewport.size.height, alignment: .topLeading)
    }
}

/// The selected star's nameplate, following the star as the camera moves; hidden during a drag, a pinch
/// and the morph. In a showcase sky (onboarding), the selected and featured stars' nameplates, each beside
/// its star.
struct StarNameplateLayer: View {
    let model: NetworkModel

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.starMapShowcase) private var showcase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var nameplateSize = CGSize(width: 240, height: 64)
    @State private var featuredSizes: [String: CGSize] = [:]
    /// The last placement, kept while nothing it depends on has moved: a selected star's ring pulses, so this
    /// body runs every frame, and the search for clear room is too much to repeat at that rate.
    @State private var placement = Placement()

    private final class Placement {
        var key = ""
        var spots: [Spot] = []
    }

    var body: some View {
        if !showcase, let id = model.selection, !model.isBusy, let point = model.screenPoint(of: id), let info = model.songs[id] {
            let dock = bannerDock(star: point) ?? dock(star: point)
            StarNameplate(
                info: info, song: library.song(id), maximumWidth: dock.maximumWidth,
                playedKey: model.hopPlayedKey(into: id), showcase: showcase,
                onShowSong: { app.showSong(id) },
                onPathFromHere: { app.findPath(from: id) },
                onShowInTree: { model.onShowInTree?(id) }
            )
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGSize.self) { proxy in
                    proxy.size
                } action: { size in
                    nameplateSize = size
                    // The Wheel's Fit leaves room for it above a tall "No key yet" cluster.
                    if size.height > model.nameplateHeight { model.nameplateHeight = size.height }
                }
                .position(dock.point)
                .transition(.opacity.combined(with: .scale(scale: 0.96)).animation(Motion.standard.animation(reduceMotion: reduceMotion)))
                .id(id)
        }
        // At accessibility sizes a showcase sky (a picture VoiceOver reads as one line) shows its stars alone:
        // its nameplates would outgrow it and cover the words beside it.
        if showcase, !model.isBusy, !typeSize.isAccessibilitySize {
            ForEach(featuredSpots()) { spot in
                if let info = model.songs[spot.id] {
                    StarNameplate(
                        info: info, song: library.song(spot.id), maximumWidth: Self.featuredWidth, showcase: true, compact: isCompactSky,
                        onShowSong: {}, onPathFromHere: {}, onShowInTree: {}
                    )
                        .fixedSize()
                        .onGeometryChange(for: CGSize.self) { proxy in
                            proxy.size
                        } action: { size in
                            featuredSizes[spot.id] = size
                        }
                        .position(spot.point)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)).animation(Motion.standard.animation(reduceMotion: reduceMotion)))
                }
            }
        }
    }

    /// A narrow sky (a phone's): its showcase nameplates drop the artists line.
    private var isCompactSky: Bool { model.viewport.size.width < 500 }

    /// A featured nameplate's widest.
    private static let featuredWidth: CGFloat = 188

    private struct Spot: Identifiable {
        let id: String
        let point: CGPoint
    }

    /// Where each showcase nameplate goes, the selected star's then the featured ones': out from the middle of
    /// the sky past its star, 14pt clear of it, kept inside the visible area and clear of the ones placed
    /// before it.
    private func featuredSpots() -> [Spot] {
        _ = model.frame
        let key = placementKey()
        if placement.key == key { return placement.spots }
        let spots = computeSpots()
        placement.key = key
        placement.spots = spots
        return spots
    }

    /// Everything the placement reads, as one string: the camera, the sky, the stars named, the sizes of the
    /// plates and where the labels sit.
    private func placementKey() -> String {
        var key = "\(Int(model.origin.x)),\(Int(model.origin.y)),\(Int(model.zoom * 100)),\(model.viewport.size),\(model.viewport.insets.top),\(model.viewport.insets.bottom)"
        key += "|\(model.selection ?? "-")|\(model.featured)|\(model.showcaseReserve.top),\(model.showcaseReserve.bottom)|\(isCompactSky)"
        key += "|" + model.featured.compactMap { featuredSizes[$0].map { "\(Int($0.width))x\(Int($0.height))" } }.joined(separator: ",")
        if let selected = model.selection, let size = featuredSizes[selected] { key += "|s\(Int(size.width))x\(Int(size.height))" }
        for id in (model.selection.map { [$0] } ?? []) + model.featured {
            if let p = model.screenPoint(of: id) { key += "|\(Int(p.x / 2)),\(Int(p.y / 2))" }
        }
        var labels = 0.0
        for (i, spot) in model.labelSpots { labels += Double(i + 1) * (spot.offset.x + spot.offset.y + spot.size.width) }
        return key + "|\(model.labelSpots.count)|\(Int(labels))"
    }

    private func computeSpots() -> [Spot] {
        let visible = model.clearRect.insetBy(dx: 8, dy: 8)
        // The whole sky less the bars, the reserve included: where a nameplate may go that covers no label.
        let reserve = model.showcaseReserve
        var roomy = model.clearRect
        roomy.origin.y -= reserve.top
        roomy.size.height += reserve.top + reserve.bottom
        roomy = roomy.insetBy(dx: 8, dy: 8)
        let middle = model.origin
        var placed: [CGRect] = []
        var spots: [Spot] = []
        let ids = (model.selection.map { [$0] } ?? []) + model.featured.filter { $0 != model.selection }
        for id in ids {
            guard let star = model.screenPoint(of: id) else { continue }
            let size = featuredSizes[id] ?? CGSize(width: 150, height: 66)
            let hw = size.width / 2, hh = size.height / 2
            var dx = star.x - middle.x, dy = star.y - middle.y
            let length = hypot(dx, dy)
            if length < 1 { dx = 0; dy = -1 } else { dx /= length; dy /= length }
            let toEdge = min(abs(dx) > 0.01 ? hw / abs(dx) : .infinity, abs(dy) > 0.01 ? hh / abs(dy) : .infinity)
            var x = star.x + dx * (toEdge + 14), y = star.y + dy * (toEdge + 14)
            x = min(max(x, visible.minX + hw), max(visible.minX + hw, visible.maxX - hw))
            y = min(max(y, visible.minY + hh), max(visible.minY + hh, visible.maxY - hh))
            var rect = CGRect(x: x - hw, y: y - hh, width: size.width, height: size.height)
            if let clear = clearSpot(for: size, star: star, middle: middle, within: roomy, avoiding: placed) {
                placed.append(clear)
                spots.append(Spot(id: id, point: CGPoint(x: clear.midX, y: clear.midY)))
                continue
            }
            for other in placed where rect.insetBy(dx: -4, dy: -4).intersects(other) {
                let up = other.minY - 6 - rect.maxY, down = other.maxY + 6 - rect.minY
                rect = rect.offsetBy(dx: 0, dy: abs(up) < abs(down) && rect.minY + up >= visible.minY ? up : down)
            }
            placed.append(rect)
            spots.append(Spot(id: id, point: CGPoint(x: rect.midX, y: rect.midY)))
        }
        return spots
    }

    /// The nearest place to a star where a showcase nameplate covers no star and no label (nor an earlier
    /// nameplate), preferring the star's outer side, away from the middle of the sky. Nil when there's none.
    private func clearSpot(for size: CGSize, star: CGPoint, middle: CGPoint, within visible: CGRect, avoiding placed: [CGRect]) -> CGRect? {
        var avoid = placed.map { $0.insetBy(dx: -6, dy: -6) }
        for (i, look) in model.looks.enumerated() {
            guard let p = model.screenPoint(of: look.id) else { continue }
            avoid.append(CGRect(x: p.x - 12, y: p.y - 12, width: 24, height: 24))
            if let spot = model.labelSpots[i] {
                avoid.append(
                    CGRect(x: p.x + spot.offset.x, y: p.y + spot.offset.y, width: spot.size.width, height: spot.size.height)
                        .insetBy(dx: -14, dy: -18)
                )
            }
        }
        // The Wheel's key codes round the rim (12B at the top, one every 30 degrees clockwise).
        if let extent = model.dialExtentOnScreen {
            let c = model.origin
            for k in 0..<12 {
                let angle = Double(k) * .pi / 6
                let r = extent - 10
                avoid.append(CGRect(x: c.x + sin(angle) * r - 24, y: c.y - cos(angle) * r - 13, width: 48, height: 26))
                // The inner A codes, where the Wheel shows them (a phone's only from zoom 1.2).
                if model.showsInnerCodes, let rim = model.rimOnScreen {
                    let inner = rim * NetworkModel.innerCodeRadius / WheelLayout.rimRadius
                    avoid.append(CGRect(x: c.x + sin(angle) * inner - 22, y: c.y - cos(angle) * inner - 12, width: 44, height: 24))
                }
            }
        }
        let starRadius = hypot(star.x - middle.x, star.y - middle.y)
        // A coarser grid in a big sky: this runs on every frame the sky is still.
        let step = visible.width * visible.height > 150_000 ? 12.0 : 6.0
        var best: (rect: CGRect, cost: Double)?
        var y = visible.minY
        while y + size.height <= visible.maxY {
            var x = visible.minX
            while x + size.width <= visible.maxX {
                let rect = CGRect(x: x, y: y, width: size.width, height: size.height)
                if !avoid.contains(where: { $0.intersects(rect) }) {
                    let dx = max(rect.minX - star.x, 0, star.x - rect.maxX)
                    let dy = max(rect.minY - star.y, 0, star.y - rect.maxY)
                    var cost = hypot(dx, dy * 1.5)
                    // The inner side of the star (towards the middle) costs extra.
                    if hypot(rect.midX - middle.x, rect.midY - middle.y) < starRadius { cost += 80 }
                    if best == nil || cost < best!.cost { best = (rect, cost) }
                }
                x += step
            }
            y += step
        }
        return best?.rect
    }

    private struct Dock {
        let point: CGPoint
        let maximumWidth: CGFloat
    }

    /// The sky banner's card (Debug builds only): beside its star, clear of every label and star, inside the banner's
    /// quiet zones (the store's name and icon take the left quarter and the bottom 30%), where the app's own dock
    /// would have put it over the chart's last labels (docs/marketing/store/visual-system.md, The sky banner).
    private func bannerDock(star: CGPoint) -> Dock? {
        #if DEBUG
        guard SkyBanner.isRequested else { return nil }
        let view = model.viewport.size
        let insets = model.viewport.insets
        // The card as the nameplate draws it at the default type size: 272pt wide (`-StarhopSkyBannerCardWidth` narrows it,
        // for a small picture), about 126pt tall.
        let w = min(272.0, DebugFlags.double("StarhopSkyBannerCardWidth") ?? 272), h = 126.0
        let top = max(insets.top, 8)
        let zone = CGRect(
            x: insets.leading, y: top,
            width: view.width * 0.97 - insets.leading, height: view.height - insets.bottom - top
        )
        var avoid: [CGRect] = []
        for (i, look) in model.looks.enumerated() {
            guard let p = model.screenPoint(of: look.id) else { continue }
            avoid.append(CGRect(x: p.x - 14, y: p.y - 14, width: 28, height: 28))
            if let spot = model.labelSpots[i] {
                avoid.append(
                    CGRect(x: p.x + spot.offset.x, y: p.y + spot.offset.y, width: spot.size.width, height: spot.size.height)
                        .insetBy(dx: -8, dy: -6)
                )
            }
        }
        var best: (rect: CGRect, distance: Double)?
        var y = zone.minY
        while y + h <= zone.maxY {
            var x = zone.minX
            while x + w <= zone.maxX {
                let rect = CGRect(x: x, y: y, width: w, height: h)
                if !avoid.contains(where: { $0.intersects(rect) }) {
                    // Distance from the star to the card's nearest edge, the vertical counted half again, so it sits
                    // beside the star rather than above or below.
                    let dx = max(rect.minX - star.x, 0, star.x - rect.maxX)
                    let dy = max(rect.minY - star.y, 0, star.y - rect.maxY)
                    let distance = hypot(dx, dy * 1.5)
                    if best == nil || distance < best!.distance { best = (rect, distance) }
                }
                x += 4
            }
            y += 4
        }
        guard let rect = best?.rect else { return nil }
        return Dock(point: CGPoint(x: rect.midX, y: rect.midY), maximumWidth: w)
        #else
        return nil
        #endif
    }

    /// Where the card goes (docs/design/desk/2026-11-17-nebula.md, blocker 1; nebula-build, Mac):
    /// - The Wheel in a window wider than tall: in the wider side margin, level with the star, at least 24pt
    ///   from the rim (clear of the codes), as wide as the margin allows (200pt at least).
    /// - The Wheel otherwise: just above its top codes or just below its bottom ones, on the side away from the
    ///   star, centred on the dial; failing that, beside it, away from the star.
    /// - Constellations (and a Wheel zoomed past its room): docked at the top or bottom edge, away from the
    ///   star, in line with it.
    /// Always inside the visible area and clear of the arrangement control and the route chip.
    private func dock(star: CGPoint) -> Dock {
        _ = model.frame
        let clear = model.clearRect
        let visible = clear.insetBy(dx: 12, dy: 8)
        let standard = max(200, clear.width - 24)
        let w = nameplateSize.width, h = nameplateSize.height
        func clampX(_ x: Double, _ w: Double) -> Double { min(max(x, visible.minX + w / 2), max(visible.minX + w / 2, visible.maxX - w / 2)) }
        func clampY(_ y: Double) -> Double { min(max(y, visible.minY + h / 2), max(visible.minY + h / 2, visible.maxY - h / 2)) }
        if let extent = model.dialExtentOnScreen, let rim = model.rimOnScreen {
            let c = model.origin
            let clearance = max(rim + 24, extent + 6)
            if clear.width > clear.height {
                let leftRoom = (c.x - clearance) - visible.minX, rightRoom = visible.maxX - (c.x + clearance)
                let onLeft = leftRoom >= rightRoom
                let room = onLeft ? leftRoom : rightRoom
                if room >= 200 {
                    let width = min(w, room)
                    let x = onLeft ? c.x - clearance - width / 2 : c.x + clearance + width / 2
                    return Dock(point: CGPoint(x: x, y: clampY(star.y)), maximumWidth: room)
                }
            }
            let gap = 10.0
            // Below the codes, or below the "No key yet" cluster when it hangs under them.
            let top = c.y - extent, bottom = c.y + (model.dialBottomOnScreen ?? extent)
            let vertical: [Bool] = star.y < c.y ? [false, true] : [true, false]
            for above in vertical {
                let room = above ? top - visible.minY : visible.maxY - bottom
                if room >= h + gap {
                    return Dock(point: CGPoint(x: clampX(c.x, w), y: above ? top - gap - h / 2 : bottom + gap + h / 2), maximumWidth: standard)
                }
            }
            let sides: [Bool] = star.x < c.x ? [false, true] : [true, false]
            for onLeft in sides {
                let room = onLeft ? (c.x - clearance) - visible.minX : visible.maxX - (c.x + clearance)
                if room >= 200 {
                    let width = min(w, room)
                    let x = onLeft ? c.x - clearance - width / 2 : c.x + clearance + width / 2
                    return Dock(point: CGPoint(x: x, y: clampY(star.y)), maximumWidth: room)
                }
            }
            // Nowhere clear: the top or bottom edge, whichever covers less of the dial, never the star itself.
            // (Away from the star alone had put a tall nameplate over the Wheel's bottom codes with room
            // above it.)
            let edges = [visible.minY + h / 2, visible.maxY - h / 2].filter { y in
                star.y < y - h / 2 - 4 || star.y > y + h / 2 + 4
            }
            func covered(_ y: Double) -> Double { max(0, min(y + h / 2, bottom) - max(y - h / 2, top)) }
            if let y = edges.min(by: { covered($0) < covered($1) }) {
                return Dock(point: CGPoint(x: clampX(star.x, w), y: y), maximumWidth: standard)
            }
        }
        let starInTopHalf = star.y < visible.midY
        return Dock(
            point: CGPoint(x: clampX(star.x, w), y: starInTopHalf ? visible.maxY - h / 2 : visible.minY + h / 2),
            maximumWidth: standard
        )
    }
}

/// One star for VoiceOver: "Wasted, Tiësto, Matthew Koma. 10B, D major. 112 BPM. 2 transitions." Its
/// default action selects it, as a tap does, and its nameplate shows; Play Preview, Show in One Song, Show
/// Song, Path From Here and Add Next are named actions.
private struct StarAccessibilityElement: View {
    let star: AccessibleStar
    /// Its words without "Playing" (`NetworkModel.accessibilityLabel(of:)`), made once per chart's looks.
    let label: String
    let isSelected: Bool
    let isPlaying: Bool
    let model: NetworkModel

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(PreviewPlayer.self) private var player

    var body: some View {
        if let song = library.song(star.id) {
            Color.clear
                .frame(width: star.frame.width, height: star.frame.height)
                .contentShape(Rectangle())
                .position(x: star.frame.midX, y: star.frame.midY)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: isPlaying ? NetworkText.playing(label) : label))
                .accessibilityAddTraits(.isButton)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityAction { model.select(star.id) }
                .accessibilityAction(named: Text(player.toggleLabel(for: song, playing: isPlaying))) { player.toggle(song) }
                .accessibilityAction(named: Text(.starMapShowInOneSong)) { model.onShowInTree?(star.id) }
                .accessibilityAction(named: Text(.mapShowSong)) { app.showSong(song.id) }
                .accessibilityAction(named: Text(.starMapPathFromHere)) { app.findPath(from: song.id) }
                .accessibilityAction(named: Text(.commandAddNext)) { app.requestPicker(.next(from: song.id)) }
                .accessibilitySortPriority(-Double(star.rank))
        }
    }
}

/// The selected star's card (docs/design/star-map.md, The nameplate): art that plays, the title and
/// artists, the key and tempo, and a chevron; a tap on it opens the song's page, since › means "open this
/// page" everywhere (docs/design/navigation.md, The rules). Under them, Path From Here opens Find a Path from
/// this song, where you think of it (docs/design/usability-1.md, 4). Long press or right click for the star's
/// menu. Opaque. Its text wraps rather than truncating, and the card grows with Dynamic Type (to
/// `maximumWidth`, the room the screen has).
private struct StarNameplate: View {
    let info: StarSong
    let song: Song?
    let maximumWidth: CGFloat
    /// The key it's played in on the hop the card is about (a route step), when that differs from its own.
    var playedKey: MusicalKey?
    /// A showcase sky's card (`starMapShowcase`): the song, its key and BPM, and nothing to press.
    var showcase = false
    /// A showcase card in a narrow sky (a phone's): the song's name, key and BPM without the artists, so
    /// it's short enough to sit between the labels.
    var compact = false
    let onShowSong: () -> Void
    let onPathFromHere: () -> Void
    let onShowInTree: () -> Void

    @ScaledMetric(relativeTo: .subheadline) private var width: CGFloat = 272
    @ScaledMetric(relativeTo: .subheadline) private var artSize: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            songRow
            if !showcase {
                Rectangle()
                    .fill(Color.hairline)
                    .frame(height: 1)
                    .padding(.top, 8)
                pathFromHere
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, showcase ? 10 : 0)
        .frame(width: compact ? nil : min(width, maximumWidth), alignment: .leading)
        // Opaque: it's content, and the dial mustn't show through it.
        .background(Color.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.hairline, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
        .contextMenu {
            if let song {
                StarMenu(song: song, onShowInTree: { _ in onShowInTree() })
            }
        }
        .environment(\.colorScheme, .dark)
    }

    /// Find a Path from this song: a row across the card's foot, 44pt tall.
    private var pathFromHere: some View {
        Button(action: onPathFromHere) {
            Label {
                Text(.starMapPathFromHere)
            } icon: {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.goldText)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier("starMap.pathFromHere")
    }

    private var songRow: some View {
        HStack(spacing: 10) {
            if let song, !showcase {
                PreviewButton(song: song, style: .artwork, artSize: min(artSize, 56))
            }
            Button(action: onShowSong) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: info.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary)
                            .lineLimit(3)
                        if !compact {
                            Text(verbatim: info.artists)
                                .font(.caption)
                                .foregroundStyle(Color.ink2)
                                .lineLimit(4)
                        }
                        HStack(spacing: 6) {
                            // The tree's order: the song's key, the key it's played in on this hop, the tempo.
                            NameplateKey(key: info.key, songID: song?.id)
                            if let playedKey {
                                PlayedKeyBadge(key: playedKey)
                            }
                            if let bpm = info.bpm {
                                // Whole, as the Library shows it (usability-2, 9).
                                Text(verbatim: BPMText.whole(bpm))
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.ink2)
                            }
                        }
                        .fixedSize()
                        .padding(.top, 2)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if !showcase {
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.ink2)
                            .frame(minWidth: 24, minHeight: 44)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken))
            .accessibilityHint(Text(.mapShowSong))
            .accessibilityAddTraits(.isButton)
            // The combined element's own press, which a combined element loses (BoothOptionCard has the story).
            .accessibilityAction { onShowSong() }
            .accessibilityIdentifier("starMap.nameplate")
        }
    }

    /// "Wasted, Tiësto, Matthew Koma. 10B, D major. 112 BPM. Played in 2B, F sharp major."
    private var spoken: String {
        var parts = [info.title + ", " + info.artists, KeyName.accessibilityLabel(info.key), BPMText.accessibilityLabel(info.bpm)]
        if let playedKey { parts.append(String(localized: .starmapPlayedIn(KeyName.accessibilityLabel(playedKey)))) }
        return parts
            .filter { !$0.isEmpty }
            .map { $0.hasSuffix(".") ? $0 : $0 + "." }
            .joined(separator: " ")
    }
}

/// The key a song is played in on its way in (the key-shift gate): a tuning fork and the code, in the
/// played key's colour on a 16% tint of it.
private struct PlayedKeyBadge: View {
    let key: MusicalKey

    private let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "tuningfork")
                .imageScale(.small)
            Text(verbatim: KeyName.code(key))
        }
        .font(.system(.caption, design: .monospaced, weight: .semibold))
        .foregroundStyle(KeyPalette.color(key, scheme: .dark))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(KeyPalette.base(key).opacity(0.16), in: shape)
        .accessibilityHidden(true)
    }
}

/// The nameplate's key: `KeyBadge`'s look, in a text style so it follows Dynamic Type all the way. With no
/// key yet, the badge's shape in a solid `ink3` outline, empty, or holding a small spinner while the song
/// waits to be analysed (docs/design/usability-1.md, 2).
private struct NameplateKey: View {
    let key: MusicalKey?
    var songID: String?

    @Environment(\.colorSchemeContrast) private var contrast

    private let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)

    var body: some View {
        // "12B" sets the size, so an empty badge is as big as a full one.
        Text(verbatim: key.map(KeyName.code) ?? "12B")
            .font(.system(.caption, design: .monospaced, weight: .semibold))
            .foregroundStyle(key.map { KeyPalette.color($0, scheme: .dark) } ?? .clear)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(key.map { KeyPalette.base($0).opacity(KeyPalette.fillOpacity(KeyPalette.Scheme.dark)) } ?? .clear, in: shape)
            .overlay {
                if key != nil {
                    shape.strokeBorder(
                        key.map { KeyPalette.base($0).opacity(KeyPalette.strokeOpacity(highContrast: contrast == .increased)) } ?? Color.hairline,
                        lineWidth: 1
                    )
                } else {
                    shape.strokeBorder(Color.ink3, style: EmptyKeyBadge.outline)
                    if let songID { KeyFindingSpinner(songID: songID) }
                }
            }
            .accessibilityHidden(key == nil)
    }
}

/// A star's menu: Play Preview, Show in One Song, Show Song, Path From Here, Booth, Add Next…, Add to Set,
/// Open in Apple Music.
private struct StarMenu: View {
    let song: Song
    let onShowInTree: (String) -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(PreviewPlayer.self) private var player
    @Environment(LibraryActions.self) private var actions
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            player.toggle(song)
        } label: {
            Label {
                Text(player.toggleLabel(for: song, playing: player.isPlaying(song.id)))
            } icon: {
                Image(systemName: player.isPlaying(song.id) ? "pause.fill" : "play.fill")
            }
        }
        .disabled(!player.canPlay(song))
        Button {
            onShowInTree(song.id)
        } label: {
            Label { Text(.starMapShowInOneSong) } icon: { Image(systemName: "point.3.connected.trianglepath.dotted") }
        }
        Button {
            app.showSong(song.id)
        } label: {
            Label { Text(.mapShowSong) } icon: { Image(systemName: "music.note") }
        }
        Button {
            app.findPath(from: song.id)
        } label: {
            Label { Text(.starMapPathFromHere) } icon: { Image(systemName: "point.topleft.down.to.point.bottomright.curvepath") }
        }
        StartBoothHereButton(start: .song(song.id))
        Button {
            app.requestPicker(.next(from: song.id))
        } label: {
            Label { Text(.commandAddNext) } icon: { Image(systemName: "plus") }
        }
        SongAddToSetMenu(songID: song.id, library: library, actions: actions, gate: app.proGate)
        if let url = song.appleMusicURL {
            Button {
                openURL(url)
            } label: {
                Label { Text(.commandOpenInAppleMusic) } icon: { Image(systemName: "arrow.up.forward.app") }
            }
        }
    }
}

/// An action for a menu command, while it can run.
struct StarMapAction {
    let perform: @MainActor () -> Void
}

extension FocusedValues {
    /// Tidy Up, while the window's Star Map has stars placed by hand.
    @Entry var starMapTidyUp: StarMapAction?
}

extension EnvironmentValues {
    /// The sky as a picture, not a place (onboarding's sample sky, App/Onboarding): it takes no keyboard focus,
    /// and its nameplates show the song, its key and its BPM without their actions (no artwork button, no ›,
    /// no Path From Here). Hit testing is the caller's to turn off.
    @Entry var starMapShowcase = false
}

/// The words the Star Map says, mostly to VoiceOver. Every piece comes from the string catalog.
@MainActor
enum NetworkText {
    /// "23 songs, 14 transitions".
    /// A route's visitors aren't counted: the subtitle describes his map, which they aren't on yet.
    static func counts(_ layout: NetworkLayout) -> String {
        let songs = layout.show == .linked ? layout.stars.count { $0.links > 0 } : layout.stars.count
        return counts(songs: songs, transitions: layout.lines.count)
    }

    static func counts(songs: Int, transitions: Int) -> String {
        String(localized: .networkSubtitle(
            String(localized: .libraryCount(songs)), String(localized: .networkCountTransitions(transitions))
        ))
    }

    /// "Wasted, Tiësto, Matthew Koma. 10B, D major. 112 BPM. 2 transitions."
    static func starLabel(_ song: StarSong, links: Int) -> String {
        let parts = [
            song.title + ", " + song.artists,
            KeyName.accessibilityLabel(song.key),
            BPMText.accessibilityLabel(song.bpm),
            String(localized: .networkCountTransitions(links)),
        ]
        return sentences(parts)
    }

    /// A star's words with "Playing." after them.
    static func playing(_ label: String) -> String {
        sentences([label, String(localized: .mapPlaying)])
    }

    private static func sentences(_ parts: [String]) -> String {
        parts.filter { !$0.isEmpty }.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    }
}

/// The Star Map's own mask (docs/design/m1-network.md, the sky): stars, lines and labels fade to nothing
/// over `width` at the sides of the visible area and the canvas's bottom, never sliced. `leading` and
/// `trailing` are how far in from the canvas's edges the visible area starts and ends (the floating sidebar
/// on iPad), the same rect the camera frames in; nothing shows under a panel.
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

extension StarMapScene.Label {
    /// The label's ID among the Canvas's symbols, apart from the codes' and the hub's.
    var symbolID: String { "label-\(index)" }
}
