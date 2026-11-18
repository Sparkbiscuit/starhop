import AnalysisEval
import Foundation
import Testing

/// The CI gate the spec asks for (docs/spec/bpm-key.md, The CI gate): re-score every recorded set from its
/// cached features and fail on a drop of more than 2 points in key exact, or 1 point in BPM. It reads labels
/// and feature lines only, so it needs no audio and runs anywhere.
///
/// It gates what runs after the cached features (pooling, the models). A DSP change shows up here only once
/// the cache is refreshed from audio: README, "The limit".
@Suite("analysis-eval: the recorded scores hold")
struct RecordedTests {
    static let recorded = (try? RecordedFile.read()) ?? RecordedFile()

    @Test("recorded.json holds at least one set")
    func hasRecord() {
        #expect(!Self.recorded.sets.isEmpty)
    }

    @Test("Each recorded set scores at least its record, in every split", arguments: Self.recorded.sets.keys.sorted())
    func holds(set: String) throws {
        let entry = try #require(Self.recorded.sets[set])
        let scoring = try Scoring.load(set)
        let failures = Gate.check(set: set, recorded: entry, now: scoring.recordable)
        #expect(failures.isEmpty, "\(failures.map(\.description).joined(separator: "; ")). A real gain or a change you meant: `analysis-eval score \(set) --record`.")
    }

    @Test("Every set with cached features is recorded, so none can slip past the gate")
    func everySetIsRecorded() {
        for set in LabelSet.available() {
            let cached = FileManager.default.fileExists(atPath: FeatureFile.url(set: set).path)
            #expect(!cached || Self.recorded.sets[set] != nil, "\(set) has cached features and no record")
        }
    }

    @Test("The cache is complete: a feature line for every label, none for a stranger, format 1")
    func cacheIsComplete() throws {
        for set in Self.recorded.sets.keys.sorted() {
            let scoring = try Scoring.load(set)
            #expect(scoring.missing.isEmpty, "\(set): no features for \(scoring.missing.map(\.display))")
            #expect(scoring.unlabelled.isEmpty, "\(set): features without a label: \(scoring.unlabelled)")
            #expect(scoring.lines.allSatisfy { $0.format == FeatureLine.currentFormat })
            #expect(Set(scoring.lines.map(\.id)).count == scoring.lines.count, "\(set): an id has two lines")
        }
    }

    @Test("Every set's labels validate")
    func labelsValidate() throws {
        for set in LabelSet.available() {
            _ = try LabelSet.load(set)
        }
    }

    // MARK: - The gate's own rules

    private func entry(_ metrics: Metrics) -> RecordedFile.Entry {
        RecordedFile.Entry(recorded: "2026-11-18", kind: .preview, provenance: "test", scores: ["all": metrics])
    }

    private func metrics(bpm: Int, bpmFolded: Int? = nil, key: Int, bpmN: Int = 100, keyN: Int = 50) -> Metrics {
        var m = Metrics()
        m.songs = bpmN
        m.bpmN = bpmN
        m.bpmStrict = bpm
        m.bpmFolded = bpmFolded ?? bpm
        m.keyN = keyN
        m.keyExact = key
        return m
    }

    @Test("A key exact drop of 2 points passes and more fails")
    func keyLimit() {
        let before = entry(metrics(bpm: 93, key: 31))  // 62%
        #expect(Gate.check(set: "s", recorded: before, now: ["all": metrics(bpm: 93, key: 30)]).isEmpty)  // 60%: 2.0 points
        #expect(Gate.check(set: "s", recorded: before, now: ["all": metrics(bpm: 93, key: 29)]).count == 1)  // 58%
        #expect(Gate.check(set: "s", recorded: before, now: ["all": metrics(bpm: 93, key: 35)]).isEmpty)  // a rise
    }

    @Test("A BPM drop of 1 point passes and more fails, strict and folded each")
    func bpmLimit() {
        let before = entry(metrics(bpm: 93, bpmFolded: 98, key: 31))
        #expect(Gate.check(set: "s", recorded: before, now: ["all": metrics(bpm: 92, bpmFolded: 97, key: 31)]).isEmpty)
        let strict = Gate.check(set: "s", recorded: before, now: ["all": metrics(bpm: 91, bpmFolded: 98, key: 31)])
        #expect(strict.map(\.metric).contains { $0.contains("strict") } && strict.count == 1)
        let folded = Gate.check(set: "s", recorded: before, now: ["all": metrics(bpm: 93, bpmFolded: 96, key: 31)])
        #expect(folded.map(\.metric).contains { $0.contains("folded") } && folded.count == 1)
    }

    @Test("A changed count fails, since the percentages can't be compared")
    func countsChange() {
        let before = entry(metrics(bpm: 93, key: 31))
        let failures = Gate.check(set: "s", recorded: before, now: ["all": metrics(bpm: 93, key: 31, bpmN: 99)])
        #expect(!failures.isEmpty)
        #expect(failures.allSatisfy { $0.metric.contains("count") })
    }

    @Test("A split that's recorded but no longer scored fails")
    func splitGone() {
        #expect(Gate.check(set: "s", recorded: entry(metrics(bpm: 93, key: 31)), now: [:]).count == 1)
    }
}
