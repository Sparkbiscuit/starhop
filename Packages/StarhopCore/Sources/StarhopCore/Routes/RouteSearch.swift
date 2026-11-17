import Foundation

/// The search behind `RouteFinder`: a beam search over the library with seeded noise on every hop.
///
/// The library is flattened once into arrays indexed by song, so the inner loop touches numbers and not
/// strings. For a route of `k` songs in between it keeps the best `defaultWidth` partial routes at each step.
/// A partial route is ranked by what it has scored so far, plus an optimistic guess at the hops left (how
/// far the key, tempo and energy still have to travel, and whether saved transitions lead on to the last
/// song). The last step is exact: it adds the closing hop, so the beam's survivors are whole routes.
///
/// The seed adds a bounded amount of noise to every hop, a fixed perturbation of the library's graph: a
/// different seed searches a slightly different graph and finds a different good route, but a hop can only
/// move so far, so a bad song never beats a good one by luck. Every score reported (and used to decide
/// which routes are good enough) is the true one, without the noise.
///
/// The last step is a draw: among the whole routes the beam found that are good and within `margin` of the
/// best, the seed picks with a temperature (Gumbel noise on the score, which is sampling without
/// replacement in proportion to e^(score / temperature)). The best route is the likeliest first pick but
/// not the only one, and a route outside the margin is never picked.
struct RouteSearch {
    /// A saved transition out of a song.
    struct Link {
        let to: Int
        let strength: Double
        let reason: Route.Reason
    }

    /// A whole route, as indexes into the flattened library.
    struct Candidate {
        var path: [Int]
        /// The true route score.
        var score: Double
        /// The true score of the weakest hop.
        var weakest: Double
        /// A stable name for the route (its songs' hashes folded together), for ties and for the final pick.
        var order: UInt64

        var isGood: Bool {
            RouteScoring.isGood(score: score, weakest: weakest)
        }
    }

    /// Partial routes kept at each step, at least; see `defaultWidth`.
    static let beamWidth = 10
    /// About how many hops one step of the beam scores: the beam is as wide as that allows, so a small library
    /// is searched almost exhaustively and a big one costs about the same.
    static let layerWork = 5000
    /// Whole routes kept from the last step.
    static let poolWidth = 32
    /// Partial routes kept for each song they end in, so that a route that would have to reuse a song
    /// doesn't cost the beam the next best way to reach the same one.
    static let perSong = 2
    /// How far noise can move one hop's score, each way. Small beside a route's margin: it reshuffles routes
    /// that are nearly as good as each other, which is where a different seed should make a difference.
    static let hopNoise = 0.03
    /// The temperature of the final pick, in route-score units: routes this much worse than the best still
    /// come first about as often as the best does, and ones several times worse almost never.
    static let temperature = 0.03
    /// How far below the best a returned route's score may be.
    static let margin = 0.08
    /// What sharing a song with a route already picked costs, so the routes shown differ.
    static let overlapPenalty = 0.03

    let seed: UInt64
    let ids: [String]
    let hashes: [UInt64]
    let start: Int
    let target: Int
    /// Every song a route may pass through: all but the two ends.
    let middles: [Int]
    /// 0 to 23 (tonic, plus 12 for minor), or -1.
    let keySlots: [Int]
    let wheelNumbers: [Int]
    let wheelRings: [Int]
    /// BPM, or 0 when missing.
    let tempos: [Double]
    /// Energy 1 to 10, or 0 when missing.
    let energies: [Int]
    let targetEnergy: Int
    /// `Camelot.keyRelation` for every pair of the 24 keys, at `from * 24 + to`.
    let keyTable: [KeyRelation]
    /// Saved transitions out of each song, between songs in the library.
    let links: [[Link]]
    /// The true score of hopping from each song straight into the last one, and its noise.
    let closing: [Double]
    let closingNoise: [Double]
    // How far each song is from the last one, for the look-ahead; -1 (or `Int.max`) when unknown.
    let keyUnits: [Int]
    let tempoGap: [Double]
    let energyGap: [Int]
    let savedDistance: [Int]
    /// The strongest saved transition out of each song, 0 for none: the look-ahead hopes for it on the next hop.
    let bestLink: [Double]

