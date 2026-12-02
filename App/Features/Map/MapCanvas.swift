import StarhopCore
import SwiftUI

/// The map's canvas (docs/design/m0-screens.md, Map, Canvas and Layers): a two-way `ScrollView` over the
/// layout, with the stars, the lines and the cards, back to front. The content is the layout's bounds plus
/// room all round so the focus can always come to the middle; the camera is the scroll position.
///
/// A pinch scales the content live and, when it ends, the zoom goes into the layout so type is sharp.
/// Double tap on the sky fits. Arrow keys move a gold ring between cards, Return makes the ringed card the
/// focus, Space previews it. VoiceOver reads the cards in play order, each with its line's facts.
struct MapCanvas: View {
    @Bindable var model: MapModel
    let layout: MapLayout
    /// An empty side's "Add Next…" or "Add Before…" was tapped: the focus song's ID, and the side to add to
    /// (`.after` for what comes next, `.before` for what leads in).
    let onAdd: (_ songID: String, _ side: MapLayout.Side) -> Void
    /// The tree is the view on show (not the Network over it). On the Mac the tree takes the keyboard back
    /// when it is, so the arrow keys work after Network without a click first (Mac check, 2026-11-17).
    var isShown = true

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(LibraryActions.self) private var actions
    @Environment(PreviewPlayer.self) private var player
    @ScaledMetric(relativeTo: .body) private var ratingWidth = RatingStarMark.listWidth
    @FocusState private var keyboardFocused: Bool
    /// The song VoiceOver's "Add to Set" action was used on: its sets are listed in a dialog, since an
    /// action can't open the context menu's submenu.
    @State private var addToSetSongID: String?

    /// The sky's seed: the same stars for everyone, every launch.
    private static let starSeed: UInt64 = 0x5354_4152_484F_5021

