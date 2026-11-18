import Foundation

/// recorded.json: the last scores, set by set. The gate (RecordedTests) re-scores each set's cached
/// features and fails on a drop beyond `Gate`'s limits. Counts only; nothing machine-dependent.
public struct RecordedFile: Codable, Sendable {
    public struct Entry: Codable, Sendable, Hashable {
        /// The day it was recorded.
        public var recorded: String
        public var kind: LabelSet.Kind
        /// What the cached features were made with, as `Scoring.provenance` says.
        public var provenance: String
        /// "all", "tuning" and "heldout".
        public var scores: [String: Metrics]

        public init(recorded: String, kind: LabelSet.Kind, provenance: String, scores: [String: Metrics]) {
            self.recorded = recorded
            self.kind = kind
            self.provenance = provenance
            self.scores = scores
        }
    }

    public var format = 1
    public var sets: [String: Entry] = [:]

    public init() {}

    public static func read(_ url: URL = EvalPaths.recorded) throws -> RecordedFile {
        try JSONDecoder().decode(RecordedFile.self, from: Data(contentsOf: url))
    }

    public func write(to url: URL = EvalPaths.recorded) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try (encoder.encode(self) + Data("\n".utf8)).write(to: url, options: .atomic)
    }

    /// The entry a scoring run would record.
    public static func entry(for scoring: Scoring, on day: String) -> Entry {
        Entry(recorded: day, kind: scoring.labels.kind, provenance: scoring.provenance, scores: scoring.recordable)
    }

    public static func today() -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// The CI gate (docs/spec/bpm-key.md): a drop of more than 2 points in key exact, or 1 point in BPM (strict
/// or folded), against the last record, in any split, fails. A rise never fails; record it on purpose.
public enum Gate {
    public static let keyExactPoints = 2.0
    public static let bpmPoints = 1.0

    public struct Failure: Sendable, Hashable, CustomStringConvertible {
        public var set: String
        public var split: String
        public var metric: String
        public var recorded: String
        public var now: String

        public var description: String {
            "\(set), \(split): \(metric) was \(recorded), now \(now)"
        }
    }

    /// What no longer matches the record. Different counts come first: a changed song count or key count
    /// means the labels or the cache changed, and its percentages can't be compared.
    public static func check(set: String, recorded: RecordedFile.Entry, now: [String: Metrics]) -> [Failure] {
        var failures: [Failure] = []
        for split in recorded.scores.keys.sorted() {
            guard let before = recorded.scores[split] else { continue }
            guard let after = now[split] else {
                failures.append(Failure(set: set, split: split, metric: "scores", recorded: "present", now: "missing"))
                continue
            }
            let counts: [(String, Int, Int)] = [
                ("songs", before.songs, after.songs), ("songs with a tempo", before.bpmN, after.bpmN),
                ("confirmed keys", before.keyN, after.keyN),
            ]
            let changed = counts.filter { $0.1 != $0.2 }
            for (name, was, isNow) in changed {
                failures.append(Failure(set: set, split: split, metric: "count of \(name) (re-record on purpose)", recorded: "\(was)", now: "\(isNow)"))
            }
            guard changed.isEmpty else { continue }
            let limits: [(String, Double?, Double?, Double)] = [
                ("BPM within 2%, strict", before.bpmStrictPercent, after.bpmStrictPercent, bpmPoints),
                ("BPM within 2%, folded", before.bpmFoldedPercent, after.bpmFoldedPercent, bpmPoints),
                ("key exact", before.keyExactPercent, after.keyExactPercent, keyExactPoints),
            ]
            for (metric, was, isNow, allowed) in limits {
                guard let was, let isNow, isNow < was - allowed - 1e-9 else { continue }
                failures.append(Failure(
                    set: set, split: split, metric: "\(metric) fell by more than \(Int(allowed)) point\(allowed == 1 ? "" : "s")",
                    recorded: String(format: "%.1f%%", was), now: String(format: "%.1f%%", isNow)
                ))
            }
        }
        return failures
    }
}
