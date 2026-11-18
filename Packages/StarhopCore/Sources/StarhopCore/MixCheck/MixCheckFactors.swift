import Foundation

/// The mix check's factors, one at a time (docs/spec/mix-check.md, Factors). Each returns nil when its data
/// is missing, so it drops out and the other weights renormalize.
extension MixCheck {
    // MARK: - Tempo (a gate)

    /// The piecewise line: 1 up to 2%, 0.6 at 4%, then straight down to 0 at 16% (0.5 at 6%, 0.3 at 10%,
    /// 0.15 at 13%). The spec's first line reached 0 at 10%, which hid Nick's own links: they jump 11 to 13%.
    public static func tempoScore(pitch p: Double) -> Double {
        guard p.isFinite else { return 0 }
        switch abs(p) {
        case ...2: return 1
        case let p where p <= 4: return 1 - 0.4 * (p - 2) / 2
        case let p where p < tempoZeroAt: return 0.6 * (tempoZeroAt - p) / (tempoZeroAt - 4)
        default: return 0
        }
    }

    /// Where the tempo line reaches 0, in percent.
    public static let tempoZeroAt = 16.0

    /// The farthest pitch ride, in percent: up to here a tempo change is a trick ("Needs a trick: pitch"),
    /// not a reason to hide a pair. Nick rides 11 to 13% (brand new chanel$ 126 into Wasted 112 is 11.1%,
    /// Ritual 115 into Saving Up 130 is 13.04%), so it's 13% as the chips round it.
    public static let pitchRideLimit = 13.5

    /// The best of ×1, ×2 and ×½ for playing `b` after `a`. Half or double time scores 0.9 of the line. The
    /// best is the highest score; a tie goes to the smaller pitch change, then to ×1, ×2, ×½ in that order.
    /// Nil when either tempo is missing, zero or not a number.
    public static func tempo(_ a: Double?, _ b: Double?, maxPitchPercent: Double = SyncedSettings.defaultMaxPitchPercent) -> MixReasons.Tempo? {
        guard let a, let b, a > 0, b > 0, a.isFinite, b.isFinite else { return nil }
        var best: MixReasons.Tempo?
        for multiplier in [TempoRelation.Multiplier.single, .double, .half] {
            let r = b * multiplier.rawValue / a
            let percent = (r - 1) * 100
            let score = tempoScore(pitch: abs(percent)) * (multiplier == .single ? 1 : halfDoubleFactor)
            let candidate = MixReasons.Tempo(
                fromBPM: a, toBPM: b, multiplier: multiplier, percent: percent, score: score,
                isOverMaxPitch: abs(percent) > maxPitchPercent + 1e-9
            )
            if let known = best {
                if score > known.score + 1e-12 || (abs(score - known.score) <= 1e-12 && candidate.pitch < known.pitch - 1e-12) {
                    best = candidate
                }
            } else {
                best = candidate
            }
        }
        return best
    }

    // MARK: - Key (weight 0.45)

    /// The spec's base scores on the Camelot wheel. Nil for a missing key.
    public static func baseKeyScore(_ kind: KeyRelation.Kind) -> Double? {
        switch kind {
        case .same: 1
        case .up1, .down1, .relative: 0.9
        case .boost2, .diagonal: 0.7
        case .lift7: 0.6
        case .drop2, .drop7: 0.5
        case .clash: 0.2
        case .unknown: nil
        }
    }

    /// What a key scores where its confidence is nil: the middle the confidence pulls toward.
    static let keyConfidenceFloor = 0.6

    /// A song's key confidence, 0 to 1: a key the user set (or a played key) is sure.
    /// A key confidence from here up counts in full for the band. Preview estimates land around 0.6, and the
    /// spec's weighting held every same-key pair of them under Should work (2026-11-18: none of Nick's 32
    /// songs' pairs read Should work); the line says "keys estimated" instead.
    public static let fullKeyConfidence = 0.5

    /// True when the song's own key is the analyzer's preview estimate.
    static func isEstimatedKey(_ song: Song) -> Bool {
        song.keyOverride == nil && song.key?.source == .previewEstimate
    }

    static func keyConfidence(_ song: Song) -> Double {
        if song.keyOverride != nil { return 1 }
        guard let key = song.key else { return 0 }
        return key.source == .user ? 1 : key.confidence
    }

    /// The key factor for `a` into `b`. `fromKey` and `toKey` are the keys a transition plays them in, when
    /// not their own. Without key lock, `tempo` moves the second song's key. Nil when either key is missing.
    static func key(
        _ a: Song, _ b: Song, fromKey: MusicalKey?, toKey: MusicalKey?, tempo: MixReasons.Tempo?, assumesKeyLock: Bool
    ) -> MixReasons.Key? {
        let ownA = a.effectiveKey
        let ownB = b.effectiveKey
        guard let keyA = fromKey ?? ownA, let playedB = toKey ?? ownB else { return nil }
        let playsA = fromKey != nil && fromKey != ownA
        let playsB = toKey != nil && toKey != ownB
        let isPlayed = playsA || playsB

        // Without key lock the tempo change moves B's key: B is sped or slowed by 1 / r to meet A's tempo,
        // so it moves by 12 × log2(1 / r) semitones.
        var keyB = playedB
        var drift = 0
        if !assumesKeyLock, let tempo {
            let r = tempo.toBPM * tempo.multiplier.rawValue / tempo.fromBPM
            let semitones = -12 * log2(r)
            drift = Int(JSMath.round(semitones))
            keyB = Camelot.transpose(playedB, semitones: semitones)
        }

        let relation = Camelot.keyRelation(keyA, keyB)
        var best = baseKeyScore(relation.kind) ?? 0
        var shift = 0
        // Pitch-shift options for B, a tenth off per semitone, nearest first. A played key is already the
        // shift, so it gets none.
        if !isPlayed {
            for s in [-1, 1, -2, 2] {
                let shifted = Camelot.transpose(keyB, semitones: Double(s))
                let score = (baseKeyScore(Camelot.keyRelation(keyA, shifted).kind) ?? 0) - 0.1 * Double(abs(s))
                if score > best + 1e-9 {
                    best = score
                    shift = s
                }
            }
        }
        let confidence = min(playsA ? 1 : keyConfidence(a), playsB ? 1 : keyConfidence(b))
        let counted = confidence >= fullKeyConfidence ? 1 : confidence
        let effective = counted * best + (1 - counted) * keyConfidenceFloor
        let isEstimated = (!playsA && isEstimatedKey(a)) || (!playsB && isEstimatedKey(b))
        return MixReasons.Key(
            from: keyA, to: keyB, relation: relation.kind, shift: shift, isPlayedKey: isPlayed, drift: drift,
            confidence: confidence, score: effective, isEstimated: isEstimated
        )
    }