    var body: some View {
        let content = model.content(for: layout)
        ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
                sky(content)
                MapLayers(
                    model: model, layout: layout, content: content, undrawn: model.undrawn, held: model.held,
                    ring: keyboardFocused ? model.ring : nil, isLive: true, onAdd: onAdd,
                    onAddToSet: { addToSetSongID = $0 }
                )
                .modifier(TreeOpacity(model: model))
                hoverPill(content)
            }
            .frame(width: content.size.width, height: content.size.height, alignment: .topLeading)
            .simultaneousGesture(magnify)
            .scaleEffect(model.liveScale, anchor: model.liveAnchor)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(.mapSpokenAround(library.song(layout.focus?.songID ?? "")?.display.title ?? "")))
        }
        .scrollIndicators(.hidden)
        #if os(macOS)
        // Under the toolbar the sky blurs softly, as on the iPad, rather than stopping at the Mac's hard
        // band and rule (Mac gate).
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
        .focusable()
        .focused($keyboardFocused)
        .focusEffectDisabled()
        .onKeyPress(.upArrow) { model.moveRing(.up); return .handled }
        .onKeyPress(.downArrow) { model.moveRing(.down); return .handled }
        .onKeyPress(.leftArrow) { model.moveRing(.left); return .handled }
        .onKeyPress(.rightArrow) { model.moveRing(.right); return .handled }
        .onKeyPress(.return) { activateRing() }
        .onKeyPress(.space) { previewRing() }
        .onKeyPress(.escape) {
            guard model.ring != nil else { return .ignored }
            model.ring = nil
            return .handled
        }
        .onChange(of: model.ring) {
            app.mapRingSongID = ringSongID
        }
        // Space previews the ringed card only while the map has the keyboard.
        .onChange(of: keyboardFocused) {
            app.mapRingSongID = ringSongID
        }
        .onDisappear {
            app.mapRingSongID = nil
        }
        .onAppear {
            #if os(macOS)
            keyboardFocused = isShown
            #endif
        }
        #if DEBUG
        // `-StarhopMapHover "<from title text>,<to title text>"`: that line looks hovered, for the shots (no
        // pointer on the simulators).
        .task(id: layout.edges.count) { debugHover() }
        #endif
        .onChange(of: isShown) { _, shown in
            #if os(macOS)
            if shown { keyboardFocused = true }
            #endif
        }
        .confirmationDialog(
            Text(.commandAddToSet),
            isPresented: Binding(get: { addToSetSongID != nil }, set: { if !$0 { addToSetSongID = nil } }),
            titleVisibility: .visible, presenting: addToSetSongID
        ) { songID in
            Button {
                SongAddToSet.addToNewSet(songID, using: actions, gate: app.proGate)
            } label: {
                Text(.commandNewSet)
            }
            ForEach(library.setlists) { setlist in
                Button {
                    SongAddToSet.add(songID, to: setlist.id, using: actions)
                } label: {
                    Text(verbatim: setlist.name)
                }
            }
        }
    }

    // MARK: - Layers

    /// The sky: double tap fits. The stars draw over a clear layer that takes the taps.
    private func sky(_ content: MapContent) -> some View {
        Color.clear
            .frame(width: content.size.width, height: content.size.height)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { model.fit(animated: true) }
            .overlay(alignment: .topLeading) {
                StarField(
                    seed: Self.starSeed, size: content.size, origin: content.origin, world: model.world,
                    zoom: layout.metrics.zoom
                )
            }
    }

    /// The hovered line's label, where the layout puts it: on the line, in the largest style that touches no
    /// card, no "N more", no other line. A line with no such spot at this text size shows none.
    @ViewBuilder
    private func hoverPill(_ content: MapContent) -> some View {
        if let id = model.hoveredEdge, let edge = layout.edges.first(where: { $0.id == id }),
           let from = library.song(edge.fromSongID), let to = library.song(edge.toSongID),
           let label = layout.lineLabel(
               for: id, sizes: MapEdgeLabelSizing.sizes(
                   transition: edge.transition, from: from, to: to, ratingWidth: ratingWidth
               )
           ) {
            MapEdgePill(
                transition: edge.transition, from: from, to: to, style: label.style,
                size: CGSize(width: label.frame.width, height: label.frame.height), ratingWidth: ratingWidth
            )
            .position(x: label.frame.midX + content.origin.x, y: label.frame.midY + content.origin.y)
            .transition(.opacity)
        }
    }

    #if DEBUG
    private func debugHover() {
        guard let value = DebugFlags.string("StarhopMapHover") else { return }
        let parts = value.lowercased().split(separator: ",", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return }
        func title(_ id: String) -> String { library.song(id)?.display.title.lowercased() ?? "" }
        if let edge = layout.edges.first(where: { title($0.fromSongID).contains(parts[0]) && title($0.toSongID).contains(parts[1]) }) {
            model.hoveredEdge = edge.id
        }
    }
    #endif

    // MARK: - Pinch

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                model.pinchChanged(magnification: value.magnification, anchor: value.startAnchor)
            }
            .onEnded { _ in
                model.pinchEnded()
            }
    }

    // MARK: - Keyboard

    private var ringSongID: String? {
        guard keyboardFocused else { return nil }
        return model.ring.flatMap { layout.card(id: $0)?.songID }
    }

    private func activateRing() -> KeyPress.Result {
        guard let id = model.ring, let card = layout.card(id: id) else { return .ignored }
        model.tap(card, app: app)
        return .handled
    }

    private func previewRing() -> KeyPress.Result {
        guard let id = model.ring, let card = layout.card(id: id), let song = library.song(card.songID),
              player.canPlay(song) else { return .ignored }
        player.toggle(song)
        return .handled
    }
}

/// The tree's opacity (`MapModel.treeOpacity`), read here rather than in the canvas's body: a change then
/// redraws only this, not every card (on the simulator that was about 40ms a change, which held a jump's
/// first frames still and stalled its fade-in).
private struct TreeOpacity: ViewModifier {
    let model: MapModel

    func body(content: Content) -> some View {
        content.opacity(model.treeOpacity)
    }
}

