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

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.openURL) private var openURL
    @FocusState private var keyboardFocused: Bool

    /// The sky's seed: the same stars for everyone, every launch.
    private static let starSeed: UInt64 = 0x5354_4152_484F_5021

    var body: some View {
        let content = model.content(for: layout)
        ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
                sky(content)
                ForEach(layout.edges) { edge in
                    edgeView(edge, content: content)
                        .transition(leaving)
                }
                ForEach(layout.cards) { card in
                    cardView(card, content: content)
                }
                ForEach(layout.more) { slot in
                    moreView(slot, content: content)
                }
                ForEach(layout.empties) { slot in
                    emptyView(slot, content: content)
                        .transition(.opacity)
                }
                hoverPill(content)
            }
            .frame(width: content.size.width, height: content.size.height, alignment: .topLeading)
            .simultaneousGesture(magnify)
            .scaleEffect(model.liveScale, anchor: model.liveAnchor)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(.mapSpokenAround(library.song(layout.focus?.songID ?? "")?.display.title ?? "")))
        }
        .scrollIndicators(.hidden)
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
        .opacity(model.canvasOpacity)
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
            keyboardFocused = true
            #endif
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

    private func edgeView(_ edge: MapLayout.Edge, content: MapContent) -> some View {
        MapEdgeView(
            edge: edge, axis: layout.axis, origin: content.origin, zoom: layout.metrics.zoom,
            fromKey: library.song(edge.fromSongID)?.effectiveKey,
            toKey: library.song(edge.toSongID)?.effectiveKey,
            isDrawn: !model.undrawn.contains(edge.id),
            isHovered: model.hoveredEdge == edge.id,
            onHover: { inside in
                if inside {
                    model.hoveredEdge = edge.id
                } else if model.hoveredEdge == edge.id {
                    model.hoveredEdge = nil
                }
            }
        )
    }

    @ViewBuilder
    private func cardView(_ card: MapLayout.Card, content: MapContent) -> some View {
        if let song = library.song(card.songID) {
            let playing = player.isPlaying(song.id)
            SongCard(
                card: card, song: song, metrics: model.baseMetrics, axis: layout.axis,
                nodeDetailSize: model.nodeDetailSize, zoom: layout.metrics.zoom, scale: layout.metrics.zoom,
                size: CGSize(width: card.frame.width, height: card.frame.height), focusAmount: card.isFocus ? 1 : 0,
                isPlaying: playing, isRinged: keyboardFocused && model.ring == card.id
            )
            .contentShape(RoundedRectangle(cornerRadius: (card.isFocus ? 24 : 16) * layout.metrics.zoom, style: .continuous))
            .onTapGesture { model.tap(card, app: app) }
            .contextMenu { cardMenu(song) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: label(card, song: song, isPlaying: playing)))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.tap(card, app: app) }
            .accessibilityAction(named: Text(playing ? .commandPausePreview : .commandPlayPreview)) { player.toggle(song) }
            .accessibilityAction(named: Text(.mapShowSong)) { app.showSong(song.id) }
            .accessibilitySortPriority(priority(side: card.side, step: card.step, frame: card.frame))
            .animation(Motion.standard, value: playing)
            // Before the position, so a leaver shrinks about its own centre.
            .transition(arriving)
            .position(x: card.frame.midX + content.origin.x, y: card.frame.midY + content.origin.y)
        }
    }

    @ViewBuilder
    private func cardMenu(_ song: Song) -> some View {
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
            app.showSong(song.id)
        } label: {
            Label { Text(.mapShowSong) } icon: { Image(systemName: "music.note") }
        }
        if let url = song.appleMusicURL {
            Button {
                openURL(url)
            } label: {
                Label { Text(.commandOpenInAppleMusic) } icon: { Image(systemName: "arrow.up.forward.app") }
            }
        }
    }

    private func moreView(_ slot: MapLayout.More, content: MapContent) -> some View {
        let z = layout.metrics.zoom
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
        .transition(arriving)
        .position(x: slot.frame.midX + content.origin.x, y: slot.frame.midY + content.origin.y)
    }

    private func emptyView(_ slot: MapLayout.EmptySlot, content: MapContent) -> some View {
        let z = layout.metrics.zoom
        let text: LocalizedStringResource = switch (slot.reason, slot.side) {
        case (.noTransitions, _): .mapSideNothingSaved
        case (_, .before): .mapSideNothingBefore
        default: .mapSideNothingAfter
        }
        // Left to right the slot is as long as its text (MapModel measures it), so keep it on one line.
        return Text(text)
            .font(.system(size: 14 * z))
            .foregroundStyle(Color.ink2)
            .multilineTextAlignment(.center)
            .lineLimit(layout.axis == .horizontal ? 1 : nil)
            .fixedSize(horizontal: layout.axis == .horizontal, vertical: false)
            .frame(width: slot.frame.width, height: slot.frame.height)
            .accessibilitySortPriority(priority(side: slot.side, step: 1, frame: slot.frame))
            .position(x: slot.frame.midX + content.origin.x, y: slot.frame.midY + content.origin.y)
    }

    @ViewBuilder
    private func hoverPill(_ content: MapContent) -> some View {
        if let id = model.hoveredEdge, let edge = layout.edges.first(where: { $0.id == id }),
           let from = library.song(edge.fromSongID), let to = library.song(edge.toSongID) {
            let middle = edge.point(at: 0.5)
            MapEdgePill(transition: edge.transition, from: from, to: to)
                .position(x: middle.x + content.origin.x, y: middle.y + content.origin.y)
                .transition(.opacity)
        }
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

    /// Lines that leave fade with the sky; new ones are drawn on afterwards.
    private var leaving: AnyTransition {
        .asymmetric(insertion: .identity, removal: .opacity.combined(with: .offset(model.hopShift)))
    }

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
              song.hasPreview else { return .ignored }
        player.toggle(song)
        return .handled
    }

    // MARK: - VoiceOver

    private func label(_ card: MapLayout.Card, song: Song, isPlaying: Bool) -> String {
        guard !card.isFocus else { return MapText.focusLabel(song, isPlaying: isPlaying) }
        return MapText.nodeLabel(
            card, song: song, parent: card.parentSongID.flatMap { library.song($0) },
            from: card.edge.flatMap { library.song($0.from) }, to: card.edge.flatMap { library.song($0.to) },
            isPlaying: isPlaying
        )
    }

    /// Play order: before step 2, before step 1, the focus, after step 1, after step 2; across each step in
    /// breadth order. A higher priority is read first.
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
