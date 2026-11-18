import Foundation

/// "Can these two songs mix?" (docs/spec/mix-check.md): a band and the facts for one plain line of reasons.
///
/// Two layers, in this order:
/// 1. **Proven:** the pair is a saved transition (or a mashup). Its rating and notes say it; it's never scored.
/// 2. **Predicted:** `tempo × the weighted mean of the other factors`, as a band.
///
/// - **Tempo** is a gate: the best of ×1, ×2 and ×½, full marks to 2%, 0.6 at 4% and nothing from 16%. Up
///   to 13% a tempo change is a pitch ride, though: it can cost a pair Should work ("Needs a trick: pitch")
///   but never hides one, so the band is the rest of the pair's, at best Needs a trick, even where the score
///   has fallen further. Past the user's maximum pitch (6% by default) the band is Needs a trick at best.
/// - **Key** (0.45): the Camelot relation, with B shifted a semitone or two when that wins (a tenth off per
///   semitone), weighted by the lower key confidence, and halved for a cut, drop or spinback. A shift, or a
///   played key from the transition, makes the band "Needs a trick: key shift" at best.
/// - **Energy** (0.2): the step against the intended slope (0 for a pair on its own).
/// - **Your graph** (0.2): shared neighbours (Adamic-Adar), a two-song bridge, a saved reverse. Only when it
///   has something to say.
/// - **Genre and era** (0.15): genre and tag overlap, and the release-year gap.
///
/// Missing factors drop out and the weights renormalize; the reasons say which were used. With neither the
/// tempo nor the key known the band is `.unknown`. "Needs a trick" always names its trick; a pair in its
/// range with none to name is "Worth a try", and both say what set the band (`MixCheckResult.lead`).
/// Suggestions are hints, never verdicts: they're ranked, Unlikely is hidden, and a song with no tempo or no
/// key goes after every song that has both.
///
/// It returns values only; the app writes the words.
public enum MixCheck {
    public static let keyWeight = 0.45
    public static let energyWeight = 0.2
    public static let graphWeight = 0.2
    public static let genreWeight = 0.15
    /// Half or double time scores this much of the tempo line.
    public static let halfDoubleFactor = 0.9

    public static let shouldWorkFrom = 0.75
    public static let needsTrickFrom = 0.5
    public static let hardFrom = 0.3

    /// The energy slope while a set builds (its first two thirds), per song.
    public static let buildSlope = 0.5

    /// Where and how the pair is being asked about. The default is a pair on its own, with the default
    /// settings and no transitions.
    public struct Context: Sendable {
        /// Nick's saved transitions: the proven layer and the graph factor. Nil leaves both out.
        public var graph: TransitionGraph?
        /// The most pitch change before a pair needs the pitch trick, in percent (default 6).
        public var maxPitchPercent: Double
        /// With key lock off, the tempo change moves B's key.
        public var assumesKeyLock: Bool
        /// The intended energy change at this spot: 0 for a pair on its own (`setSlope` for a set).
        public var energySlope: Double
        /// The technique planned for the pair: a cut, drop or spinback halves the key's weight.
        public var technique: Technique?
        /// The key the first song is played in for this hop, when not its own.
        public var fromKey: MusicalKey?
        /// The key the second song is played in for this hop, when not its own.
        public var toKey: MusicalKey?

        public init(
            graph: TransitionGraph? = nil,
            maxPitchPercent: Double = SyncedSettings.defaultMaxPitchPercent,
            assumesKeyLock: Bool = true,
            energySlope: Double = 0,
            technique: Technique? = nil,
            fromKey: MusicalKey? = nil,
            toKey: MusicalKey? = nil
        ) {
            self.graph = graph
            self.maxPitchPercent = maxPitchPercent
            self.assumesKeyLock = assumesKeyLock
            self.energySlope = energySlope
            self.technique = technique
            self.fromKey = fromKey
            self.toKey = toKey
        }

        /// With the synced settings' maximum pitch and key lock.
        public init(graph: TransitionGraph?, settings: SyncedSettings, energySlope: Double = 0) {
            self.init(
                graph: graph, maxPitchPercent: settings.maxPitchPercent, assumesKeyLock: settings.assumesKeyLock,
                energySlope: energySlope
            )
        }