/// The map's tree, back to front: the lines, the cards, the "N more" capsules, the empty sides and a lonely
/// song's ghost cards beside them, each placed in the scroll content's coordinates. Its pieces are the canvas's own children (no stack of their
/// own), so VoiceOver reads the cards in play order inside the canvas.
///
/// The canvas draws it live; a `MapGhost` draws a frozen copy of the old tree over the canvas while a jump
/// or a Reduce Motion refocus fades it (`isLive` false: nothing in it takes a touch or a pointer).
struct MapLayers: View {
    let model: MapModel
    let layout: MapLayout
    let content: MapContent
    /// Lines not drawn on yet.
    let undrawn: Set<String>
    /// Cards, "N more" slots and empty sides a two-step hop holds back (`MapModel.held`): drawn at 0 in
    /// place, then faded in.
    let held: Set<String>
    /// The card the keyboard ring is on, while the map has the keyboard.
    let ring: String?
    let isLive: Bool
    /// An empty side's add slot was tapped (`MapCanvas.onAdd`); nil in the ghost, which takes no touch.
    var onAdd: ((_ songID: String, _ side: MapLayout.Side) -> Void)?
    /// VoiceOver's "Add to Set" action on a card (the canvas lists the sets); nil in the ghost.
    var onAddToSet: ((_ songID: String) -> Void)?
    /// The ghost's hidden add slots, as they were when it was made; nil for the live map, whose slots follow
    /// `MapModel.edgeState`.
    var hiddenEmpties: Set<String>?

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(LibraryActions.self) private var actions
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.openURL) private var openURL

    var body: some View {
        ForEach(layout.edges) { edge in
            edgeView(edge)
                // A line takes the opacity of the card it reaches out to (m1-screens.md).
                .opacity(MapMetrics.opacity(atStep: edge.step))
                .transition(leaving)
        }
        ForEach(layout.cards) { card in
            cardView(card)
        }
        ForEach(layout.more) { slot in
            moreView(slot)
        }
        ForEach(layout.empties) { slot in
            let isHeld = held.contains(MapModel.heldKey(empty: slot))
            MapWholeSlot(model: model, id: slot.id, frozen: hiddenEmpties) {
                emptyView(slot)
                    .opacity(isHeld ? 0 : 1)
            }
            .transition(isHeld ? .identity : .opacity)
        }
        // A lonely song's ghost cards, beside its add slots: shown only whole, as the slots are.
        ForEach(layout.suggestions) { suggestion in
            let isHeld = held.contains(suggestion.id)
            MapWholeSlot(model: model, id: suggestion.id, frozen: hiddenEmpties) {
                suggestionView(suggestion)
                    .opacity(isHeld ? 0 : 1)
            }
            .transition(isHeld ? .identity : .opacity)
        }
    }

    private func edgeView(_ edge: MapLayout.Edge) -> some View {
        MapEdgeView(
            edge: edge, axis: layout.axis, origin: content.origin, zoom: layout.metrics.zoom,
            // A song played in another key for this hop arrives (or leaves) in that key's colour.
            fromKey: edge.edge.fromPlayedKey ?? library.song(edge.fromSongID)?.effectiveKey,
            toKey: edge.edge.toPlayedKey ?? library.song(edge.toSongID)?.effectiveKey,
            isDrawn: !undrawn.contains(edge.id),
            isHovered: isLive && model.hoveredEdge == edge.id,
            onHover: { inside in
                guard isLive else { return }
                if inside {
                    model.hoveredEdge = edge.id
                } else if model.hoveredEdge == edge.id {
                    model.hoveredEdge = nil
                }
            }
        )
    }

    @ViewBuilder
    private func cardView(_ card: MapLayout.Card) -> some View {
        if let song = library.song(card.songID) {
            let playing = player.isPlaying(song.id)
            let isHeld = held.contains(card.id)
            SongCard(
                card: card, song: song, metrics: model.baseMetrics, axis: layout.axis,
                nodeDetailSize: model.nodeDetailSize,
                heroTitleLines: model.heroTitleLines(song.id, zoom: layout.metrics.zoom),
                zoom: layout.metrics.zoom, scale: layout.metrics.zoom,
                size: CGSize(width: card.frame.width, height: card.frame.height), focusAmount: card.isFocus ? 1 : 0,
                isPlaying: playing, isRinged: ring == card.id
            )
            .contentShape(RoundedRectangle(cornerRadius: (card.isFocus ? 24 : 16) * layout.metrics.zoom, style: .continuous))
            .onTapGesture { model.tap(card, app: app) }
            .contextMenu { cardMenu(card, song) }
            .accessibilityElement(children: .ignore)
            // The ghost is hidden from VoiceOver, so its cards skip the work of their labels.
            .accessibilityLabel(Text(verbatim: isLive ? label(card, song: song, isPlaying: playing) : ""))
            // Voice Control answers to the card's title, not its whole spoken line.
            .accessibilityInputLabels([Text(verbatim: song.display.title)])
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.tap(card, app: app) }
            .accessibilityAction(named: Text(player.toggleLabel(for: song, playing: playing))) { player.toggle(song) }
            .accessibilityAction(named: Text(.mapShowSong)) { app.showSong(song.id) }
            // The context menu's other items, as actions: Edit Transition, Add Next…, Add Before…, Add to Set.
            .accessibilityActions { cardActions(card, song) }
            .accessibilitySortPriority(priority(side: card.side, step: card.step, frame: card.frame))
            .animation(Motion.standard, value: playing)
            .opacity(isHeld ? 0 : 1)
            .allowsHitTesting(isLive && !isHeld)
            // Before the position, so a leaver shrinks about its own centre.
            .transition(isHeld ? heldArrival(arriving) : arriving)
            .position(x: card.frame.midX + content.origin.x, y: card.frame.midY + content.origin.y)
        }
    }

    /// A card's context menu (m1-screens.md, Context menus). A node card: Play Preview, Show Song, Edit
    /// Transition (the one joining it to its parent), Add Next…, Add to Set, Open in Apple Music. The focus
    /// card: the same without Edit Transition, with Add Before… after Add Next….
    @ViewBuilder
    private func cardMenu(_ card: MapLayout.Card, _ song: Song) -> some View {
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
            app.showSong(song.id)
        } label: {
            Label { Text(.mapShowSong) } icon: { Image(systemName: "music.note") }
        }
        if !card.isFocus, let transitionID = card.edge?.transition.id {
            Button {
                app.editTransition(transitionID)
            } label: {
                Label { Text(.commandEditTransition) } icon: { Image(systemName: "pencil") }
            }
        }
        Button {
            app.requestPicker(.next(from: song.id))
        } label: {
            Label { Text(.commandAddNext) } icon: { Image(systemName: "plus") }
        }
        if card.isFocus {
            Button {
                app.requestPicker(.before(to: song.id))
            } label: {
                Label { Text(.commandAddBefore) } icon: { Image(systemName: "plus") }
            }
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

    /// The menu's items VoiceOver can't reach through the default action, as named actions.
    @ViewBuilder
    private func cardActions(_ card: MapLayout.Card, _ song: Song) -> some View {
        if !card.isFocus, let transitionID = card.edge?.transition.id {
            Button { app.editTransition(transitionID) } label: { Text(.commandEditTransition) }
        }
        Button { app.requestPicker(.next(from: song.id)) } label: { Text(.commandAddNext) }
        if card.isFocus {
            Button { app.requestPicker(.before(to: song.id)) } label: { Text(.commandAddBefore) }
        }
        Button { onAddToSet?(song.id) } label: { Text(.commandAddToSet) }
    }

    private func moreView(_ slot: MapLayout.More) -> some View {
        let z = layout.metrics.zoom
        let isHeld = held.contains(slot.id)
        let alignment: Alignment = layout.axis == .vertical ? .center : (slot.side == .before ? .trailing : .leading)
        return Button {
            model.expand(slot.parentKey)
        } label: {
            Text(.mapMoreCount(slot.count))
                .font(.system(size: 13 * z, weight: .semibold))
                .foregroundStyle(Color.ink2)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 12 * z)
                .frame(height: 28 * z)
                .background(Color.surface2, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .frame(width: slot.frame.width, height: slot.frame.height, alignment: alignment)
        .accessibilitySortPriority(priority(side: slot.side, step: slot.step, frame: slot.frame))
        .opacity(isHeld ? 0 : 1)
        .allowsHitTesting(isLive && !isHeld)
        .transition(isHeld ? heldArrival(arriving) : arriving)
        .position(x: slot.frame.midX + content.origin.x, y: slot.frame.midY + content.origin.y)
    }

    /// An empty side: "Add Next…" or "Add Before…" in a dashed slot where the first card would land, with no
    /// line to it (m1-screens.md, Empty side). It says the same when the library has no transitions at all.
    private func emptyView(_ slot: MapLayout.EmptySlot) -> some View {
        let focus = layout.focus?.songID
        return MapAddSlot(
            side: slot.side, zoom: layout.metrics.zoom,
            size: CGSize(width: slot.frame.width, height: slot.frame.height), isLive: isLive && onAdd != nil
        ) {
            if let focus { onAdd?(focus, slot.side) }
        }
        .accessibilitySortPriority(priority(side: slot.side, step: 1, frame: slot.frame))
        .position(x: slot.frame.midX + content.origin.x, y: slot.frame.midY + content.origin.y)
    }

    /// A ghost card (docs/design/usability-1.md, 7): a song the mix check suggests beside an empty side's
    /// slot, with its verdict on the pair in the side's direction (the focus into it after, it into the
    /// focus before). A tap saves the transition and opens it; its menu also has the song's preview and
    /// page. VoiceOver reads it after the slot, as a suggestion: "Suggested next: Ritual by Tiësto. Should
    /// work. …", with a hint that it saves the transition.
    @ViewBuilder
    private func suggestionView(_ suggestion: MapLayout.Suggestion) -> some View {
        if let focusID = layout.focus?.songID, let focus = library.song(focusID), let song = library.song(suggestion.songID) {
            let after = suggestion.side == .after
            let result = MixCheck.check(from: after ? focus : song, to: after ? song : focus, context: library.mixContext)
            let playing = player.isPlaying(song.id)
            MapSuggestionCard(
                song: song, result: result, axis: layout.axis, nodeArt: model.baseMetrics.nodeArt,
                detailSize: model.nodeDetailSize, zoom: layout.metrics.zoom,
                size: CGSize(width: suggestion.frame.width, height: suggestion.frame.height), isLive: isLive
            ) {
                startTransition(suggestion)
            }
            .contextMenu {
                Button {
                    startTransition(suggestion)
                } label: {
                    Label { Text(.mapSuggestionSave) } icon: { Image(systemName: "plus") }
                }
                Button {
                    player.toggle(song)
                } label: {
                    Label {
                        Text(player.toggleLabel(for: song, playing: playing))
                    } icon: {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                    }
                }
                .disabled(!player.canPlay(song))
                Button {
                    app.showSong(song.id)
                } label: {
                    Label { Text(.mapShowSong) } icon: { Image(systemName: "music.note") }
                }
            }
            .accessibilityLabel(Text(verbatim: isLive ? MapText.suggestionLabel(song, side: suggestion.side, result: result) : ""))
            .accessibilityInputLabels([Text(verbatim: song.display.title)])
            .accessibilityHint(Text(.mapSuggestionHint))
            .accessibilityAction(named: Text(player.toggleLabel(for: song, playing: playing))) { player.toggle(song) }
            .accessibilityAction(named: Text(.mapShowSong)) { app.showSong(song.id) }
            .accessibilityIdentifier(suggestion.id)
            // After the slot it stands beside: past it on the after side, before it on the before side.
            .accessibilitySortPriority(priority(side: suggestion.side, step: 2, frame: suggestion.frame))
            .position(x: suggestion.frame.midX + content.origin.x, y: suggestion.frame.midY + content.origin.y)
        }
    }

    /// A ghost card was tapped: the transition is saved (or found, when the pair already is one) and opens,
    /// as a pick in the Song Picker's Add Next… or Add Before… does (`PickerHost`): a sheet on iPhone, the
    /// inspector on iPad and the Mac. The song now has a transition, so the ghosts go and its card comes in.
    private func startTransition(_ suggestion: MapLayout.Suggestion) {
        guard isLive, let focus = layout.focus?.songID else { return }
        let after = suggestion.side == .after
        let from = after ? focus : suggestion.songID, to = after ? suggestion.songID : focus
        // A new transition, so the free plan's 20 may be full (the plans sheet comes up instead).
        guard app.proGate.allowsTransition(from: from, to: to),
              let transition = actions.addTransition(from: from, to: to) else { return }
        app.editTransition(transition.id)
    }

    // MARK: - Transitions

    /// New cards fade in, travelling with the sky during a hop.
    private var arriving: AnyTransition {
        let shift = model.hopShift
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: -shift.width, y: -shift.height)),
            removal: .opacity.combined(with: .scale(scale: 0.96)).combined(with: .offset(shift))
        )
    }

    /// A held arrival comes in where it'll be, at 0, with no travel (its opacity fades in once it's let
    /// go); it leaves as `arriving` does.
    private func heldArrival(_ arriving: AnyTransition) -> AnyTransition {
        .asymmetric(insertion: .identity, removal: arriving)
    }

    /// Lines that leave fade with the sky; new ones are drawn on afterwards.
    private var leaving: AnyTransition {
        .asymmetric(insertion: .identity, removal: .opacity.combined(with: .offset(model.hopShift)))
    }

    // MARK: - VoiceOver

    private func label(_ card: MapLayout.Card, song: Song, isPlaying: Bool) -> String {
        guard !card.isFocus else { return MapText.focusLabel(song, isPlaying: isPlaying) }
        let base = MapText.nodeLabel(
            card, song: song, parent: card.parentSongID.flatMap { library.song($0) },
            from: card.edge.flatMap { library.song($0.from) }, to: card.edge.flatMap { library.song($0.to) },
            isPlaying: isPlaying
        )
        // A hop that plays this song in another key says so (desk 2026-11-17-keys).
        if let edge = card.edge, edge.to == card.songID, let key = edge.toPlayedKey, key != song.effectiveKey {
            return base + ". " + String(localized: .mapSpokenPlayedIn(KeyName.accessibilityLabel(key)))
        }
        return base
    }

    /// Play order: before step 4 to before step 1, the focus, after step 1 to after step 4; across each
    /// step in breadth order. A higher priority is read first.
    private func priority(side: MapLayout.Side, step: Int, frame: MapRect) -> Double {
        let steps = Double(layout.metrics.steps)
        let rank: Double = switch side {
        case .before: steps - Double(step)
        case .focus: steps
        case .after: steps + Double(step)
        }
        let breadth = layout.axis == .horizontal ? frame.midY : frame.midX
        return -(rank * 1_000_000 + breadth)
    }
}