    init?(from fromID: String, to toID: String, songs: [Song], transitions: [Transition], seed: UInt64) {
        var index: [String: Int] = [:]
        var ids: [String] = []
        var hashes: [UInt64] = []
        var keySlots: [Int] = []
        var wheelNumbers: [Int] = []
        var wheelRings: [Int] = []
        var tempos: [Double] = []
        var energies: [Int] = []
        for song in songs where !song.isDeleted && index[song.id] == nil {
            index[song.id] = ids.count
            ids.append(song.id)
            hashes.append(RouteNoise.hash(song.id))
            if let key = song.effectiveKey {
                let camelot = Camelot.toCamelot(key)
                keySlots.append(key.tonic + (key.mode == .minor ? 12 : 0))
                wheelNumbers.append(camelot.number)
                wheelRings.append(camelot.letter == .a ? 0 : 1)
            } else {
                keySlots.append(-1)
                wheelNumbers.append(0)
                wheelRings.append(0)
            }
            if let bpm = song.effectiveBPM, bpm > 0, bpm.isFinite {
                tempos.append(bpm)
            } else {
                tempos.append(0)
            }
            energies.append(max(0, song.effectiveEnergy ?? 0))
        }
        guard let start = index[fromID], let target = index[toID], start != target else { return nil }
        let n = ids.count

        // Saved transitions between songs in the library. The graph drops tombstones and self-links, adds the
        // way back for a mashup and lists each song's edges best first.
        let graph = TransitionGraph(transitions.filter { index[$0.from] != nil && index[$0.to] != nil })
        var links = [[Link]](repeating: [], count: n)
        for (fromSong, edges) in graph.outgoing {
            guard let a = index[fromSong] else { continue }
            var best: [Int: Link] = [:]
            var order: [Int] = []
            for edge in edges {
                guard let b = index[edge.to] else { continue }
                let t = edge.transition
                let link = Link(
                    to: b, strength: RouteScoring.linkStrength(t),
                    reason: .savedTransition(kind: t.kind, flames: t.rating.value, status: t.status, starred: t.starred)
                )
                if let known = best[b] {
                    if link.strength > known.strength { best[b] = link }
                } else {
                    best[b] = link
                    order.append(b)
                }
            }
            links[a] = order.compactMap { best[$0] }
        }
        var savedDistance = [Int](repeating: .max, count: n)
        for (song, hops) in graph.hopsTo(toID) {
            if let i = index[song] { savedDistance[i] = hops }
        }

        var keyTable: [KeyRelation] = []
        keyTable.reserveCapacity(24 * 24)
        if keySlots.contains(where: { $0 >= 0 }) {
            let keys = (0..<24).map { MusicalKey(tonic: $0 % 12, mode: $0 < 12 ? .major : .minor) }
            for a in keys {
                for b in keys {
                    keyTable.append(Camelot.keyRelation(a, b))
                }
            }
        }

        self.seed = seed
        self.ids = ids
        self.hashes = hashes
        self.start = start
        self.target = target
        self.middles = (0..<n).filter { $0 != start && $0 != target }
        self.keySlots = keySlots
        self.wheelNumbers = wheelNumbers
        self.wheelRings = wheelRings
        self.tempos = tempos
        self.energies = energies
        self.targetEnergy = energies[target]
        self.keyTable = keyTable
        self.links = links
        self.savedDistance = savedDistance
        self.bestLink = links.map { $0.map(\.strength).max() ?? 0 }

        var closing = [Double](repeating: 0, count: n)
        var closingNoise = [Double](repeating: 0, count: n)
        var keyUnits = [Int](repeating: -1, count: n)
        var tempoGap = [Double](repeating: -1, count: n)
        var energyGap = [Int](repeating: -1, count: n)
        let targetEnergy = energies[target]
        for c in 0..<n where c != target {
            let strength = links[c].first { $0.to == target }?.strength ?? 0
            closing[c] = Self.hopScore(
                c, target, link: strength, keySlots: keySlots, keyTable: keyTable, tempos: tempos, energies: energies,
                targetEnergy: targetEnergy
            )
            closingNoise[c] = Self.hopNoise * RouteNoise.pair(seed: seed, hashes[c], hashes[target])
            if keySlots[c] >= 0, keySlots[target] >= 0 {
                let d = abs(wheelNumbers[c] - wheelNumbers[target])
                keyUnits[c] = min(d, 12 - d) + (wheelRings[c] == wheelRings[target] ? 0 : 1)
            }
            if tempos[c] > 0, tempos[target] > 0, let relation = Camelot.tempoRelation(tempos[c], tempos[target]) {
                tempoGap[c] = abs(relation.pct)
            }
            if energies[c] > 0, targetEnergy > 0 {
                energyGap[c] = abs(energies[c] - targetEnergy)
            }
        }
        self.closing = closing
        self.closingNoise = closingNoise
        self.keyUnits = keyUnits
        self.tempoGap = tempoGap
        self.energyGap = energyGap
    }