    // MARK: - Energy (weight 0.2)

    /// The width of the energy bell: a step this far from the intended slope scores about 0.61.
    static let energySpread = 1.2

    /// `exp(−((ΔE − slope)²) / (2 × 1.2²))`.
    public static func energyScore(step: Double, slope: Double) -> Double {
        let d = step - slope
        return exp(-(d * d) / (2 * energySpread * energySpread))
    }

    static func energy(_ a: Song, _ b: Song, slope: Double) -> MixReasons.Energy? {
        guard let ea = a.effectiveEnergy, let eb = b.effectiveEnergy, ea > 0, eb > 0 else { return nil }
        return MixReasons.Energy(from: ea, to: eb, slope: slope, score: energyScore(step: Double(eb - ea), slope: slope))
    }

    // MARK: - Your graph (weight 0.2)

    /// Songs joined to `id` by a saved transition either way, without itself.
    static func neighbours(_ id: String, in graph: TransitionGraph) -> Set<String> {
        var set: Set<String> = []
        for edge in graph.outEdges(id) where edge.to != id { set.insert(edge.to) }
        for edge in graph.inEdges(id) where edge.from != id { set.insert(edge.from) }
        return set
    }

    /// The Adamic-Adar sum over shared neighbours, mapped to 0 to 1 by `1 − e^(−sum)`: one neighbour with two
    /// links scores about 0.76, one with ten about 0.35.
    public static func adamicAdarScore(_ sum: Double) -> Double {
        sum > 0 ? 1 - exp(-sum) : 0
    }

    /// What Nick's transitions say about `a` into `b`. Nil when they say nothing: no shared neighbour, no
    /// bridge and no reverse. That isn't evidence against the pair (a library of fourteen links knows
    /// nothing about most pairs), so it drops out rather than counting as 0.
    static func graph(_ a: String, _ b: String, in graph: TransitionGraph, neighboursOfA: Set<String>? = nil) -> MixReasons.Graph? {
        let na = neighboursOfA ?? neighbours(a, in: graph)
        let nb = neighbours(b, in: graph)
        var sum = 0.0
        var shared = 0
        for z in na.intersection(nb) where z != a && z != b {
            let degree = neighbours(z, in: graph).count
            guard degree > 1 else { continue }
            sum += 1 / log(Double(degree))
            shared += 1
        }
        let outOfA = Set(graph.outEdges(a).map(\.to))
        let hasBridge = outOfA.contains { x in x != b && graph.outEdges(x).contains { $0.to == b } }
        let hasReverse = graph.outEdges(b).contains { $0.to == a }
        guard shared > 0 || hasBridge || hasReverse else { return nil }
        var score = adamicAdarScore(sum)
        if hasBridge { score = max(score, 0.8) }
        if hasReverse { score = max(score, 0.6) }
        return MixReasons.Graph(sharedNeighbours: shared, hasBridge: hasBridge, hasReverse: hasReverse, score: score)
    }

    // MARK: - Genre and era (weight 0.15)

    /// Release years are read in UTC, as the dates are stored.
    private static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    /// Genres and tags, folded. Apple's catch-all "Music" says nothing, so it's left out.
    static func styles(_ song: Song) -> Set<String> {
        var set: Set<String> = []
        for name in song.genres + song.tags {
            let folded = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !folded.isEmpty, folded != "music" { set.insert(folded) }
        }
        return set
    }

    /// `0.6 × Jaccard + 0.4 × exp(−yearGap / 8)`. With only one half known it's that half alone; nil with
    /// neither.
    static func genre(_ a: Song, _ b: Song, stylesOfA: Set<String>? = nil) -> MixReasons.Genre? {
        let sa = stylesOfA ?? styles(a)
        let sb = styles(b)
        let overlap: Double? = sa.isEmpty || sb.isEmpty
            ? nil : Double(sa.intersection(sb).count) / Double(sa.union(sb).count)
        var gap: Int?
        if let da = a.releaseDate, let db = b.releaseDate {
            gap = abs(utcCalendar.component(.year, from: da) - utcCalendar.component(.year, from: db))
        }
        let era = gap.map { exp(-Double($0) / 8) }
        let score: Double
        switch (overlap, era) {
        case let (o?, e?): score = 0.6 * o + 0.4 * e
        case let (o?, nil): score = o
        case let (nil, e?): score = e
        case (nil, nil): return nil
        }
        return MixReasons.Genre(overlap: overlap, yearGap: gap, score: score)
    }
}
