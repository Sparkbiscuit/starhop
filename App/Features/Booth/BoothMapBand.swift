import StarhopCore
import SwiftUI

/// The top of Booth's cue sheet (docs/design/booth.md, v3). The chart is built when its inputs change.
/// The gold hop is a separate drawing over it, so the fader never invalidates the chart during a drag.
struct BoothMapBand: View {
    let night: BoothNight
    let plan: BoothPlan
    let motion: BoothFaderMotion
    let size: CGSize

    @Environment(LibraryModel.self) private var library
    @Environment(BoothModel.self) private var booth
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A name on the band: 13pt medium, growing with `.footnote` to 26 (docs/design/map-larger-text.md).
    @ScaledMetric(relativeTo: .footnote) private var nameScaled: CGFloat = 13
    /// The request mark over a star: 10pt, growing with `.caption2` to 20.
    @ScaledMetric(relativeTo: .caption2) private var markScaled: CGFloat = 10
    @State private var chart: Chart?

    /// A name's default size, and the most it grows: twice that.
    static let nameSize: CGFloat = 13
    static let markSize: CGFloat = 10

    private struct Input: Equatable {
        let night: BoothNight
        let plan: BoothPlan
        let revision: Int
        let size: CGSize
        let highContrast: Bool
        let nameSize: CGFloat
        let markSize: CGFloat
    }