    // MARK: - One hop

    /// The true score of a hop, `a` into `b`, given the strength of the saved link between them (0 for none).
    @inline(__always)
    private static func hopScore(
        _ a: Int, _ b: Int, link: Double, keySlots: [Int], keyTable: [KeyRelation], tempos: [Double],
        energies: [Int], targetEnergy: Int
    ) -> Double {
        let sa = keySlots[a], sb = keySlots[b]
        let key = sa >= 0 && sb >= 0 ? RouteScoring.keyScore(keyTable[sa * 24 + sb]) : RouteScoring.missingKey
        let ta = tempos[a], tb = tempos[b]
        let tempo = ta > 0 && tb > 0 ? RouteScoring.tempoScore(ta, tb) : RouteScoring.missingTempo
        let energy = RouteScoring.energyScore(from: energies[a], to: energies[b], target: targetEnergy)
        return RouteScoring.hop(musical: RouteScoring.musical(key: key, tempo: tempo, energy: energy), link: link)
    }

    @inline(__always)
    private func hopScore(_ a: Int, _ b: Int, link: Double) -> Double {
        Self.hopScore(
            a, b, link: link, keySlots: keySlots, keyTable: keyTable, tempos: tempos, energies: energies,
            targetEnergy: targetEnergy
        )
    }

    /// A hop with its score and its reasons.
    func hop(_ a: Int, _ b: Int) -> Route.Hop {
        let link = links[a].first { $0.to == b }
        var reasons: [Route.Reason] = []
        if let link { reasons.append(link.reason) }
        if keySlots[a] >= 0, keySlots[b] >= 0 {
            reasons.append(.key(keyTable[keySlots[a] * 24 + keySlots[b]]))
        } else {
            reasons.append(.missingKey)
        }
        if tempos[a] > 0, tempos[b] > 0, let relation = Camelot.tempoRelation(tempos[a], tempos[b]) {
            reasons.append(.tempo(relation))
        } else {
            reasons.append(.missingTempo)
        }
        if energies[a] > 0, energies[b] > 0 {
            let toward = targetEnergy > 0 && abs(targetEnergy - energies[b]) < abs(targetEnergy - energies[a])
            reasons.append(.energy(step: energies[b] - energies[a], towardTarget: toward))
        } else {
            reasons.append(.missingEnergy)
        }
        return Route.Hop(
            from: ids[a], to: ids[b], score: hopScore(a, b, link: link?.strength ?? 0), reasons: reasons
        )
    }

