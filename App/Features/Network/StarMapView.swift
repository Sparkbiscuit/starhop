import StarhopCore
import SwiftUI

/// The Star Map in the Map (docs/design/star-map.md): the sky once the chart is laid out, or the bare sky (its
/// star field) when Linked Songs has nothing to show. With nothing linked, the shell sets `SkyNoLinksLine`
/// under it.
///
/// What the shell gives it:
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
    var arrangement: Binding<NetworkArrangement>?
    var route: [String]?
    let onShowInTree: (String) -> Void
    var onPathTo: ((String, String) -> Void)?

    /// The names' size, read here as well as by the canvas, so the sky knows it before it's first placed and
    /// framed (the camera opens closer for bigger names; docs/design/map-larger-text.md).
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 11

    init(
        model: NetworkModel, arrangement: Binding<NetworkArrangement>? = nil,
        route: [String]? = nil, onShowInTree: @escaping (String) -> Void, onPathTo: ((String, String) -> Void)? = nil
    ) {
        self.model = model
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
                    // Nothing linked under Linked Songs: the sky with none of the library's stars in it, and the
                    // shell's line under it says why and offers every song (`SkyNoLinksLine`).
                    StarMapSky(model: model)
                        // As the sky's canvas: the room offered, not the last measurement (`StarMapCanvas`).
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
                        .transition(.opacity)
                        .accessibilityHidden(true)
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
        .onChange(of: NetworkLabels.fontSize(scaled: labelSize), initial: true) { _, size in
            model.setLabelFontSize(size)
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

/// The sky with nothing linked (docs/design/desk/2026-11-28-app-audit.md, finding 15): under the stars, "No
/// links yet. Jot a transition and its two stars join." 15pt `ink2`, and under Linked Songs (where the sky has
/// no stars at all) Show All Songs as a gold word. It shows in Links, and in Keys only while Linked Songs leaves
/// the sky empty: the Wheel places every song by key, linked or not. The shell sets it at the bottom of the
/// sky, over the iPhone's view control, as it does the line about keys, and the sky frames its stars clear of
/// it.
struct SkyNoLinksLine: View {
    let network: NetworkModel
    @Binding var show: NetworkShow
    /// How far its bottom sits above the visible area's (the stack's bottom padding, where nothing is under
    /// it): counted in the room it takes.
    var below: CGFloat = 0

    @ScaledMetric(relativeTo: .subheadline) private var lineSize: CGFloat = 15

    /// Whether the sky shows nothing linked: placed, with no line in it, in Links, or in either view while
    /// Linked Songs leaves it empty.
    @MainActor static func applies(to network: NetworkModel) -> Bool {
        guard network.isPlaced, let layout = network.layout, layout.lines.isEmpty else { return false }
        return network.arrangement == .constellations || layout.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(.networkEmptyLine)
                .font(.system(size: lineSize))
                .foregroundStyle(Color.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .shadow(color: .nightNavy, radius: 2)
                .accessibilityIdentifier("starMap.noLinks")
            if show == .linked {
                GoldWordButton(.networkEmptyShowAll) {
                    show = .all
                }
                .transition(.opacity)
                .accessibilityIdentifier("starMap.showAll")
            }
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 16)
        .animation(Motion.standard, value: show)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            network.noLinksLineHeight = height > 0.5 ? height + 8 + below : 0
        }
        .onDisappear { network.noLinksLineHeight = 0 }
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
    /// The Wheel's centre tempo's size (`.footnote`, as `StarMapChart` draws it).
    @ScaledMetric(relativeTo: .footnote) private var hubTempoSize: CGFloat = 13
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
        // The sky's own size is whatever the screen offers, never the size it measured last: the model's
        // viewport is that last measurement, and a view sized by its own measurement fed back into it. A
        // burst of window resizes (Fill, a drag) left the Mac's sky one step behind, 80pt short of the
        // window's right edge (2026-11-29), and the split view's probe layouts (100x52) fed in too.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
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
        // Names grow with Dynamic Type to twice their default size, then stop (docs/design/map-larger-text.md).
        .onChange(of: NetworkLabels.fontSize(scaled: labelSize), initial: true) { _, size in
            model.setLabelFontSize(size)
        }
        // The Wheel's centre readout grows with the type, and the names keep clear of it.
        .onChange(of: hubTempoSize, initial: true) { _, size in
            model.setHubTempoFontSize(size)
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
    /// A card's picture scale (`StarMapChart.outputScale`): the field is drawn straight into the picture at this
    /// scale, as the chart is.
    var outputScale: CGFloat = 1
    /// The smallest zoom the field's stars are drawn at in the picture (`CardSky.dustZoom` on a card): a card zoomed
    /// far out (the week card's whole library, a long set) keeps the night's dust as a path card draws it, where at
    /// the chart's zoom the stars went under a pixel and the card's ground read as flat black (the art director's
    /// gate on the week card, 2026-12-02).
    var minimumZoom: CGFloat = 0

    /// The tree's sky seed: the same stars.
    private static let starSeed: UInt64 = 0x5354_4152_484F_5021

    var body: some View {
        let size = model.viewport.size
        let origin = model.origin
        StarField(
            seed: Self.starSeed, size: CGSize(width: size.width * outputScale, height: size.height * outputScale),
            origin: CGPoint(x: origin.x * outputScale, y: origin.y * outputScale), world: .zero,
            zoom: max(CGFloat(model.projectionZoom) * outputScale, minimumZoom)
        )
        .opacity(0.5)
    }
}

/// The chart: one `Canvas`, drawn from this frame's `StarMapScene`, with its text as resolved symbols (the
/// labels, the dial's codes, the hub and the playing badge).
struct StarMapChart: View {
    let model: NetworkModel
    /// An image can fade the chart independently of its atmosphere and names.
    enum Layer { case live, atmosphere, chart, labels }
    var layer: Layer = .live
    /// Nil keeps every label that the chart placed; an empty set keeps none.
    var labelSongIDs: Set<String>?
    /// The share card draws its virtual viewport directly into its output-sized canvas.
    var outputScale: CGFloat = 1

    @Environment(\.colorSchemeContrast) private var contrast

    private var highContrast: Bool { contrast == .increased }

    var body: some View {
        let scene = sceneForLayer
        Canvas(opaque: false, rendersAsynchronously: false) { context, _ in
            if outputScale != 1 { context.scaleBy(x: outputScale, y: outputScale) }
            switch layer {
            case .live: StarMapRenderer.draw(scene, in: &context)
            case .atmosphere: StarMapRenderer.drawNebulae(scene, in: &context)
            case .chart: StarMapRenderer.draw(scene, in: &context, includesNebulae: false)
            case .labels: StarMapRenderer.drawLabels(scene, in: &context)
            }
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
                    // KeyBadge's face: SF Pro semibold with monospaced digits, not SF Mono.
                    Text(verbatim: KeyName.code(key))
                        .font(.system(size: 28, weight: .semibold).monospacedDigit())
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
                        .shadow(color: .nightNavy, radius: shadowRadius)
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
        .frame(width: scene.size.width * outputScale, height: scene.size.height * outputScale)
        .drawingGroup()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var sceneForLayer: StarMapScene {
        var scene = model.scene(size: model.viewport.size)
        if layer == .chart || layer == .atmosphere {
            scene.labels = []
        } else if let labelSongIDs {
            scene.labels = scene.labels.filter { labelSongIDs.contains(scene.looks[$0.index].id) }
        }
        return scene
    }

    /// The names' point size (the model's, which measured them): 11 at the default size, 22 at most. The share card's
    /// still sky keeps 11; a pair or week card zoomed out past 1x sets it larger in the chart's own units, so the
    /// picture's scale brings it back to 11 (`NetworkModel.stillNameScale`).
    private var labelSize: CGFloat { model.labelFontSize * nameScale }

    /// 1, or how much larger a still sky's names are set than its chart (`NetworkModel.stillNameScale`).
    private var nameScale: CGFloat { model.stillNameScale }

    /// The shadow under a name, grown with it (docs/design/map-larger-text.md): 2pt, at most 4.
    private var shadowRadius: CGFloat { NetworkLabels.shadowRadius(fontSize: Double(model.labelFontSize)) }

    @ViewBuilder
    private func labelText(_ label: StarMapScene.Label) -> some View {
        let id = label.index < model.looks.count ? model.looks[label.index].id : ""
        let emphasized = highContrast || id == model.selection || id == model.hovered || id == model.dragged
        let alignment: Alignment = switch label.spot.alignment {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
        if let text = label.spot.text {
            // A grown name (docs/design/map-larger-text.md): set as measured, whole on one line or broken onto
            // two, never cut; the renderer lines its edge or middle up with its spot. On a card, as many lines as it
            // was set in, at 85% where a word was wider than its line (docs/design/pair-card.md).
            let textAlignment: TextAlignment = switch label.spot.alignment {
            case .leading: .leading
            case .center: .center
            case .trailing: .trailing
            }
            Text(verbatim: text)
                .font(.system(size: labelSize * label.spot.fontScale, weight: .medium))
                .foregroundStyle(emphasized ? Color.primary : Color.ink2)
                .multilineTextAlignment(textAlignment)
                .lineLimit(nil)
                .fixedSize()
                .shadow(color: .nightNavy, radius: shadowRadius * nameScale)
                .shadow(color: .nightNavy, radius: shadowRadius * nameScale)
        } else {
            oneLineLabel(label, id: id, emphasized: emphasized, alignment: alignment)
        }
    }

    /// A name at the default size, as it has always been drawn: one line, cut at its spot's width.
    private func oneLineLabel(
        _ label: StarMapScene.Label, id: String, emphasized: Bool, alignment: Alignment
    ) -> some View {
        // The sky banner draws a picture far larger than any window, where Text's pixel snapping at a fractional scale
        // runs a label a few points past its measured width and the tail truncates it ("Velvet Sta..."). It draws every
        // title in full (docs/marketing/store/visual-system.md, The sky banner); the map itself is unchanged.
        #if DEBUG
        let fullTitles = SkyBanner.isRequested
        #else
        let fullTitles = false
        #endif
        return Text(verbatim: model.titles[id] ?? "")
            .font(.system(size: labelSize, weight: .medium))
            .foregroundStyle(emphasized ? Color.primary : Color.ink2)
            .lineLimit(1)
            .truncationMode(.tail)
            .fixedSize(horizontal: fullTitles, vertical: false)
            .frame(width: label.spot.size.width, height: label.spot.size.height, alignment: alignment)
            .shadow(color: .nightNavy, radius: 2 * nameScale)
            .shadow(color: .nightNavy, radius: 2 * nameScale)
    }

    private func codeText(_ key: CamelotKey) -> some View {
        let musical = Camelot.fromCamelot(key)
        let isOuter = key.letter == .b
        // Quiet: the nebulae carry the colour (docs/design/desk/2026-11-17-nebula.md).
        let opacity = highContrast ? 1 : (isOuter ? 0.6 : 0.4)
        // Grown with the names, to twice their default (docs/design/map-larger-text.md).
        let size = (isOuter ? 11 : 10) * model.codeScale
        return Text(verbatim: key.code)
            .font(.system(size: size, weight: .semibold).monospacedDigit())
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
    /// The nameplate's width at the default size (`StarNameplate.width`), grown with the type: how much the card
    /// has grown is this over 272.
    @ScaledMetric(relativeTo: .subheadline) private var plateWidth: CGFloat = 272

    /// How much the card has grown with the type: 1 at the default size.
    private var growth: CGFloat { max(1, plateWidth / 272) }

    /// On iPhone at accessibility sizes the nameplate docks across the bottom rather than floating by its star,
    /// where it would cover half the sky (docs/design/map-larger-text.md, The nameplate).
    private var docksAcross: Bool { model.device == .phone && typeSize.isAccessibilitySize }

    var body: some View {
        if !showcase, let id = model.selection, !model.isBusy, let point = model.screenPoint(of: id), let info = model.songs[id] {
            let docksAcross = docksAcross
            let dock = bannerDock(star: point) ?? (docksAcross ? acrossDock(star: point) : dock(star: point))
            StarNameplate(
                info: info, song: library.song(id), maximumWidth: dock.maximumWidth, fillsWidth: docksAcross,
                // Docked, it grows upward with its words to 60% of the map's height, then they scroll inside it.
                maximumHeight: docksAcross ? 0.6 * model.visibleRect.height : .infinity,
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
                // Docked across the sky, it keeps the names out from under it.
                .onChange(of: docksAcross ? dockRect(dock) : nil, initial: true) { _, rect in
                    model.setDockedNameplate(rect)
                }
                .position(dock.point)
                .transition(.opacity.combined(with: .scale(scale: 0.96)).animation(Motion.standard.animation(reduceMotion: reduceMotion)))
                .id(id)
        }
        // At accessibility sizes a showcase sky (a picture VoiceOver reads as one line) shows its stars alone:
        // its nameplates would outgrow it and cover the words beside it.
        if showcase, !model.isBusy, !typeSize.isAccessibilitySize {
            let _ = model.frame
            ForEach(plateIDs, id: \.self) { id in
                if let info = model.songs[id] {
                    let plate = StarNameplate(
                        info: info, song: library.song(id), maximumWidth: Self.featuredWidth, showcase: true, compact: isCompactSky,
                        onShowSong: {}, onPathFromHere: {}, onShowInTree: {}
                    )
                        .fixedSize()
                        .onGeometryChange(for: CGSize.self) { proxy in
                            proxy.size
                        } action: { size in
                            model.setPlateSize(size, for: id)
                        }
                    if let point = plateCentre(id) {
                        // It comes in on the sky's clock, with its star's label going (`NetworkModel.plateAlpha`),
                        // and goes with a fade of its own.
                        let shown = model.plateAlpha[id] ?? 1
                        plate
                            .opacity(shown)
                            .scaleEffect(0.96 + 0.04 * shown)
                            .position(point)
                            .transition(.asymmetric(
                                insertion: .identity,
                                removal: .opacity.combined(with: .scale(scale: 0.96)).animation(Motion.standard.animation(reduceMotion: reduceMotion))
                            ))
                    } else if let star = model.screenPoint(of: id) {
                        // Laid out but not drawn (nor read by VoiceOver or the audit) while it has no place, so
                        // the sky can measure it and find it room. On screen, at its star: a hidden plate in the
                        // corner, half off it, kept the phone's accessibility audit from finishing.
                        plate
                            .hidden()
                            .position(star)
                    }
                }
            }
        }
    }

    /// A narrow sky (a phone's): its showcase nameplates drop the artists line.
    private var isCompactSky: Bool { model.viewport.size.width < 500 }

    /// A featured nameplate's widest.
    private static let featuredWidth: CGFloat = 188

    /// The stars whose nameplates show: the selected one's while it's plated (page 1), then the featured ones.
    private var plateIDs: [String] {
        let selected = model.selection.map { [$0] }?.filter { model.plated.contains($0) } ?? []
        return selected + model.featured.filter { $0 != model.selection && model.plated.contains($0) }
    }

    /// Where a showcase nameplate's centre is on screen now: the room the sky found it beside its star
    /// (`NetworkModel.plateSpots`), moved with the star. Nil while it has none.
    private func plateCentre(_ id: String) -> CGPoint? {
        guard let star = model.screenPoint(of: id), let spot = model.plateSpots[id] else { return nil }
        return CGPoint(x: star.x + spot.midX, y: star.y + spot.midY)
    }

    private struct Dock {
        let point: CGPoint
        let maximumWidth: CGFloat
    }

    /// The card's rect on screen at `dock`, as last measured.
    private func dockRect(_ dock: Dock) -> CGRect {
        CGRect(
            x: dock.point.x - nameplateSize.width / 2, y: dock.point.y - nameplateSize.height / 2,
            width: nameplateSize.width, height: nameplateSize.height
        )
    }

    /// On iPhone at accessibility sizes (docs/design/map-larger-text.md, The nameplate): across the bottom of the
    /// sky, the full width less 16pt each side, 12pt above what's under it there (the view control, and the
    /// lines over it while they show). Where it would come within 12pt of the star it names or of that star's
    /// name, it goes across the top instead, so the star, its selection ring and its name stay in sight (the art
    /// director's gate, 2026-12-02: "Glasshouse" had sat half under the card).
    private func acrossDock(star: CGPoint) -> Dock {
        _ = model.frame
        let clear = model.clearRect
        let visible = model.visibleRect
        let width = max(1, visible.width - 32)
        let h = nameplateSize.height
        let bottom = CGRect(x: visible.minX + 16, y: clear.maxY - 12 - h, width: width, height: h)
        let top = CGRect(x: visible.minX + 16, y: clear.minY + 12, width: width, height: h)
        // The star with its ring (core and ring, about 14pt out), and its name where the sky has put it.
        let ring = CGRect(x: star.x - 14, y: star.y - 14, width: 28, height: 28)
        let name = model.selection.flatMap { model.index(of: $0) }.flatMap { model.labelSpots[$0] }.map { spot in
            CGRect(origin: CGPoint(x: star.x + spot.offset.x, y: star.y + spot.offset.y), size: spot.size)
        }
        // How much of the star and its name the card and the 12pt round it would cover, the star counting far more
        // than its name: none at the bottom, where it goes when it can; otherwise wherever covers less.
        func covered(_ card: CGRect) -> CGFloat {
            let reach = card.insetBy(dx: -12, dy: -12)
            func area(_ rect: CGRect) -> CGFloat {
                let overlap = reach.intersection(rect)
                return overlap.isNull ? 0 : overlap.width * overlap.height
            }
            return 1000 * area(ring) + (name.map(area) ?? 0)
        }
        let below = covered(bottom)
        let rect = below == 0 || below <= covered(top) ? bottom : top
        return Dock(point: CGPoint(x: rect.midX, y: rect.midY), maximumWidth: width)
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
    ///
    /// Its width grows with the type from 200pt at the least (docs/design/map-larger-text.md), and on iPad and the
    /// Mac it's at most the sky's width less 32.
    private func dock(star: CGPoint) -> Dock {
        _ = model.frame
        let clear = model.clearRect
        let visible = clear.insetBy(dx: 12, dy: 8)
        let least = 200 * growth
        let widest = model.device == .phone ? CGFloat.infinity : max(1, model.visibleRect.width - 32)
        let standard = min(max(least, clear.width - 24), widest)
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
                if room >= least {
                    let width = min(w, room)
                    let x = onLeft ? c.x - clearance - width / 2 : c.x + clearance + width / 2
                    return Dock(point: CGPoint(x: x, y: clampY(star.y)), maximumWidth: min(room, widest))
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
                if room >= least {
                    let width = min(w, room)
                    let x = onLeft ? c.x - clearance - width / 2 : c.x + clearance + width / 2
                    return Dock(point: CGPoint(x: x, y: clampY(star.y)), maximumWidth: min(room, widest))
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
                // Voice Control answers to the star's name, as its label on the sky shows it.
                .accessibilityInputLabels([Text(verbatim: song.display.title)])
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
/// `maximumWidth`, the room the screen has). The title takes the lines it needs; the artists two, or they're left out
/// whole (docs/design/map-larger-text.md, The nameplate).
private struct StarNameplate: View {
    let info: StarSong
    let song: Song?
    let maximumWidth: CGFloat
    /// Docked across the sky (iPhone at accessibility sizes): exactly `maximumWidth` wide.
    var fillsWidth = false
    /// Docked, the tallest it grows (60% of the map's height): past it the words scroll inside the card, and the
    /// artwork and chevron row and Path From Here stay put. Floating, no limit.
    var maximumHeight: CGFloat = .infinity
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
    /// `.subheadline` and `.caption`'s point sizes now (15 and 12 at the default size), for the docked card's
    /// type set smaller to fit.
    @ScaledMetric(relativeTo: .subheadline) private var subheadlineSize: CGFloat = 15
    @ScaledMetric(relativeTo: .caption) private var captionSize: CGFloat = 12
    /// Path From Here's row as last measured, for the room the docked card's words have under `maximumHeight`.
    @State private var pathHeight: CGFloat = 44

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
        .frame(width: compact ? nil : (fillsWidth ? maximumWidth : min(width, maximumWidth)), alignment: .leading)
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

    /// Find a Path from this song: a row across the card's foot, 44pt tall. Docked across the sky (iPhone at
    /// accessibility sizes) it keeps to one line, set as small as 70% where it must be, and breaks between its words
    /// only past that (the art director's gate, 2026-12-02: it had wrapped to "Path From / Here" at AX5). Always in
    /// its text style, so it follows Dynamic Type.
    private var pathFromHere: some View {
        let oneLine = fillsWidth && pathFromHereFits(at: 0.7)
        return Button(action: onPathFromHere) {
            Label {
                Text(.starMapPathFromHere)
            } icon: {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.goldText)
            .lineLimit(oneLine ? 1 : nil)
            .minimumScaleFactor(oneLine ? 0.7 : 1)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier("starMap.pathFromHere")
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pathHeight = $0 }
    }

    /// Whether Path From Here, its symbol and the gap after it fit the docked card's width on one line at `scale`
    /// of `.subheadline` semibold now.
    private func pathFromHereFits(at scale: CGFloat) -> Bool {
        let size = subheadlineSize * scale
        let font = StarMapFont.systemFont(ofSize: size, weight: .semibold)
        let words = NSAttributedString(string: String(localized: .starMapPathFromHere), attributes: [.font: font]).size().width
        // The symbol is about 1.25 em wide, and Label puts about half an em after it.
        return words + size * 1.75 + 4 <= maximumWidth - 20
    }

    /// The artwork, then the song's button: its title, artists and key, and the chevron. Docked across the sky
    /// (iPhone at accessibility sizes; the art director's gate, 2026-12-02) the card stacks: the artwork and the
    /// chevron on a row of their own at the top, then the words across the card's whole width, so a long word
    /// has all of it, and a word too wide even so is set smaller rather than broken (`WholeWordText`). The same
    /// views in either arrangement (`AnyLayout`), so the card keeps its identity, and VoiceOver its place, as
    /// the text size changes. Docked, the words scroll once the card would pass `maximumHeight`, under the artwork
    /// and chevron's row, which stays put; floating, they never need to.
    private var songRow: some View {
        let stacked = fillsWidth
        let artSide = min(artSize, 56)
        let top = (song == nil ? 44 : max(artSide, 44)) + 6
        // The words' room: the card's limit less its padding, the artwork's row, the hairline and Path From Here.
        let wordsLimit = maximumHeight.isFinite
            ? max(2 * subheadlineSize, maximumHeight - 10 - top - (showcase ? 10 : 9 + pathHeight))
            : .infinity
        let row = stacked ? AnyLayout(ZStackLayout(alignment: .topLeading)) : AnyLayout(HStackLayout(spacing: 10))
        // Stacked, the key and tempo ride in the artwork's row, after the artwork.
        let lead: CGFloat = song != nil && !showcase ? artSide + 10 : 0
        let label = stacked
            ? AnyLayout(StackedNameplateLayout(top: top, lead: lead, wordsLimit: wordsLimit))
            : AnyLayout(FloatingNameplateLayout())
        let wordsWidth = max(1, maximumWidth - 20)
        return row {
            if let song, !showcase {
                PreviewButton(song: song, style: .artwork, artSize: artSide)
                    // Over the song's button where they stack.
                    .zIndex(1)
            }
            Button(action: onShowSong) {
                label {
                    VStack(alignment: .leading, spacing: 2) {
                        // Set smaller only where a word won't fit the docked card's width; as ever otherwise. The
                        // lines it needs, never "…" (the lead's review, 2026-12-02: three lines cut a 44-character
                        // title at AX5).
                        WholeWordText(
                            info.title, font: .subheadline.weight(.semibold), size: subheadlineSize, semibold: true,
                            width: stacked ? wordsWidth : .infinity
                        )
                        .foregroundStyle(Color.primary)
                        .lineLimit(nil)
                        if !compact {
                            // Two lines, or left out whole; the card's VoiceOver label still reads them.
                            TwoLinesOrNone {
                                WholeWordText(
                                    info.artists, font: .caption, size: captionSize, semibold: false,
                                    width: stacked ? wordsWidth : .infinity
                                )
                                .foregroundStyle(Color.ink2)
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    // Docked past its limit, the words scroll under the artwork's row (`StackedNameplateLayout`).
                    .modifier(NameplateWordsScroll(scrolls: wordsLimit.isFinite))
                    // The song's facts: under the words on a floating card, in the artwork's row on a docked one, so
                    // they never scroll away (`FloatingNameplateLayout`, `StackedNameplateLayout`).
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
                    if !showcase {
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
            // Voice Control: the title it shows, or what it does.
            .accessibilityInputLabels([Text(verbatim: info.title), Text(.mapShowSong)])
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

/// The song's button on the floating nameplate (`StarNameplate.songRow`): its words, the song's facts (key and tempo)
/// under them, and (on a card that opens its song) the chevron at the trailing end, 8 pt off, level with the middle.
/// The subviews are the words, the facts, then the chevron. The same views as the docked card's
/// (`StackedNameplateLayout`), so the card keeps its identity as the text size changes.
private struct FloatingNameplateLayout: Layout {
    /// From the words to the facts.
    static let gap: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= 2 else { return .zero }
        let chevron = subviews.count > 2 ? subviews[2].sizeThatFits(.unspecified) : .zero
        let room = subviews.count > 2 ? chevron.width + 8 : 0
        let facts = subviews[1].sizeThatFits(.unspecified)
        let words = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width.map { max(0, $0 - room) }, height: nil))
        let column = CGSize(width: max(words.width, facts.width), height: words.height + Self.gap + facts.height)
        return CGSize(width: proposal.width ?? column.width + room, height: max(column.height, chevron.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else { return }
        let chevron = subviews.count > 2 ? subviews[2].sizeThatFits(.unspecified) : .zero
        let width = max(0, bounds.width - (subviews.count > 2 ? chevron.width + 8 : 0))
        let facts = subviews[1].sizeThatFits(.unspecified)
        let words = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let y = bounds.minY + (bounds.height - (words.height + Self.gap + facts.height)) / 2
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading,
            proposal: ProposedViewSize(width: width, height: words.height)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX, y: y + words.height + Self.gap), anchor: .topLeading, proposal: ProposedViewSize(facts)
        )
        if subviews.count > 2 {
            subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: ProposedViewSize(chevron))
        }
    }
}

/// The song's button on the docked nameplate, stacked (`StarNameplate.songRow`): its words across the whole width
/// under a row `top` tall, where the song's facts (key and tempo) sit after the artwork laid over the row's leading
/// end (`lead` in) and the chevron at the trailing end, all level. The facts ride in that row so they never scroll
/// away (docs/design/map-larger-text.md, The nameplate); too wide for it, they go on a line of their own under it.
/// The subviews are the words, the facts, then (on a card that opens its song) the chevron. The words (a scroll view
/// as tall as they are) take at most `wordsLimit` with the facts, and scroll inside it past that, under the row,
/// which stays put.
private struct StackedNameplateLayout: Layout {
    let top: CGFloat
    var lead: CGFloat = 0
    var wordsLimit: CGFloat = .infinity

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= 2 else { return .zero }
        let width = proposal.width ?? subviews[0].sizeThatFits(.unspecified).width
        let below = factsBelow(subviews, width: width)
        return CGSize(width: width, height: top + below + wordsHeight(subviews[0], width: width, below: below))
    }

    /// The room the facts take under the row: none when they fit in it beside the artwork and the chevron.
    private func factsBelow(_ subviews: Subviews, width: CGFloat) -> CGFloat {
        let facts = subviews[1].sizeThatFits(.unspecified)
        let chevron = subviews.count > 2 ? subviews[2].sizeThatFits(.unspecified).width + 8 : 0
        return facts.width <= width - lead - chevron ? 0 : facts.height + 4
    }

    /// The words' height at `width`: all of them, or what the limit leaves them when they need more.
    private func wordsHeight(_ words: LayoutSubview, width: CGFloat, below: CGFloat) -> CGFloat {
        min(words.sizeThatFits(ProposedViewSize(width: width, height: nil)).height, max(0, wordsLimit - below))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else { return }
        let below = factsBelow(subviews, width: bounds.width)
        let words = subviews[0]
        words.place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + top + below), anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: wordsHeight(words, width: bounds.width, below: below))
        )
        let facts = subviews[1].sizeThatFits(.unspecified)
        let middle = bounds.minY + (top - 6) / 2
        if below == 0 {
            subviews[1].place(at: CGPoint(x: bounds.minX + lead, y: middle), anchor: .leading, proposal: ProposedViewSize(facts))
        } else {
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + top), anchor: .topLeading, proposal: ProposedViewSize(facts))
        }
        guard subviews.count > 2 else { return }
        let chevron = subviews[2].sizeThatFits(.unspecified)
        subviews[2].place(at: CGPoint(x: bounds.maxX, y: middle), anchor: .trailing, proposal: ProposedViewSize(chevron))
    }
}

/// A line of the nameplate's type: `text` in `font`. Docked across the sky (iPhone at accessibility sizes) it may
/// be given a `width`: where its widest word is wider than that at the font's size now (`size`), the whole line is
/// set just small enough for that word to fit, never broken inside it ("Glasshous / e" at AX5, the art director's
/// gate, 2026-12-02). With no width to keep to it's a plain `Text`.
private struct WholeWordText: View {
    let text: String
    let font: Font
    let size: CGFloat
    let semibold: Bool
    let width: CGFloat

    init(_ text: String, font: Font, size: CGFloat, semibold: Bool, width: CGFloat) {
        self.text = text
        self.font = font
        self.size = size
        self.semibold = semibold
        self.width = width
    }

    var body: some View {
        let scale = width.isFinite ? Self.scale(text, size: size, semibold: semibold, width: width) : 1
        Text(verbatim: text)
            .font(scale < 1 ? .system(size: size * scale, weight: semibold ? .semibold : .regular) : font)
    }

    /// 1 when every word of `text` fits `width` at `size`; otherwise the scale that fits the widest, with 2pt
    /// to spare, at least half.
    static func scale(_ text: String, size: CGFloat, semibold: Bool, width: CGFloat) -> CGFloat {
        let font = StarMapFont.systemFont(ofSize: size, weight: semibold ? .semibold : .regular)
        let widest = text.split(whereSeparator: \.isWhitespace).map { word in
            NSAttributedString(string: String(word), attributes: [.font: font]).size().width
        }.max() ?? 0
        guard widest + 2 > width, widest > 0 else { return 1 }
        return max(0.5, (width - 2) / widest)
    }
}

/// The nameplate's words in a scroll view as tall as they are, which scrolls only where the docked card gives them less
/// room (`scrolls`; `StackedNameplateLayout`). While they're cut short its indicator shows all the time, in the card's
/// padding, so the clipped line reads as more to scroll (docs/design/map-larger-text.md, The nameplate); the system's
/// own shows only while scrolling. In both of the iPhone's arrangements, so the words keep their identity as the text
/// size changes; the Mac's card never docks, and takes its words as they are.
private struct NameplateWordsScroll: ViewModifier {
    let scrolls: Bool

    /// The words' height, the room they're shown in, and how far they've scrolled.
    private struct Extent: Equatable {
        var content: CGFloat = 0
        var visible: CGFloat = 0
        var offset: CGFloat = 0
    }

    @State private var extent = Extent()

    func body(content: Content) -> some View {
        #if os(iOS)
        ScrollView(.vertical) {
            content
        }
        .scrollDisabled(!scrolls)
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .scrollClipDisabled(!scrolls)
        // A line at the fold fades into it rather than being sliced (the gate, 2026-12-02: "8A 124" and "Extended"
        // cut in half at AX5). The system's soft edge, iOS 26 and later as the app is; on iOS 26.5 it draws nothing
        // at the edge of a scroll view with no bar over it, so the fade below does the same where the words run on.
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .mask { fade }
        .onScrollGeometryChange(for: Extent.self) { geometry in
            Extent(
                content: geometry.contentSize.height, visible: geometry.containerSize.height,
                offset: geometry.contentOffset.y + geometry.contentInsets.top
            )
        } action: { _, new in
            extent = new
        }
        .overlay(alignment: .topTrailing) {
            if scrolls, extent.content > extent.visible + 1, extent.visible > 0 {
                // As long as the room is to the words, at least 24 pt, and as far down it as they've scrolled.
                let thumb = max(24, extent.visible * extent.visible / extent.content)
                let travel = min(max(extent.offset / (extent.content - extent.visible), 0), 1)
                Capsule()
                    .fill(Color.ink2.opacity(0.7))
                    .frame(width: 3, height: thumb)
                    .offset(x: 6.5, y: travel * (extent.visible - thumb))
                    .accessibilityHidden(true)
            }
        }
        #else
        content
        #endif
    }

    /// Opaque, fading over its last 24 pt at an edge the words run on past (as far as they run, so the fade goes as the
    /// last line comes in), and at the top once they've scrolled.
    private var fade: LinearGradient {
        let visible = max(extent.visible, 1)
        guard scrolls, extent.content > extent.visible + 1 else {
            return LinearGradient(colors: [.black, .black], startPoint: .top, endPoint: .bottom)
        }
        let above = min(24, max(0, extent.offset))
        let below = min(24, max(0, extent.content - extent.visible - extent.offset))
        return LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: above / visible),
                .init(color: .black, location: 1 - below / visible),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top, endPoint: .bottom
        )
    }
}

/// Secondary words that take two lines or none (docs/design/whole-names.md, rule 3): `content` whole when it goes in two
/// lines at the width it's given, else nothing, never cut to "…". The same views either way, so the card's
/// identity holds as the text size changes; the card's own VoiceOver label carries the words when they're left out.
private struct TwoLinesOrNone<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        TwoLineProposal {
            ViewThatFits(in: .vertical) {
                content.fixedSize(horizontal: false, vertical: true)
                Color.clear.frame(width: 0, height: 0)
            }
            // One line of the same type, unseen: what two lines measure.
            content
                .lineLimit(1)
                .hidden()
                .accessibilityHidden(true)
        }
    }
}

/// `TwoLinesOrNone`'s layout: offers its first subview the width it's given and two lines' height (from its second
/// subview, one line of the same type), so a `ViewThatFits` there keeps the words only when they fit two lines.
private struct TwoLineProposal: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        return subviews[0].sizeThatFits(offer(width: proposal.width, subviews))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: offer(width: bounds.width, subviews))
        subviews[1].place(at: bounds.origin, anchor: .topLeading, proposal: .zero)
    }

    /// The width, and two lines and a point to spare.
    private func offer(width: CGFloat?, _ subviews: Subviews) -> ProposedViewSize {
        let line = subviews[1].sizeThatFits(.unspecified).height
        return ProposedViewSize(width: width, height: 2 * line + 1)
    }
}

/// The key a song is played in on its way in (the key-shift gate): a tuning fork and the code, in the
/// played key's colour, with no box (docs/design/rows.md, 1).
private struct PlayedKeyBadge: View {
    let key: MusicalKey

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "tuningfork")
                .imageScale(.small)
            Text(verbatim: KeyName.code(key))
        }
        .font(.footnote.weight(.semibold).monospacedDigit())
        .foregroundStyle(KeyPalette.color(key, scheme: .dark))
        .accessibilityHidden(true)
    }
}

/// The nameplate's key: `KeyBadge`'s look (docs/design/rows.md, 1), the code alone in its key colour, in a
/// text style so it follows Dynamic Type all the way. With no key yet, the code's room left blank, or a
/// small spinner where the code would be while the song waits to be analysed (docs/design/usability-1.md, 2).
private struct NameplateKey: View {
    let key: MusicalKey?
    var songID: String?

    var body: some View {
        // "12B" sets the size, transparent, so an empty key takes the room a full one does.
        Text(verbatim: key.map(KeyName.code) ?? "12B")
            .font(.footnote.weight(.semibold).monospacedDigit())
            .foregroundStyle(key.map { KeyPalette.color($0, scheme: .dark) } ?? .clear)
            .opacity(key == nil ? 0 : 1)
            .overlay(alignment: .leading) {
                if key == nil, let songID { KeyFindingSpinner(songID: songID) }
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
    @Environment(\.isSampleSky) private var isSampleSky

    var body: some View {
        // Not drawn for a song that can't play in the sample sky (its songs have no previews).
        if !isSampleSky || player.canPlay(song) {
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
        }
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