/// An empty side's add slot, or a ghost card beside it, while it's whole on screen (art director, M1
/// re-gate: a dashed sliver under the sidebar read as broken). It shows only while all of it is inside the visible map and clear of the fade
/// (`MapModel.edgeState`), fades out with `Motion.standard` when a pan or a camera move would leave part of
/// it hidden, and back in once it's whole again; gone, it takes no tap and VoiceOver doesn't meet it (the
/// focus card's Add Next… and Add Before… actions still reach it). It reads the model itself, so a slot
/// flipping redraws only this, not the canvas.
private struct MapWholeSlot<Content: View>: View {
    let model: MapModel
    let id: String
    /// The ghost's hidden slots; nil for the live map.
    let frozen: Set<String>?
    let content: Content

    init(model: MapModel, id: String, frozen: Set<String>?, @ViewBuilder content: () -> Content) {
        self.model = model
        self.id = id
        self.frozen = frozen
        self.content = content()
    }

    var body: some View {
        if !(frozen ?? model.edgeState.hiddenEmpties).contains(id) {
            content
                .transition(.opacity)
        }
    }
}

/// The tree's mask (m1-screens.md, the edge fade; art director, M1 re-gate): its content fades to nothing
/// over `MapDevice.edgeFade` at the leading, trailing and bottom edges of the visible map, but only where
/// the tree runs on past that edge (`MapModel.edgeState`): a tree that fits is crisp with no fade, and one
/// that doesn't trails off only where it continues. Each edge's fade grows from nothing to its full width,
/// or back, with `Motion.standard`. On iPad and the Mac the leading and trailing edges are the visible
/// map's (the floating sidebar's edge, the inspector's), with nothing under the panel; on iPhone, the
/// screen's. The top has the toolbar's own scroll edge effect. It reads the model itself, so an edge
/// flipping redraws only the mask.
struct MapTreeFade: View {
    let model: MapModel