        /// A pair on its own, with the default settings and no transitions.
        public static let standalone = Context()
    }

    // MARK: - One pair

    /// What the mix check says about playing `b` after `a`.
    public static func check(from a: Song, to b: Song, context: Context = .standalone) -> MixCheckResult {
        Prepared(a, context: context).check(b)
    }

    // MARK: - Suggestions

    /// What orders the predicted songs in a list.
    public enum Ranking: Sendable, Hashable {
        /// The mix check's own score.
        case mixCheck
        /// The web's `compatScore` (tempo and Camelot), the baseline the spec measures against, with the mix
        /// check's score breaking its ties.
        case baseline
    }

    /// The order lists ship with. The spec's rule: if the mix check doesn't beat the baseline on hit@10
    /// (Tools/mixcheck-eval), ship the baseline's order with the mix check's bands and words. On Nick's
    /// library (2026-11-17, 32 songs, 14 transitions, 30 held-out pairs) the baseline found 13 in its top
    /// 10 and the mix check 10: the tempo gate zeroes his real links, which jump 11 to 13% in tempo.
    public static let shippedRanking = Ranking.baseline

    /// Every song in `songs` but `a` (and `excluded`, and deleted songs), ranked as a next song after `a`:
    /// proven first in the graph's order (rating, starred, oldest), then songs that have both a tempo and a
    /// key, best first by `ranking`, then the rest the same way, then unknown; ties go to the score, the
    /// title, then the ID. Nothing is hidden: `suggestions` hides Unlikely.
    public static func ranked(
        after a: Song, among songs: [Song], excluding excluded: Set<String> = [], context: Context = .standalone,
        ranking: Ranking = shippedRanking
    ) -> [MixSuggestion] {
        let prepared = Prepared(a, context: context)
        let provenOrder = Dictionary(
            (context.graph?.outEdges(a.id) ?? []).enumerated().map { ($1.to, $0) }, uniquingKeysWith: { first, _ in first }
        )
        return sorted(around: a, among: songs, excluding: excluded, ranking: ranking, provenOrder: provenOrder) { song in
            (prepared.check(song), Camelot.compatScore(a.effectiveKey, song.effectiveKey, a.effectiveBPM, song.effectiveBPM))
        }
    }

    /// Every song in `songs` but `b` (and `excluded`, and deleted songs), ranked as a song to play before
    /// `b`: each is checked as `check(from: song, to: b)`, the candidate first, and the list is ordered as
    /// `ranked(after:)` orders its own, proven first in the graph's order of what leads into `b`. Nothing is
    /// hidden: `suggestions(before:)` hides Unlikely.
    public static func ranked(
        before b: Song, among songs: [Song], excluding excluded: Set<String> = [], context: Context = .standalone,
        ranking: Ranking = shippedRanking
    ) -> [MixSuggestion] {
        let provenOrder = Dictionary(
            (context.graph?.inEdges(b.id) ?? []).enumerated().map { ($1.from, $0) }, uniquingKeysWith: { first, _ in first }
        )
        return sorted(around: b, among: songs, excluding: excluded, ranking: ranking, provenOrder: provenOrder) { song in
            (
                Prepared(song, context: context).check(b),
                Camelot.compatScore(song.effectiveKey, b.effectiveKey, song.effectiveBPM, b.effectiveBPM)
            )
        }
    }

    /// Up to `limit` songs to play before `b`, ranked as `ranked(before:)` ranks them, without Unlikely and
    /// unknown pairs.
    public static func suggestions(
        before b: Song, among songs: [Song], excluding excluded: Set<String> = [], limit: Int = 10,
        context: Context = .standalone, ranking: Ranking = shippedRanking
    ) -> [MixSuggestion] {
        guard limit > 0 else { return [] }
        return Array(ranked(before: b, among: songs, excluding: excluded, context: context, ranking: ranking)
            .lazy
            .filter { $0.result.band.isSuggestible }
            .prefix(limit))
    }