    /// The finished route for a candidate: every hop with its reasons, and the score worked out from them.
    func route(_ candidate: Candidate) -> Route {
        let hops = zip(candidate.path, candidate.path.dropFirst()).map { hop($0, $1) }
        let sum = hops.reduce(0) { $0 + $1.score }
        let weakest = hops.map(\.score).min() ?? 0
        return Route(
            songIDs: candidate.path.map { ids[$0] }, hops: hops,
            score: RouteScoring.routeScore(sum: sum, weakest: weakest, hops: hops.count)
        )
    }

    // MARK: - Search

    private struct Partial {
        var path: [Int]
        /// Hop scores plus noise so far: what the beam ranks by.
        var noisy: Double
        var sum: Double
        var weakest: Double
    }

    private struct Offer {
        var priority: Double
        var parent: Int
        var song: Int
        var hop: Double
    }

    /// The best offers so far, best first, at most `perSong` ending in each song, at most `capacity`.
    private struct TopList {
        var items: [Offer] = []
        let capacity: Int
        /// How many of `items` end in each song.
        var counts: [Int]

        init(capacity: Int, songs: Int) {
            self.capacity = capacity
            counts = [Int](repeating: 0, count: songs)
            items.reserveCapacity(capacity + 1)
        }

        mutating func offer(_ o: Offer) {
            if items.count == capacity, o.priority <= items[items.count - 1].priority { return }
            if counts[o.song] >= RouteSearch.perSong {
                // `items` is best first, so the last one for this song is its worst.
                guard let worst = items.lastIndex(where: { $0.song == o.song }), items[worst].priority < o.priority else { return }
                items.remove(at: worst)
                counts[o.song] -= 1
            }
            var i = items.count
            while i > 0, items[i - 1].priority < o.priority { i -= 1 }
            items.insert(o, at: i)
            counts[o.song] += 1
            if items.count > capacity {
                counts[items.removeLast().song] -= 1
            }
        }
    }

    private func order(of path: [Int]) -> UInt64 {
        path.reduce(UInt64(0x51_7CC1_B727_220A)) { RouteNoise.mix($0 ^ hashes[$1]) }
    }

    /// An optimistic guess of what `remaining` more hops from each song will be worth.
    private func lookahead(remaining r: Int) -> [Double] {
        let hops = Double(r)
        return (0..<ids.count).map { c in
            let key = keyUnits[c] < 0 ? RouteScoring.missingKey : RouteScoring.keyPotential(units: Double(keyUnits[c]) / hops)
            let tempo = tempoGap[c] < 0 ? RouteScoring.missingTempo : max(0, 1 - tempoGap[c] / hops / 8)
            let energy = energyGap[c] < 0
                ? RouteScoring.missingEnergy : RouteScoring.energyPotential(units: Double(energyGap[c]) / hops)
            var guess = hops * RouteScoring.hop(musical: RouteScoring.musical(key: key, tempo: tempo, energy: energy), link: 0)
            // A saved transition out of this song may well be the next hop, and Nick's links are worth finding.
            guess += RouteScoring.linkWeight * RouteScoring.linkHope * bestLink[c]
            // Saved transitions that lead on to the last song within the hops left.
            if savedDistance[c] <= r {
                guess += Double(savedDistance[c]) * RouteScoring.linkWeight * RouteScoring.expectedLinkStrength
            }
            return guess
        }
    }

    /// How many partial routes the beam keeps: `layerWork` divided by the songs to choose from, never fewer
    /// than `beamWidth` and never more than two for every song (so 500 songs keep 10, 150 keep 33 and
    /// Nick's 32 keep 60).
    var defaultWidth: Int {
        max(Self.beamWidth, min(2 * middles.count, Self.layerWork / max(1, middles.count)))
    }

