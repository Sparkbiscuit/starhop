import StarhopCore
import SwiftUI

/// The top of Booth's cue sheet (docs/design/booth.md, v3). The chart is built when its inputs change.
/// The gold hop is a separate drawing over it, so the fader never invalidates the chart during a drag.
struct BoothMapBand: View {
    let night: BoothNight
    let plan: BoothPlan
    let motion: BoothFaderMotion
    let size: CGSize
    /// How much of the band's foot lies under the cue sheet (the phone's 30pt): the sky has faded out above it, and
    /// no name goes there.
    var underlap: CGFloat = 0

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
    /// The sky's stars and lines fade to nothing over this much above the cue sheet, as the Star Map's edges do
    /// (art-gaps 1), so nothing of the sky touches the cue sheet's type, moving or still.
    static let skyFade: CGFloat = 24

    private struct Input: Equatable {
        let night: BoothNight
        let plan: BoothPlan
        let revision: Int
        let size: CGSize
        let underlap: CGFloat
        let highContrast: Bool
        let nameSize: CGFloat
        let markSize: CGFloat
    }

    var body: some View {
        let input = Input(
            night: night, plan: plan, revision: library.revision, size: size, underlap: underlap,
            highContrast: contrast == .increased,
            // Never smaller than the default: below it a name stays 13pt, as it always was.
            nameSize: max(Self.nameSize, min(nameScaled, 2 * Self.nameSize)), markSize: min(markScaled, 2 * Self.markSize)
        )
        let sky = max(0, size.height - underlap)
        ZStack(alignment: .top) {
            // The sky, its stars and lines faded out over `skyFade` above the cue sheet. The fade stays where it is
            // while the camera moves, so nothing of the sky reaches the cue sheet's type mid-move either.
            ZStack {
                if let chart {
                    chartView(chart)
                        .id(chart.now)
                        .transition(cameraTransition)
                }
            }
            .frame(width: size.width, height: size.height)
            .mask(alignment: .top) {
                VStack(spacing: 0) {
                    Color.white
                    LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: min(Self.skyFade, sky))
                    Color.clear.frame(height: size.height - sky)
                }
            }
            // The names ride the same camera but swap in sequence (art-bar.md, 8): the old frame's are gone before
            // the new frame's show, so a name never crosses one on its way out (art-gaps 17). They're not faded, and
            // never drawn over the cue sheet.
            ZStack {
                if let chart {
                    namesView(chart)
                        .id(chart.now)
                        .transition(namesTransition)
                }
            }
            .frame(width: size.width, height: size.height)
            .mask(alignment: .top) {
                Color.white.frame(height: sky)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .onChange(of: input, initial: true) { _, input in
            let next = makeChart(input)
            let moved = chart != nil && chart?.now != next?.now
            let animation: Animation? = moved && !reduceMotion ? .spring(response: 0.4, dampingFraction: 0.85) : nil
            withAnimation(animation) { chart = next }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// One hop separates the two frames: the incoming one moves in from where the next star was.
    private func cameraMove(insertion: Bool) -> AnyTransition {
        let step = booth.lastMove == .back ? -1.0 : 1.0
        let dx = size.width * 140 / 402 * step
        let dy = size.height * 54 / 270 * step
        return insertion ? .offset(x: dx, y: -dy) : .offset(x: -dx, y: dy)
    }

    private var cameraTransition: AnyTransition {
        guard !reduceMotion else { return .identity }
        return .asymmetric(
            insertion: cameraMove(insertion: true).combined(with: .opacity),
            removal: cameraMove(insertion: false).combined(with: .opacity)
        )
    }

    /// The camera's move, with the old names faded out by 0.15 s and the new ones fading in after.
    private var namesTransition: AnyTransition {
        guard !reduceMotion else { return .identity }
        return .asymmetric(
            insertion: cameraMove(insertion: true).combined(with: .opacity.animation(.easeIn(duration: 0.15).delay(0.15))),
            removal: cameraMove(insertion: false).combined(with: .opacity.animation(.easeOut(duration: 0.15)))
        )
    }

    private func chartView(_ chart: Chart) -> some View {
        Canvas { context, _ in
            // The names are drawn over it, in their own layer (`namesView`).
            var scene = chart.scene
            scene.labels = []
            StarMapRenderer.draw(scene, in: &context)
            for index in chart.requestStops {
                let point = chart.scene.positions[index]
                if let mark = context.resolveSymbol(id: RequestStop(index: index)) {
                    context.draw(mark, at: CGPoint(x: point.x, y: point.y - Self.markLift(chart.markSize)))
                }
            }
        } symbols: {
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
                BoothMapHopLayer(
                    curve: hop, motion: motion, highContrast: chart.scene.highContrast, knockouts: chart.scene.lineKnockouts
                )
            }
        }
    }

    /// Now's and Up Next's names, over the chart and its gold hop.
    private func namesView(_ chart: Chart) -> some View {
        Canvas { context, _ in
            StarMapRenderer.drawLabels(chart.scene, in: &context)
        } symbols: {
            ForEach(chart.scene.labels, id: \.symbolID) { label in
                // A name as measured, on one line or two, never cut and never smaller (docs/design/map-larger-text.md),
                // its lines aligned to the side of the star it sits on.
                Text(verbatim: label.spot.text ?? "")
                    .font(.system(size: chart.nameSize, weight: .medium))
                    .foregroundStyle(Color.boothInk2)
                    .multilineTextAlignment(label.spot.alignment.textAlignment)
                    .lineLimit(2)
                    .fixedSize()
                    // Its shadow grows with it, as the map's names' do: 2pt, at most 4.
                    .shadow(color: .nightNavy, radius: min(2 * chart.nameSize / Self.nameSize, 4))
                    .tag(StarMapSymbol.label(label.index))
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

        var requestStops: [Int] = []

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
        var names: [(index: Int, title: String, below: Bool)] = []
        if let song = library.song(now.songID) { names.append((current, song.display.title, true)) }

        var nextIndex: Int?
        if let next = input.night.upNext, let song = library.song(next.songID) {
            let star = add(song.id, x: 290, y: 104, links: 2, key: input.plan.upNextLink?.nextKey)
            line(from: current, to: star, link: input.plan.upNextLink, style: .solid, alpha: 0.9)
            names.append((star, song.display.title, false))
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

        Self.placeNames(
            names, in: &scene, requestStops: requestStops, nameSize: input.nameSize, markSize: input.markSize,
            underlap: input.underlap
        )

        let hop = nextIndex.flatMap { next in
            StarMapGeometry.constellationCurve(
                a: scene.positions[current], b: scene.positions[next],
                ra: scene.looks[current].magnitude.coreDiameter / 2 * scene.starScale,
                rb: scene.looks[next].magnitude.coreDiameter / 2 * scene.starScale
            )
        }
        return Chart(
            now: now, scene: scene, requestStops: requestStops, hop: hop, nameSize: input.nameSize, markSize: input.markSize
        )
    }

    /// Between a name and its star: under it, from the star's middle to the name's top.
    private static let underGap = 17.0
    /// How far a knocked-out line stops short of a name, as the Wheel's lines do of its codes.
    private static let knockout = 3.0

    /// Now's and Up Next's names, and no other star's (docs/design/booth.md, v3). A name sits clear of every line
    /// the band draws (art-gaps 15): the route into Now and the planned hop (the gold one draws over it), the
    /// band's full-strength lines, and the options' quieter ones, each tested against the name as `NetworkLabels`
    /// tests a line against a word (`crosses`, 2pt round the name).
    ///
    /// Now's name has three spots: under its star, under and to the trailing side, and over; Up Next's has over,
    /// over and to the trailing side, and under. A name takes only a spot clear of the route and the planned hop,
    /// the other name and the request marks, inside the band and off its foot (its last 12pt, and all of it that
    /// lies under the cue sheet). Of those it takes one that covers no star of the night or its options (a star's
    /// core inside the name's lines), and of those the one that cuts the least of the options' quieter lines, ties
    /// going in the order above (the art director's gate, 2026-12-02). When every such spot covers a star, the name
    /// tries the same spots broken onto two lines, narrower; only when those cover one too does it go over a star.
    /// A line a name does cut is knocked out 3pt round it, as the Wheel's lines are round its codes, the gold hop's
    /// too. Only when no spot is clear of the route and the planned hop are they cut as well.
    ///
    /// A name is never smaller and never cut: one too wide for a line takes two, and one that won't go in two
    /// isn't drawn (docs/design/map-larger-text.md). The distant sample's dust is never drawn under a name; an
    /// option's star is hidden only when every spot covers one.
    private static func placeNames(
        _ names: [(index: Int, title: String, below: Bool)], in scene: inout StarMapScene, requestStops: [Int],
        nameSize: CGFloat, markSize: CGFloat, underlap: CGFloat
    ) {
        let size = scene.size
        let points = scene.positions
        let radii = scene.looks.map { $0.magnitude.coreDiameter / 2 * scene.starScale }
        /// Whether star `j`'s core lies in `r`.
        func covers(_ r: MapRect, _ j: Int) -> Bool {
            let x = min(max(points[j].x, r.minX), r.maxX), y = min(max(points[j].y, r.minY), r.maxY)
            let dx = points[j].x - x, dy = points[j].y - y
            return dx * dx + dy * dy < radii[j] * radii[j]
        }
        // Every line the band draws, on screen, as the renderer draws it.
        func polyline(_ i: Int, _ j: Int) -> [MapPoint]? {
            StarMapGeometry.line(
                a: CGPoint(x: points[i].x, y: points[i].y), b: CGPoint(x: points[j].x, y: points[j].y),
                ra: radii[i], rb: radii[j], wheelness: 0, dial: .zero, fromKey: nil, toKey: nil
            )?.points(segments: 16)
        }
        var lit = zip(scene.route, scene.route.dropFirst()).compactMap { polyline($0, $1) }
        var quiet: [[MapPoint]] = []
        for (l, line) in scene.lines.enumerated() {
            guard let points = polyline(line.from, line.to) else { continue }
            if (l < scene.lineAlpha.count ? scene.lineAlpha[l] : 0) > 0.5 { lit.append(points) } else { quiet.append(points) }
        }
        // The night's stars and the options': the distant sample (no links) may sit under a name.
        let stars = scene.looks.indices.filter { scene.looks[$0].links > 0 }
        let marks = requestStops.map { index in
            MapRect(
                x: points[index].x - markSize * 0.7, y: points[index].y - markLift(markSize) - markSize * 0.6,
                width: markSize * 1.4, height: markSize * 1.2
            )
        }
        let bounds = MapRect(x: 4, y: 0, width: max(0, size.width - 8), height: max(0, size.height - max(12, underlap)))
        let font = StarMapFont.systemFont(ofSize: nameSize, weight: .medium)
        func measure(_ string: String) -> Double {
            let w = NSAttributedString(string: string, attributes: [.font: font])
                .boundingRect(
                    with: CGSize(width: Double.greatestFiniteMagnitude, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin], context: nil
                )
                .width
            return Double(ceil(w) + 1)
        }

        var placed: [MapRect] = []
        var knockouts: [CGRect] = []
        for name in names {
            let p = points[name.index]
            // As wide as fits centred across the star, and up to 190pt (twice that grown).
            let room = max(0, 2 * min(p.x - 4, size.width - p.x - 4))
            guard let set = NetworkLabels.lines(name.title, width: min(190 * nameSize / Self.nameSize, room), measure: measure)
            else { continue }
            // Over the star: its foot 14pt over the star's middle, or over the request mark when there's one.
            let overFoot = requestStops.contains(name.index) ? markLift(markSize) + markSize * 0.6 + 2 : 14
            // A name's three spots, set as `lines`.
            func spots(_ lines: NetworkLabels.NameLines) -> [(spot: NetworkLabels.Spot, lines: NetworkLabels.NameLines)] {
                let w = lines.width, h = ceil(Double(lines.lines.count) * StarMapFont.lineHeight(font))
                let under = NetworkLabels.Spot(rect: MapRect(x: p.x - w / 2, y: p.y + underGap, width: w, height: h), alignment: .center)
                let over = NetworkLabels.Spot(rect: MapRect(x: p.x - w / 2, y: p.y - overFoot - h, width: w, height: h), alignment: .center)
                func trailing(_ spot: NetworkLabels.Spot) -> NetworkLabels.Spot {
                    NetworkLabels.Spot(rect: MapRect(x: p.x, y: spot.rect.minY, width: w, height: h), alignment: .leading)
                }
                return (name.below ? [under, trailing(under), over] : [over, trailing(over), under]).map { ($0, lines) }
            }
            // The same name broken onto two lines, narrower, for when every spot on one line covers a star.
            let broken = set.lines.count == 1
                ? NetworkLabels.lines(name.title, width: set.width - 1, measure: measure).flatMap { $0.lines.count == 2 ? $0 : nil }
                : nil

            func inBounds(_ r: MapRect) -> Bool {
                r.minX >= bounds.minX && r.maxX <= bounds.maxX && r.minY >= bounds.minY && r.maxY <= bounds.maxY
            }
            func clearOfNames(_ r: MapRect) -> Bool {
                let padded = r.outset(by: NetworkLabels.padding)
                return !placed.contains { $0.overlaps(padded) } && !marks.contains { $0.overlaps(padded) }
            }
            // A star a name covers: its core inside the name's own lines (one just over them is left alone).
            func clearOfStars(_ r: MapRect) -> Bool {
                !stars.contains { $0 != name.index && covers(r, $0) }
            }
            // A line is tested against a name with its knockout round it, so a line the name is clear of is never cut.
            func crossesNone(_ lines: [[MapPoint]], _ r: MapRect) -> Bool {
                !lines.contains { NetworkLabels.crosses($0, r.outset(by: knockout)) }
            }
            func cut(_ lines: [[MapPoint]], _ r: MapRect) -> Double {
                let k = r.outset(by: knockout)
                return lines.reduce(0) { $0 + length(of: $1, inside: k) }
            }
            typealias Candidate = (spot: NetworkLabels.Spot, lines: NetworkLabels.NameLines)
            // The least line cut; a cut within a point of an earlier spot's is a tie, and the earlier spot keeps it.
            func best(_ candidates: [Candidate], cutting lines: [[MapPoint]]) -> Candidate? {
                var choice: (candidate: Candidate, cut: Double)?
                for candidate in candidates {
                    let length = cut(lines, candidate.spot.rect)
                    if choice.map({ length < $0.cut - 1 }) ?? true { choice = (candidate, length) }
                }
                return choice?.candidate
            }
            func usable(_ candidates: [Candidate]) -> [Candidate] {
                candidates.filter { inBounds($0.spot.rect) && clearOfNames($0.spot.rect) && crossesNone(lit, $0.spot.rect) }
            }
            let oneLine = spots(set), twoLines = broken.map(spots) ?? []
            // Off the stars on one line; else broken onto two lines, off them; only then over a star.
            let chosen = best(usable(oneLine).filter { clearOfStars($0.spot.rect) }, cutting: quiet)
                ?? best(usable(twoLines).filter { clearOfStars($0.spot.rect) }, cutting: quiet)
                ?? best(usable(oneLine), cutting: quiet)
                ?? best(oneLine.filter { inBounds($0.spot.rect) && clearOfNames($0.spot.rect) }, cutting: lit + quiet)
                ?? oneLine.first { inBounds($0.spot.rect) }
                ?? oneLine[0]
            let spot = chosen.spot
            placed.append(spot.rect)
            if !crossesNone(lit + quiet, spot.rect) {
                let r = spot.rect.outset(by: knockout)
                knockouts.append(CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height))
            }
            scene.labels.append(.init(
                index: name.index,
                spot: LabelSpot(
                    offset: CGPoint(x: spot.rect.minX - p.x, y: spot.rect.minY - p.y),
                    size: CGSize(width: spot.rect.width, height: spot.rect.height), alignment: spot.alignment,
                    text: chosen.lines.lines.joined(separator: "\n")
                ),
                alpha: 1
            ))
        }
        scene.lineKnockouts = knockouts
        // A dot under a name reads as part of it (the distant star at the start of "Paper Lanterns"): no star a name
        // sits on is drawn but the night's own and the named ones. An option's is covered only when every spot
        // covers one, and its line is already knocked out there.
        let named = Set(names.map(\.index)), route = Set(scene.route)
        for j in scene.looks.indices where !named.contains(j) && !route.contains(j) && j < scene.starAlpha.count {
            if scene.looks[j].links == 0 {
                let r = radii[j] + 1
                let dot = MapRect(x: points[j].x - r, y: points[j].y - r, width: 2 * r, height: 2 * r)
                if placed.contains(where: { $0.outset(by: 2).overlaps(dot) }) { scene.starAlpha[j] = 0 }
            } else if placed.contains(where: { covers($0, j) }) {
                scene.starAlpha[j] = 0
            }
        }
    }
}

extension BoothMapBand {
    /// How much of a polyline lies inside a rect (Liang and Barsky's clip, a segment at a time).
    fileprivate static func length(of points: [MapPoint], inside r: MapRect) -> Double {
        var total = 0.0
        for k in points.indices.dropFirst() {
            let a = points[k - 1], b = points[k]
            let dx = b.x - a.x, dy = b.y - a.y
            var t0 = 0.0, t1 = 1.0, outside = false
            for (p, q) in [(-dx, a.x - r.minX), (dx, r.maxX - a.x), (-dy, a.y - r.minY), (dy, r.maxY - a.y)] {
                if p == 0 {
                    if q < 0 { outside = true }
                } else if p < 0 {
                    t0 = max(t0, q / p)
                } else {
                    t1 = min(t1, q / p)
                }
            }
            if !outside, t1 > t0 { total += (t1 - t0) * (dx * dx + dy * dy).squareRoot() }
        }
        return total
    }
}

private extension NetworkLabels.Alignment {
    /// A name's lines line up with the side of the star it's on.
    var textAlignment: TextAlignment {
        switch self {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }
}

/// The gold overlay for one hop, the only drawing in the band that observes the fader's position.
private struct BoothMapHopLayer: View {
    let curve: StarMapGeometry.Curve
    let motion: BoothFaderMotion
    let highContrast: Bool
    /// The names' knockouts, which the gold hop keeps out of as the band's lines do.
    let knockouts: [CGRect]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            MixedInHop(curve: curve, drawn: 1, highContrast: highContrast, knockouts: knockouts)
                .opacity(motion.progress)
        } else {
            MixedInHop(curve: curve, drawn: motion.progress, highContrast: highContrast, knockouts: knockouts)
        }
    }
}

/// The fraction of the planned map line drawn in gold (docs/design/booth.md, v3.1).
private struct MixedInHop: View, Animatable {
    let curve: StarMapGeometry.Curve
    var drawn: Double
    let highContrast: Bool
    let knockouts: [CGRect]

    nonisolated var animatableData: Double {
        get { drawn }
        set { drawn = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let progress = min(1, max(0, drawn))
            guard progress > 0 else { return }
            StarMapRenderer.knockOut(knockouts, in: &context, visible: CGRect(origin: .zero, size: size))
            StarMapRenderer.drawMixedInHop(curve, drawn: progress, highContrast: highContrast, in: &context)
        }
    }
}

private extension Int {
    /// Unique across the band's Canvas symbols, whose labels use "label-<index>".
    var requestSymbolID: String { "request-\(self)" }
}