    var body: some View {
        let input = Input(
            night: night, plan: plan, revision: library.revision, size: size, highContrast: contrast == .increased,
            nameSize: min(nameScaled, 2 * Self.nameSize), markSize: min(markScaled, 2 * Self.markSize)
        )
        ZStack {
            if let chart {
                chartView(chart)
                    .id(chart.now)
                    .transition(cameraTransition)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .mask(alignment: .top) {
            VStack(spacing: 0) {
                Color.white
                LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 60)
            }
        }
        .onChange(of: input, initial: true) { _, input in
            let next = makeChart(input)
            let moved = chart != nil && chart?.now != next?.now
            let animation: Animation? = moved && !reduceMotion ? .spring(response: 0.4, dampingFraction: 0.85) : nil
            withAnimation(animation) { chart = next }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var cameraTransition: AnyTransition {
        guard !reduceMotion else { return .identity }
        // One hop separates the two frames. Move the incoming frame from where the next star was.
        let step = booth.lastMove == .forward ? 1.0 : -1.0
        let dx = size.width * 140 / 402 * step
        let dy = size.height * 54 / 270 * step
        return .asymmetric(
            insertion: .offset(x: dx, y: -dy).combined(with: .opacity),
            removal: .offset(x: -dx, y: dy).combined(with: .opacity)
        )
    }

    private func chartView(_ chart: Chart) -> some View {
        Canvas { context, _ in
            StarMapRenderer.draw(chart.scene, in: &context)
            for index in chart.requestStops {
                let point = chart.scene.positions[index]
                if let mark = context.resolveSymbol(id: RequestStop(index: index)) {
                    context.draw(mark, at: CGPoint(x: point.x, y: point.y - Self.markLift(chart.markSize)))
                }
            }
        } symbols: {
            ForEach(chart.scene.labels, id: \.symbolID) { label in
                if let text = label.spot.text {
                    // A grown name: as measured, on one line or two, never cut (docs/design/map-larger-text.md).
                    Text(verbatim: text)
                        .font(.system(size: chart.nameSize, weight: .medium))
                        .foregroundStyle(Color.boothInk2)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .fixedSize()
                        // Its shadow grows with it, as the map's names' do: 2pt, at most 4.
                        .shadow(color: .nightNavy, radius: min(2 * chart.nameSize / Self.nameSize, 4))
                        .tag(StarMapSymbol.label(label.index))
                } else {
                    Text(verbatim: chart.titles[label.index] ?? "")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.boothInk2)
                        .lineLimit(1)
                        .frame(maxWidth: label.spot.size.width)
                        .shadow(color: .nightNavy, radius: 2)
                        .tag(StarMapSymbol.label(label.index))
                }
            }
            ForEach(chart.requestStops, id: \.requestSymbolID) { index in
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    .font(.booth(chart.markSize, weight: .semibold))
                    .foregroundStyle(Color.boothInk2)
                    .tag(RequestStop(index: index))
            }
        }
        .drawingGroup()
        .overlay {
            if let hop = chart.hop {
                BoothMapHopLayer(curve: hop, motion: motion, highContrast: chart.scene.highContrast)
            }
        }
    }

    private struct RequestStop: Hashable { let index: Int }

    /// How far above its star a request mark's middle sits: 19pt for the 10pt mark, more for a bigger one.
    private static func markLift(_ markSize: CGFloat) -> CGFloat {
        9 + markSize
    }

    private struct Chart {
        let now: BoothNight.Played
        let scene: StarMapScene
        let titles: [Int: String]
        let requestStops: [Int]
        let hop: StarMapGeometry.Curve?
        let nameSize: CGFloat
        let markSize: CGFloat
    }

    private func makeChart(_ input: Input) -> Chart? {
        guard let now = input.night.now else { return nil }
        var scene = StarMapScene()
        scene.size = input.size
        scene.visible = CGRect(origin: .zero, size: input.size)
        scene.highContrast = input.highContrast
        var titles: [Int: String] = [:]
        let sx = input.size.width / 402
        let sy = input.size.height / 270
        let hasPick = input.night.upNext != nil
        let nowY = hasPick ? 158.0 : 166.0

        // The camera keeps Now low and leading, with room for the next hop above and to its right.
        // The visible neighbourhood is bounded independently of the size of the library.
        func add(_ id: String, x: Double, y: Double, links: Int, key played: MusicalKey? = nil) -> Int {
            let i = scene.looks.count
            let key = played ?? library.song(id)?.effectiveKey
            scene.positions.append(MapPoint(x: x * sx, y: y * sy))
            scene.looks.append(StarLook(
                id: id, links: links, magnitude: StarMagnitude(links: links), key: key,
                camelot: key.map(Camelot.toCamelot), base: key.map(KeyPalette.base) ?? .ink3,
                glow: key.map { KeyPalette.color($0, scheme: .dark) } ?? .ink3
            ))
            return i
        }

        func line(from: Int, to: Int, link: BoothPlan.Link?, style: LineLook.Style, alpha: Double) {
            let a = scene.looks[from], b = scene.looks[to]
            scene.lines.append(LineLook(
                id: link?.id ?? "\(from)-\(to)", from: from, to: to,
                fromColor: link?.nowKey.map(KeyPalette.base) ?? a.base,
                toColor: link?.nextKey.map(KeyPalette.base) ?? b.base,
                fromKey: a.camelot, toKey: b.camelot, rating: link?.rating.value ?? 0, style: style
            ))
            scene.lineAlpha.append(alpha)
            scene.lineWidths.append(alpha > 0.5 ? 2.4 : style == .dashed ? 1.2 : 1.6)
        }

        // Now's name goes under its star, the next star's over it (docs/design/booth.md, v3). A name under a
        // star that would reach the band's last 12pt, over the cue sheet's type, goes over its star instead.
        // Grown names (docs/design/map-larger-text.md) are wider, and take two lines before they'd be cut; one
        // that won't go in two isn't drawn.
        let grown = input.nameSize > Self.nameSize
        var requestStops: [Int] = []
        func label(_ index: Int, title: String, below: Bool) {
            let point = scene.positions[index]
            let room = max(0, 2 * min(point.x - 4, input.size.width - point.x - 4))
            var width = min(190, room)
            var height = 16.0
            var text: String?
            if grown {
                let font = StarMapFont.systemFont(ofSize: input.nameSize, weight: .medium)
                func measure(_ string: String) -> Double {
                    let w = NSAttributedString(string: string, attributes: [.font: font])
                        .boundingRect(
                            with: CGSize(width: Double.greatestFiniteMagnitude, height: .greatestFiniteMagnitude),
                            options: [.usesLineFragmentOrigin], context: nil
                        )
                        .width
                    return Double(ceil(w) + 1)
                }
                let widest = min(190 * input.nameSize / Self.nameSize, room)
                guard let set = NetworkLabels.lines(title, width: widest, measure: measure) else { return }
                width = set.width
                height = ceil(Double(set.lines.count) * StarMapFont.lineHeight(font))
                text = set.lines.joined(separator: "\n")
            }
            // Over the star: its foot 14pt over the star's middle, or over the request mark when there's one.
            let isRequest = requestStops.contains(index)
            let overFoot = isRequest ? Self.markLift(input.markSize) + input.markSize * 0.6 + 2 : 14
            let under = 17.0
            let goesOver = !below || point.y + under + height > input.size.height - 12
            scene.labels.append(.init(
                index: index,
                spot: LabelSpot(
                    offset: CGPoint(x: -width / 2, y: goesOver ? -overFoot - height : under),
                    size: CGSize(width: width, height: height), alignment: .center, text: text
                ),
                alpha: 1
            ))
            titles[index] = title
        }

        let trail = Array(input.night.played.suffix(4))
        for (index, entry) in trail.enumerated() {
            let back = trail.count - 1 - index
            let edge = index > 0 ? library.graph.bestEdge(from: trail[index - 1].songID, to: entry.songID) : nil
            let x = 150 - Double(back) * (hasPick ? 98 : 140)
            let y = nowY + Double(back) * (hasPick ? 38 : 54)
            let star = add(entry.songID, x: x, y: y, links: back == 0 ? 3 : 1, key: edge?.toPlayedKey)
            scene.route.append(star)
            if entry.wasRequest { requestStops.append(star) }
            if index > 0, edge == nil { scene.routeDashedHops.insert(index - 1) }
        }
        scene.routeProgress = Double(trail.count - 1)
        let current = trail.count - 1
        if let song = library.song(now.songID) { label(current, title: song.display.title, below: true) }

        var nextIndex: Int?
        if let next = input.night.upNext, let song = library.song(next.songID) {
            let star = add(song.id, x: 290, y: 104, links: 2, key: input.plan.upNextLink?.nextKey)
            line(from: current, to: star, link: input.plan.upNextLink, style: .solid, alpha: 0.9)
            label(star, title: song.display.title, below: false)
            nextIndex = star
        }

        var options: [(id: String, link: BoothPlan.Link?, guessed: Bool)] = []
        if let set = input.plan.setNext { options.append((set.songID, set.link, false)) }
        options += input.plan.proven.prefix(4).map { ($0.songID, $0, false) }
        options += booth.couldWork(input.plan).prefix(BoothPlan.couldWorkLimit).map { ($0.songID, nil, true) }
        var seen = Set([now.songID, input.night.upNext?.songID].compactMap { $0 })
        let slots = hasPick
            ? [MapPoint(x: 262, y: 226), MapPoint(x: 360, y: 168), MapPoint(x: 96, y: 92),
               MapPoint(x: 206, y: 54), MapPoint(x: 20, y: 118), MapPoint(x: 345, y: 53),
               MapPoint(x: 302, y: 194), MapPoint(x: 113, y: 51)]
            : [MapPoint(x: 260, y: 202), MapPoint(x: 280, y: 132), MapPoint(x: 212, y: 96),
               MapPoint(x: 340, y: 192), MapPoint(x: 26, y: 128), MapPoint(x: 350, y: 58),
               MapPoint(x: 310, y: 95), MapPoint(x: 130, y: 72)]
        for (option, slot) in zip(options.filter { seen.insert($0.id).inserted }, slots) {
            let star = add(option.id, x: slot.x, y: slot.y, links: 1, key: option.link?.nextKey)
            line(from: current, to: star, link: option.link, style: option.guessed ? .dashed : .solid, alpha: 0.32)
        }

        // Distant stars are real songs too. Pick a small stable sample and keep its coordinates on a mix.
        seen.formUnion(trail.map(\.songID))
        var seed: UInt64 = 20261130
        func fraction() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        for song in library.songs.lazy.filter({ !$0.isDeleted && !seen.contains($0.id) }).prefix(46) {
            _ = add(song.id, x: fraction() * 402, y: 30 + fraction() * 220, links: 0)
        }

        let count = scene.looks.count
        scene.starScale = 0.85
        scene.starAlpha = Array(repeating: 1, count: count)
        scene.glow = Array(repeating: 1.25, count: count)
        scene.scale = Array(repeating: 1, count: count)
        scene.spikes = Array(repeating: 0, count: count)
        scene.ringSelected = Array(repeating: 0, count: count)
        scene.ringSelected[current] = 1
        scene.ringHover = Array(repeating: 0, count: count)
        scene.appear = Array(repeating: 1, count: count)
        scene.wheelness = Array(repeating: 0, count: count)

        let hop = nextIndex.flatMap { next in
            StarMapGeometry.constellationCurve(
                a: scene.positions[current], b: scene.positions[next],
                ra: scene.looks[current].magnitude.coreDiameter / 2 * scene.starScale,
                rb: scene.looks[next].magnitude.coreDiameter / 2 * scene.starScale
            )
        }
        return Chart(
            now: now, scene: scene, titles: titles, requestStops: requestStops, hop: hop, nameSize: input.nameSize,
            markSize: input.markSize
        )
    }
}

/// The gold overlay for one hop, the only drawing in the band that observes the fader's position.
private struct BoothMapHopLayer: View {
    let curve: StarMapGeometry.Curve
    let motion: BoothFaderMotion
    let highContrast: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            MixedInHop(curve: curve, drawn: 1, highContrast: highContrast)
                .opacity(motion.progress)
        } else {
            MixedInHop(curve: curve, drawn: motion.progress, highContrast: highContrast)
        }
    }
}

/// The fraction of the planned map line drawn in gold (docs/design/booth.md, v3.1).
private struct MixedInHop: View, Animatable {
    let curve: StarMapGeometry.Curve
    var drawn: Double
    let highContrast: Bool

    nonisolated var animatableData: Double {
        get { drawn }
        set { drawn = newValue }
    }

    var body: some View {
        Canvas { context, _ in
            let progress = min(1, max(0, drawn))
            guard progress > 0 else { return }
            StarMapRenderer.drawMixedInHop(curve, drawn: progress, highContrast: highContrast, in: &context)
        }
    }
}

private extension Int {
    /// Unique across the band's Canvas symbols, whose labels use "label-<index>".
    var requestSymbolID: String { "request-\(self)" }
}