    /// The order both directions share: proven first by `provenOrder`, then songs with both a tempo and a
    /// key, best first by `ranking`, then the rest the same way, then unknown; ties go to the score, the
    /// title, then the ID. `checked` gives a candidate's result and its baseline score, each worked out in
    /// the pair's own direction.
    private static func sorted(
        around song: Song, among songs: [Song], excluding excluded: Set<String>, ranking: Ranking,
        provenOrder: [String: Int], checked: (Song) -> (result: MixCheckResult, baseline: Double)
    ) -> [MixSuggestion] {
        var seen = excluded
        seen.insert(song.id)
        var scored: [(suggestion: MixSuggestion, complete: Bool, order: Double)] = []
        scored.reserveCapacity(songs.count)
        for candidate in songs where !candidate.isDeleted && seen.insert(candidate.id).inserted {
            let (result, baseline) = checked(candidate)
            let complete = result.reasons.tempo != nil && result.reasons.key != nil
            let order = switch ranking {
            case .mixCheck: result.score ?? -1
            case .baseline: baseline
            }
            scored.append((MixSuggestion(song: candidate, result: result), complete, order))
        }
        return scored.sorted { lhs, rhs in
            let (a, b) = (lhs.suggestion, rhs.suggestion)
            let (ba, bb) = (a.result.band, b.result.band)
            if (ba == .proven) != (bb == .proven) { return ba == .proven }
            if ba == .proven {
                return (provenOrder[a.song.id] ?? .max) < (provenOrder[b.song.id] ?? .max)
            }
            if (ba == .unknown) != (bb == .unknown) { return bb == .unknown }
            if lhs.complete != rhs.complete { return lhs.complete }
            if lhs.order != rhs.order { return lhs.order > rhs.order }
            let (sa, sb) = (a.result.score ?? -1, b.result.score ?? -1)
            if sa != sb { return sa > sb }
            if a.song.title != b.song.title { return a.song.title < b.song.title }
            return a.song.id < b.song.id
        }
        .map(\.suggestion)
    }

    /// Up to `limit` songs to play after `a`, ranked as `ranked` ranks them, without Unlikely and unknown
    /// pairs. Proven pairs come first; leave them out with `excluding` (or a context with no graph) for
    /// predictions alone.
    public static func suggestions(
        after a: Song, among songs: [Song], excluding excluded: Set<String> = [], limit: Int = 10,
        context: Context = .standalone, ranking: Ranking = shippedRanking
    ) -> [MixSuggestion] {
        guard limit > 0 else { return [] }
        return Array(ranked(after: a, among: songs, excluding: excluded, context: context, ranking: ranking)
            .lazy
            .filter { $0.result.band.isSuggestible }
            .prefix(limit))
    }

    // MARK: - Sets

    /// The intended energy change from the song at `index` to the next one in a set of `count` songs. With an
    /// energy shape (target energies, evenly spread over the set) it's the shape's change between the two
    /// spots; without one the set builds through its first two thirds (`buildSlope` a song), then holds.
    public static func setSlope(at index: Int, count: Int, energyShape: [Double]? = nil) -> Double {
        guard count > 1, index >= 0, index < count - 1 else { return 0 }
        let t0 = Double(index) / Double(count - 1)
        let t1 = Double(index + 1) / Double(count - 1)
        if let shape = energyShape?.filter(\.isFinite), shape.count >= 2 {
            func value(_ t: Double) -> Double {
                let x = t * Double(shape.count - 1)
                let i = min(shape.count - 2, max(0, Int(x.rounded(.down))))
                return shape[i] + (shape[i + 1] - shape[i]) * (x - Double(i))
            }
            return value(t1) - value(t0)
        }
        return (t0 + t1) / 2 < 2.0 / 3 ? buildSlope : 0
    }

    // MARK: - The work

    /// The first song's side, worked out once for any number of second songs.
    struct Prepared {
        let a: Song
        let context: Context
        let neighboursOfA: Set<String>?
        let stylesOfA: Set<String>

        init(_ a: Song, context: Context) {
            self.a = a
            self.context = context
            neighboursOfA = context.graph.map { MixCheck.neighbours(a.id, in: $0) }
            stylesOfA = MixCheck.styles(a)
        }

