import Foundation
import StarhopCore

/// The hold-out test from docs/spec/mix-check.md, Evaluation.
///
/// For each of `folds` splits (seeded, so a run is repeatable), hide `holdOut` of the saved transitions. For
/// each hidden pair (A, B), rank every song in the library as a next song after A, with the transitions that
/// are left as Nick's graph, and record B's rank. Songs A already has a remaining saved transition into are
/// left out of every ranking: they're known, not predicted. A mashup counts as its saved direction.
public enum Evaluation {
    public enum Ranker: String, CaseIterable, Codable, Sendable {
        /// The web's `compatScore`, in the Song Picker's order (`NextSongRanking`).
        case baseline
        /// `MixCheck.ranked` by the mix check's own score, with the remaining transitions as the graph.
        case mixCheck
        /// What the app ships: `MixCheck.ranked` in `MixCheck.shippedRanking`'s order.
        case shipped
    }

    public struct Score: Codable, Sendable, Hashable {
        /// How often the hidden song was in the top 10.
        public var hitAt10: Double
        /// Its mean rank, from 1.
        public var meanRank: Double
        /// Mean reciprocal rank.
        public var mrr: Double
        public var trials: Int
    }

    public struct Report: Codable, Sendable, Hashable {
        public var data: String
        public var songs: Int
        public var transitions: Int
        public var folds: Int
        public var holdOut: Double
        public var seed: UInt64
        public var scores: [String: Score]

        public func score(_ ranker: Ranker) -> Score? {
            scores[ranker.rawValue]
        }
    }

    /// Ranks every candidate as a next song after `a`, best first, by ID, given the library, the known next
    /// songs to leave out and what's left of Nick's graph.
    public typealias RankFunction = @Sendable (_ a: Song, _ songs: [Song], _ known: Set<String>, _ graph: TransitionGraph) -> [String]

    public static func ranker(_ ranker: Ranker) -> RankFunction {
        switch ranker {
        case .baseline:
            { a, songs, known, _ in NextSongRanking.ranked(songs, relativeTo: a, direction: .next, excluding: known).map(\.id) }
        case .mixCheck:
            { a, songs, known, graph in
                MixCheck.ranked(
                    after: a, among: songs, excluding: known, context: MixCheck.Context(graph: graph), ranking: .mixCheck
                ).map(\.id)
            }
        case .shipped:
            { a, songs, known, graph in
                MixCheck.ranked(after: a, among: songs, excluding: known, context: MixCheck.Context(graph: graph)).map(\.id)
            }
        }
    }

    /// Reads a Starhop or Segue backup.
    public static func load(_ url: URL) throws -> LibrarySnapshot {
        let data = try Data(contentsOf: url)
        return try BackupFile.read(data).snapshot()
    }

    /// The baseline and the mix check, on the same folds.
    public static func run(
        _ library: LibrarySnapshot, data: String, folds: Int = 10, holdOut: Double = 0.2, seed: UInt64 = 1
    ) -> Report {
        let scores = run(
            library, rankers: Ranker.allCases.map { ($0.rawValue, ranker($0)) }, folds: folds, holdOut: holdOut, seed: seed
        )
        return Report(
            data: data, songs: library.songs.filter { !$0.isDeleted }.count, transitions: savedTransitions(library).count,
            folds: folds, holdOut: holdOut, seed: seed, scores: scores
        )
    }

    /// Live transitions between two different live songs.
    static func savedTransitions(_ library: LibrarySnapshot) -> [Transition] {
        let ids = Set(library.songs.filter { !$0.isDeleted }.map(\.id))
        return library.transitions.filter { !$0.isDeleted && $0.from != $0.to && ids.contains($0.from) && ids.contains($0.to) }
    }

    /// The scores for any named rankers, on the same folds.
    public static func run(
        _ library: LibrarySnapshot, rankers: [(String, RankFunction)], folds: Int = 10, holdOut: Double = 0.2,
        seed: UInt64 = 1
    ) -> [String: Score] {
        let songs = library.songs.filter { !$0.isDeleted }
        let byID = Dictionary(songs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let saved = savedTransitions(library)
        let hidden = max(1, Int((Double(saved.count) * holdOut).rounded()))

        var ranks: [String: [Int]] = [:]
        for fold in 0..<folds {
            var rng = SplitMix64(seed: seed &+ UInt64(fold) &* 0x9E37_79B9)
            let shuffled = saved.shuffled(using: &rng)
            let test = shuffled.prefix(hidden)
            let train = Array(shuffled.dropFirst(hidden))
            let graph = TransitionGraph(train)
            for pair in test {
                guard let a = byID[pair.from] else { continue }
                let known = Set(graph.outEdges(a.id).map(\.to))
                guard !known.contains(pair.to) else { continue }
                for (name, rank) in rankers {
                    if let index = rank(a, songs, known, graph).firstIndex(of: pair.to) {
                        ranks[name, default: []].append(index + 1)
                    }
                }
            }
        }
        var scores: [String: Score] = [:]
        for (name, _) in rankers {
            let list = ranks[name] ?? []
            let n = Double(max(1, list.count))
            scores[name] = Score(
                hitAt10: Double(list.filter { $0 <= 10 }.count) / n,
                meanRank: Double(list.reduce(0, +)) / n,
                mrr: list.reduce(0) { $0 + 1 / Double($1) } / n,
                trials: list.count
            )
        }
        return scores
    }

    /// Nick's enriched library in the main checkout: the spec's DJ notes with BPM, key and energy filled in.
    /// The plain "DJ notes.segue.json" has none, so tempo and key would drop out of every pair.
    public static let defaultData = URL(fileURLWithPath: "/Users/nichris/Desktop/Starhop/DJ notes.enriched.segue.json")

    /// recorded.json beside Package.swift.
    public static var recordURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "recorded.json")
    }

    public static func encode(_ report: Report) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(report) + Data("\n".utf8)
    }
}

/// splitmix64: a small seeded generator, the same on every Mac.
public struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