    var body: some View {
        let frame = model.fadeFrame
        let fades = model.edgeState.fades
        let width = frame.width
        HStack(spacing: 0) {
            Color.clear
                .frame(width: frame.fade.minX)
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: fades.leading ? width : 0)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: fades.trailing ? width : 0)
            Color.clear
                .frame(width: max(0, model.viewport.size.width - frame.fade.maxX))
        }
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: fades.bottom ? width : 0)
            }
        }
    }
}

/// An empty side's slot (m1-screens.md, Empty side): a node card's size, radius 16, no fill, a 1.5pt `ink3`
/// stroke dashed [5, 4], and in the middle a gold `plus` and "Add Next…" or "Add Before…" in `ink2`. With a
/// pointer over it, the stroke turns `ink2` and it fills `surface1` at 50%. Fixed sizes scaled by the zoom,
/// as the cards are.
private struct MapAddSlot: View {
    let side: MapLayout.Side
    let zoom: CGFloat
    let size: CGSize
    /// False in the ghost: it takes no touch or pointer.
    let isLive: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        let z = zoom
        let shape = RoundedRectangle(cornerRadius: 16 * z, style: .continuous)
        Button(action: action) {
            HStack(spacing: 6 * z) {
                Image(systemName: "plus")
                    .font(.system(size: 15 * z, weight: .semibold))
                    .foregroundStyle(Color.goldText)
                    .accessibilityHidden(true)
                Text(side == .before ? .mapAddBefore : .mapAddNext)
                    .font(.system(size: 15 * z, weight: .semibold))
                    .foregroundStyle(Color.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 10 * z)
            .frame(width: size.width, height: size.height)
            .background(Color.surface1.opacity(isHovering ? 0.5 : 0), in: shape)
            .overlay {
                shape.strokeBorder(
                    isHovering ? Color.ink2 : Color.ink3,
                    style: StrokeStyle(lineWidth: 1.5 * z, dash: [5 * z, 4 * z])
                )
            }
            .contentShape(shape)
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { isHovering = isLive && $0 }
        .animation(Motion.standard, value: isHovering)
        .allowsHitTesting(isLive)
    }
}

/// The old tree, frozen where it was on screen, fading out over the canvas (`MapModel.jump`). It fades
/// itself over `ghost.fade` from `ghost.startOpacity`, starting the moment after it's first drawn, so it's
/// seen as it was first however long that frame took, then tells the model it can go (`ghostFaded`). It
/// never takes a touch and VoiceOver never meets it.
struct MapGhostView: View {
    let model: MapModel
    let ghost: MapGhost

    @State private var isFading = false

    var body: some View {
        // On a clear layer the size of the canvas, so the copy's own size never reaches the layout.
        Color.clear
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    MapLayers(
                        model: model, layout: ghost.layout, content: ghost.content, undrawn: ghost.undrawn,
                        held: ghost.held, ring: nil, isLive: false, hiddenEmpties: ghost.hiddenEmpties
                    )
                }
                .frame(width: ghost.content.size.width, height: ghost.content.size.height, alignment: .topLeading)
                .offset(x: -ghost.offset.x, y: -ghost.offset.y)
            }
            .clipped()
            .opacity(isFading ? 0 : ghost.startOpacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task {
                let id = ghost.id
                withAnimation(ghost.isJump ? .easeInOut(duration: ghost.fade) : .easeIn(duration: ghost.fade)) {
                    isFading = true
                } completion: { [model] in
                    model.ghostFaded(id)
                }
            }
    }
}