        func check(_ b: Song) -> MixCheckResult {
            let tempo = MixCheck.tempo(a.effectiveBPM, b.effectiveBPM, maxPitchPercent: context.maxPitchPercent)
            let key = MixCheck.key(
                a, b, fromKey: context.fromKey, toKey: context.toKey, tempo: tempo, assumesKeyLock: context.assumesKeyLock
            )
            let energy = MixCheck.energy(a, b, slope: context.energySlope)
            let genre = MixCheck.genre(a, b, stylesOfA: stylesOfA)

            if let graph = context.graph, let edge = graph.outEdges(a.id).first(where: { $0.to == b.id }) {
                // Proven: the facts, never a score.
                let reasons = MixReasons(tempo: tempo, key: key, energy: energy, graph: nil, genre: genre)
                return MixCheckResult(band: .proven, score: nil, trick: nil, reasons: reasons, transition: edge.transition)
            }
            let graphFactor = context.graph.flatMap { MixCheck.graph(a.id, b.id, in: $0, neighboursOfA: neighboursOfA) }
            let reasons = MixReasons(tempo: tempo, key: key, energy: energy, graph: graphFactor, genre: genre)
            guard tempo != nil || key != nil else {
                return MixCheckResult(band: .unknown, score: nil, trick: nil, reasons: reasons)
            }

            let keyWeight = MixCheck.keyWeight * (context.technique?.masksKeyClash == true ? 0.5 : 1)
            var weighted = 0.0
            var weights = 0.0
            for (score, weight) in [
                (key?.score, keyWeight), (energy?.score, MixCheck.energyWeight),
                (graphFactor?.score, MixCheck.graphWeight), (genre?.score, MixCheck.genreWeight),
            ] {
                guard let score else { continue }
                weighted += weight * score
                weights += weight
            }
            let mean = weights > 0 ? weighted / weights : 1
            let score = min(1, max(0, (tempo?.score ?? 1) * mean))

            let scored = MixBand(score: score)
            var band = scored
            // A pitch ride: within `pitchRideLimit` a tempo change can cost a pair Should work, never more.
            // The band is then the rest of the pair's (the mean's), at best Needs a trick. Past the limit the
            // tempo gates the score as before.
            var ridesPitch = false
            if let tempo, tempo.pitch > 2, tempo.pitch <= MixCheck.pitchRideLimit {
                let rest = max(MixBand(score: mean), .needsTrick)
                if rest < band {
                    band = rest
                    ridesPitch = rest == .needsTrick
                }
            }
            let overMax = tempo?.isOverMaxPitch ?? false
            let shifted = key?.isShifted ?? false
            if band == .shouldWork, overMax || shifted {
                band = .needsTrick
            }
            var trick: MixTrick?
            var lead: MixCheckResult.Lead?
            if band == .needsTrick {
                if overMax || ridesPitch {
                    (trick, lead) = (.pitch, .tempo)
                } else if shifted {
                    (trick, lead) = (.keyShift, key?.shift != 0 ? .keyShift : .key)
                } else {
                    // The weakest of what a trick can fix: a stretch of tempo wants the pitch; a key that
                    // doesn't fit, or a leap in energy, wants a cut.
                    var weakest: (score: Double, trick: MixTrick, lead: MixCheckResult.Lead)?
                    func consider(_ score: Double, _ candidate: MixTrick, _ factor: MixCheckResult.Lead) {
                        if weakest == nil || score < weakest!.score { weakest = (score, candidate, factor) }
                    }
                    if let tempo, tempo.pitch > 2 { consider(tempo.score, .pitch, .tempo) }
                    if let key, let base = MixCheck.baseKeyScore(key.relation), base < 0.6 { consider(base, .cut, .key) }
                    if let energy, energy.score < 0.5 { consider(energy.score, .cut, .energy) }
                    if let weakest {
                        (trick, lead) = (weakest.trick, weakest.lead)
                    } else {
                        // Nothing a trick fixes holds it back: "Worth a try", led by what does, the factor
                        // with the most weight missing.
                        band = .worthATry
                        var most: (shortfall: Double, lead: MixCheckResult.Lead)?
                        for (factor, score, weight) in [
                            (MixCheckResult.Lead.key, key?.score, keyWeight), (.energy, energy?.score, MixCheck.energyWeight),
                            (.genre, genre?.score, MixCheck.genreWeight),
                        ] {
                            guard let score else { continue }
                            let shortfall = weight * (1 - score)
                            if shortfall > (most?.shortfall ?? 0) { most = (shortfall, factor) }
                        }
                        lead = most?.lead
                    }
                }
            }
            return MixCheckResult(band: band, score: score, trick: trick, reasons: reasons, lead: lead)
        }
    }
}