    /// Good whole routes of exactly `length` hops (one means straight from the first song to the last).
    /// Distinct, at most `max(poolWidth, width)`, and in no particular order. `width` is how many partial
    /// routes the beam keeps at each step (`defaultWidth`).
    func candidates(hops length: Int, width: Int? = nil) -> [Candidate] {
        let width = width ?? defaultWidth
        if length == 1 {
            let strength = links[start].first { $0.to == target }?.strength ?? 0
            let score = hopScore(start, target, link: strength)
            let path = [start, target]
            return [Candidate(path: path, score: score, weakest: score, order: order(of: path))]
        }
        let inBetween = length - 1
        guard length > 1, inBetween <= middles.count else { return [] }

        var partials = [Partial(path: [start], noisy: 0, sum: 0, weakest: 1)]
        var row = [Double](repeating: 0, count: ids.count)
        for layer in 1...inBetween {
            let isLast = layer == inBetween
            let guess = isLast ? [] : lookahead(remaining: length - layer)
            var top = TopList(capacity: isLast ? max(Self.poolWidth, width) : width, songs: ids.count)
            for (parent, partial) in partials.enumerated() {
                let a = partial.path[partial.path.count - 1]
                for link in links[a] { row[link.to] = link.strength }
                for c in middles where !partial.path.contains(c) {
                    let hop = hopScore(a, c, link: row[c])
                    var priority = partial.noisy + hop + Self.hopNoise * RouteNoise.pair(seed: seed, hashes[a], hashes[c])
                    priority += isLast ? closing[c] + closingNoise[c] : guess[c]
                    top.offer(Offer(priority: priority, parent: parent, song: c, hop: hop))
                }
                for link in links[a] { row[link.to] = 0 }
            }
            let previous = partials
            partials = top.items.map { offer in
                let parent = previous[offer.parent]
                var made = Partial(
                    path: parent.path + [offer.song], noisy: offer.priority,
                    sum: parent.sum + offer.hop, weakest: min(parent.weakest, offer.hop)
                )
                if isLast {
                    made.sum += closing[offer.song]
                    made.weakest = min(made.weakest, closing[offer.song])
                }
                return made
            }
        }
        return partials.map { partial in
            let path = partial.path + [target]
            return Candidate(
                path: path, score: RouteScoring.routeScore(sum: partial.sum, weakest: partial.weakest, hops: length),
                weakest: partial.weakest, order: order(of: path)
            )
        }
    }

    // MARK: - The final pick

    /// Up to `count` routes from `candidates`: the good ones if there are any (else whatever there is), and
    /// of those only the ones within `margin` of the best score. The seed draws from them with the
    /// temperature, and each pick costs the routes that share songs with the ones already chosen, so the
    /// routes come out different from each other. In the order drawn, so the first is the suggestion and the
    /// rest are alternatives; it's usually the best route, and by the temperature sometimes another good one.
    func pick(_ candidates: [Candidate], count: Int) -> [Candidate] {
        let good = candidates.filter(\.isGood)
        let pool = good.isEmpty ? candidates : good
        guard count > 0, let best = pool.map(\.score).max() else { return [] }
        var remaining = pool.filter { $0.score >= best - Self.margin }
        var chosen: [Candidate] = []
        while chosen.count < count, !remaining.isEmpty {
            var winner = 0
            var winnerKey = -Double.infinity
            for (i, candidate) in remaining.enumerated() {
                var shared = 0
                for other in chosen {
                    shared += candidate.path.dropFirst().dropLast().filter { other.path.dropFirst().dropLast().contains($0) }.count
                }
                let key = candidate.score + Self.temperature * RouteNoise.gumbel(RouteNoise.mix(seed ^ candidate.order))
                    - Self.overlapPenalty * Double(shared)
                if key > winnerKey || (key == winnerKey && candidate.order < remaining[winner].order) {
                    winner = i
                    winnerKey = key
                }
            }
            chosen.append(remaining.remove(at: winner))
        }
        return chosen
    }
}
