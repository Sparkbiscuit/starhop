import Foundation
import StarhopAnalysis

/// What the app would store of a preview set's tempos. The BPM metrics judge every tempo the analyzer read;
/// the app stores a preview's only when the beat is sure (`Analyzer.keepsPreviewTempo`), so a wrong tempo
/// read from a drumless stretch never reaches a song. This counts both sides of that gate over the counted
/// tempos: what's kept and how much of it is wrong, and what's withheld and how much of that was right.
/// Whole files keep every tempo they read, so their sets don't print it.
public struct StoredTempos: Sendable, Hashable {
    /// Songs with a counted tempo.
    public var n = 0
    /// Tempos the app would store, and of those, the ones not within 2% (strict) and the ones not even
    /// within 2% at double or half (folded).
    public var stored = 0
    public var storedStrictWrong = 0
    public var storedFoldedWrong = 0
    /// Tempos withheld (the song shows no BPM), and of those, the ones that were within 2% after all.
    public var withheld = 0
    public var withheldStrict = 0

    public init(_ tracks: [ScoredTrack]) {
        for t in tracks {
            guard let verdict = t.verdict else { continue }
            n += 1
            if Analyzer.keepsPreviewTempo(bpm: t.line.bpm, confidence: t.line.bpmConfidence) {
                stored += 1
                if verdict != .strict { storedStrictWrong += 1 }
                if !verdict.isFolded { storedFoldedWrong += 1 }
            } else {
                withheld += 1
                if verdict == .strict { withheldStrict += 1 }
            }
        }
    }
}

extension Scoring {
    /// `StoredTempos` over every scored song, or one split's.
    public func storedTempos(split: String? = nil) -> StoredTempos {
        StoredTempos(split.map { s in tracks.filter { $0.label.split == s } } ?? tracks)
    }
}

extension Report {
    /// The stored-tempo table for a preview set: kept and wrong, withheld and right, by split.
    static func storedTable(_ scoring: Scoring) -> String {
        let columns: [(String, StoredTempos)] = [
            ("pooled", scoring.storedTempos()),
            ("tuning", scoring.storedTempos(split: Split.tuning)),
            ("held-out", scoring.storedTempos(split: Split.heldout)),
        ]
        let rows: [[String]] = [
            ["tempos stored"] + columns.map { fraction($0.1.stored, $0.1.n) },
            ["stored and wrong, strict"] + columns.map { fraction($0.1.storedStrictWrong, $0.1.stored) },
            ["stored and wrong, folded"] + columns.map { fraction($0.1.storedFoldedWrong, $0.1.stored) },
            ["tempos withheld"] + columns.map { fraction($0.1.withheld, $0.1.n) },
            ["withheld but right, strict"] + columns.map { fraction($0.1.withheldStrict, $0.1.withheld) },
        ]
        return table(["stored", "pooled", "tuning", "held-out"], rows)
    }
}
