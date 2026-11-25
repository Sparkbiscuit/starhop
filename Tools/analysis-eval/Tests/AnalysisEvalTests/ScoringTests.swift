import AnalysisEval
import Foundation
import StarhopAnalysis
import StarhopCore
import Testing

/// The metrics, on lines made by hand, so every number in a report can be checked against a count.
@Suite("analysis-eval: scoring")
struct ScoringTests {
    static func key(_ tonic: Int, _ mode: MusicalKey.Mode) -> MusicalKey {
        MusicalKey(tonic: tonic, mode: mode)
    }

    /// A feature line from JSON, the way a cache file holds it: this also reads the format the README
    /// documents. `candidates` follow the winner.
    static func line(
        _ id: String, bpm: Double, key: MusicalKey, candidates: [MusicalKey] = [], confidence: Double = 0.6
    ) throws -> FeatureLine {
        func keyJSON(_ k: MusicalKey) -> String { "{\"tonic\":\(k.tonic),\"mode\":\"\(k.mode.rawValue)\"}" }
        let ranked = ([key] + candidates).map { "{\"key\":\(keyJSON($0)),\"score\":0.5}" }.joined(separator: ",")
        let json = """
            {"format":1,"id":"\(id)","pipeline":"clip","decoder":"audiotoolbox","analyzerVersion":2,"seconds":30,
            "sampleRate":44100,"tempoRange":[78,156],"bpm":\(bpm),"bpmConfidence":0.8,"bpmCandidates":[{"bpm":\(bpm),"score":1}],
            "beatOffset":0.1,"key":\(keyJSON(key)),"keyConfidence":\(confidence),"keyCandidates":[\(ranked)],
            "tuningCents":0,"energy":5,"webEnergy":5,"loudness":-9,"measures":{"lufs":-9}}
            """
        return try JSONDecoder().decode(FeatureLine.self, from: Data(json.utf8))
    }

    static func label(
        _ id: String, bpm: Double? = 120, key: String? = "C major", confirmed: Bool? = nil, genre: String = "dance",
        split: String = "tuning", bpmDisputed: Bool? = nil
    ) -> Label {
        Label(id: id, artist: "A", title: id, genre: genre, split: split, bpm: bpm, bpmDisputed: bpmDisputed, key: key, keyConfirmed: confirmed)
    }

    // MARK: - Relations

    @Test("Key relations from a major truth", arguments: [
        (7, MusicalKey.Mode.major, MirexRelation.fifth), (5, .major, .fifth), (9, .minor, .relative), (0, .minor, .parallel),
        (2, .major, .wrong), (4, .minor, .wrong), (3, .minor, .wrong), (0, .major, .exact),
    ])
    func majorTruth(tonic: Int, mode: MusicalKey.Mode, expected: MirexRelation) {
        #expect(MirexRelation(estimate: Self.key(tonic, mode), truth: Self.key(0, .major)) == expected)
    }

    @Test("Key relations from a minor truth (A minor)", arguments: [
        (0, MusicalKey.Mode.major, MirexRelation.relative), (9, .major, .parallel), (4, .minor, .fifth), (2, .minor, .fifth),
        (3, .major, .wrong), (9, .minor, .exact), (11, .minor, .wrong),
    ])
    func minorTruth(tonic: Int, mode: MusicalKey.Mode, expected: MirexRelation) {
        #expect(MirexRelation(estimate: Self.key(tonic, mode), truth: Self.key(9, .minor)) == expected)
    }

    @Test("Tempo error classes: correct within 2%, a simple ratio within 4%, anything else other", arguments: [
        (128.0, 128.0, TempoError.correct), (130.0, 128.0, .correct), (131.5, 128.0, .other),
        (256.0, 128.0, .double), (64.0, 128.0, .half), (192.0, 128.0, .threeHalves), (85.3, 128.0, .twoThirds),
        (170.7, 128.0, .fourThirds), (96.0, 128.0, .threeQuarters),
        // The two the art director saw: 128 read as 176 is 11/8 (close to 4/3), 126 read as 89 is a 0.71 nobody names.
        (176.0, 128.0, .fourThirds), (89.0, 126.0, .other), (0.0, 128.0, .other),
    ])
    func tempoErrorClasses(estimate: Double, truth: Double, expected: TempoError) {
        #expect(TempoError(estimate: estimate, truth: truth) == expected, "\(estimate) against \(truth)")
    }

    @Test("The report counts each tempo error class, and the songs table names each song's")
    func tempoErrorReport() throws {
        let labels = LabelSet(set: "t", kind: .preview, about: "", tracks: [
            Self.label("a", bpm: 128, key: nil), Self.label("b", bpm: 128, key: nil), Self.label("c", bpm: 128, key: nil),
            Self.label("d", bpm: 126, key: nil, split: "heldout"), Self.label("e", bpm: nil, key: "C major"),
        ])
        let lines = try [
            Self.line("a", bpm: 128, key: Self.key(0, .major)), Self.line("b", bpm: 256, key: Self.key(0, .major)),
            Self.line("c", bpm: 176, key: Self.key(0, .major)), Self.line("d", bpm: 89, key: Self.key(0, .major)),
            Self.line("e", bpm: 100, key: Self.key(0, .major)),
        ]
        let scoring = Scoring(labels: labels, lines: lines)
        let all = scoring.tempoErrors()
        #expect(all.n == 4, "a song with no published tempo isn't counted")
        #expect(all[.correct] == 1 && all[.double] == 1 && all[.fourThirds] == 1 && all[.other] == 1)
        #expect(scoring.tempoErrors(split: Split.heldout)[.other] == 1)
        let report = Report.render(scoring)
        #expect(report.contains("Tempo errors") && report.contains("x4/3") && report.contains("x1/2"))
        let songs = Report.songs(scoring)
        #expect(songs.contains("x2") && songs.contains("1.375") && songs.contains("0.706"), "the ratio is listed")
    }

    @Test("MIREX weights are 1, 0.5, 0.3, 0.2 and 0; only parallel and wrong are clashes")
    func weights() {
        #expect(MirexRelation.allCases.map(\.weight) == [1, 0.5, 0.3, 0.2, 0])
        #expect(MirexRelation.allCases.filter(\.isClash) == [.parallel, .wrong])
    }

    // MARK: - Tempo

    @Test("BPM: strict within 2%, folded at double or half, otherwise wrong")
    func tempo() {
        #expect(BPMVerdict(estimate: 126, truth: 126) == .strict)
        #expect(BPMVerdict(estimate: 128.4, truth: 126) == .strict)
        #expect(BPMVerdict(estimate: 128.6, truth: 126) == .wrong)
        #expect(BPMVerdict(estimate: 87, truth: 174) == .folded)
        #expect(BPMVerdict(estimate: 154.4, truth: 77) == .folded)
        #expect(BPMVerdict(estimate: 116, truth: 171) == .wrong)
        #expect(BPMVerdict(estimate: 0, truth: 120) == .wrong)
        #expect(BPMVerdict.folded.isFolded && BPMVerdict.strict.isFolded && !BPMVerdict.wrong.isFolded)
    }

    // MARK: - Metrics

    @Test("Counts, MIREX, top two and three, clash, and the unconfirmed keys left out")
    func metrics() throws {
        let c = Self.key(0, .major)
        let labels = LabelSet(set: "t", kind: .preview, about: "", tracks: [
            Self.label("exact", bpm: 120, key: "C major"),
            Self.label("second", bpm: 120, key: "C major"),
            Self.label("third", bpm: 120, key: "C major"),
            Self.label("fifthAway", bpm: 120, key: "C major"),
            Self.label("parallel", bpm: 120, key: "C major"),
            Self.label("wrong", bpm: 120, key: "C major"),
            Self.label("disputed", bpm: 120, key: "C major", confirmed: false),
            Self.label("noKey", bpm: 120, key: nil),
        ])
        let lines = try [
            Self.line("exact", bpm: 120, key: c),
            Self.line("second", bpm: 60, key: Self.key(2, .major), candidates: [c]),
            Self.line("third", bpm: 90, key: Self.key(2, .major), candidates: [Self.key(4, .major), c]),
            Self.line("fifthAway", bpm: 120, key: Self.key(7, .major)),
            Self.line("parallel", bpm: 120, key: Self.key(0, .minor)),
            Self.line("wrong", bpm: 120, key: Self.key(1, .major)),
            Self.line("disputed", bpm: 120, key: c),
            Self.line("noKey", bpm: 120, key: Self.key(5, .minor)),
        ]
        let scoring = Scoring(labels: labels, lines: lines)
        let m = scoring.all
        #expect(m.songs == 8)
        // Tempo: six strict (all but second, which is half, and third, which is neither), seven folded.
        #expect(m.bpmN == 8)
        #expect(m.bpmStrict == 6)
        #expect(m.bpmFolded == 7)
        // Keys: six confirmed (the disputed one and the no-key one aren't), seven with a label.
        #expect(m.keyN == 6)
        #expect(m.keyAllN == 7)
        #expect(m.keyExact == 1)
        #expect(m.keyAllExact == 2)
        #expect(m.keyTop2 == 2)
        #expect(m.keyTop3 == 3)
        #expect(m.fifth == 1 && m.parallel == 1)
        #expect(m.wrong == 3)
        #expect(m.relative == 0)
        #expect(m.clash == 4)
        #expect(abs(m.mirex - (1 + 0.5 + 0.2) / 6) < 1e-12)
        #expect(m.keyExactPercent.map { abs($0 - 100.0 / 6) < 1e-9 } == true)
    }

    @Test("A disputed tempo is left out of the BPM metrics, and a no-key answer is never exact")
    func disputedAndSilent() throws {
        let labels = LabelSet(set: "t", kind: .file, about: "", tracks: [
            Self.label("a", bpm: 120, key: "C major", bpmDisputed: true),
            Self.label("b", bpm: 120, key: "C major"),
        ])
        let lines = try [
            Self.line("a", bpm: 999, key: Self.key(0, .major)),
            Self.line("b", bpm: 120, key: Self.key(0, .major), confidence: 0),
        ]
        let m = Scoring(labels: labels, lines: lines).all
        #expect(m.bpmN == 1 && m.bpmStrict == 1)
        #expect(m.keyN == 2 && m.keyExact == 1 && m.wrong == 1)
    }

    @Test("Splits and genres group the same tracks, the planned four always listed")
    func grouping() throws {
        let labels = LabelSet(set: "t", kind: .preview, about: "", tracks: [
            Self.label("a", genre: "dance", split: "tuning"),
            Self.label("b", genre: "pop", split: "heldout"),
            Self.label("c", genre: "rock", split: "tuning"),
        ])
        let lines = try ["a", "b", "c"].map { try Self.line($0, bpm: 120, key: Self.key(0, .major)) }
        let scoring = Scoring(labels: labels, lines: lines)
        #expect(scoring.metrics(split: Split.tuning).songs == 2)
        #expect(scoring.metrics(split: Split.heldout).songs == 1)
        #expect(scoring.metrics(genre: "rock").songs == 1)
        #expect(scoring.metrics(genre: "german-rap").songs == 0)
        #expect(labels.genres == ["dance", "pop", "hip-hop", "german-rap", "rock"])
    }

    @Test("A train split gets its own column and record, and never counts in the pooled numbers or the genre table")
    func trainIsKeptApart() throws {
        let labels = LabelSet(set: "t", kind: .file, about: "", tracks: [
            Self.label("a", bpm: nil, key: "C major", genre: "pop", split: "train"),
            Self.label("b", bpm: nil, key: "C major", genre: "pop", split: "tuning"),
            Self.label("c", bpm: nil, key: "A minor", genre: "pop", split: "heldout"),
        ])
        let lines = try [
            Self.line("a", bpm: 120, key: Self.key(0, .major)), Self.line("b", bpm: 120, key: Self.key(0, .major)),
            Self.line("c", bpm: 120, key: Self.key(0, .major)),
        ]
        let scoring = Scoring(labels: labels, lines: lines)
        #expect(scoring.hasTrain)
        #expect(scoring.metrics(split: Split.train).songs == 1 && scoring.metrics(split: Split.train).keyExact == 1)
        #expect(scoring.all.songs == 2, "pooled leaves the training song out")
        #expect(scoring.all.keyN == 2 && scoring.all.keyExact == 1)
        #expect(scoring.metrics(genre: "pop").songs == 2)
        #expect(Set(scoring.recordable.keys) == ["all", Split.train, Split.tuning, Split.heldout])
        #expect(Report.render(scoring).contains("train"))

        // A set without a train split records the three it always did.
        let plain = Scoring(labels: LabelSet(set: "t", kind: .file, about: "", tracks: [Self.label("b", split: "tuning")]), lines: [try Self.line("b", bpm: 120, key: Self.key(0, .major))])
        #expect(!plain.hasTrain && Set(plain.recordable.keys) == ["all", Split.tuning, Split.heldout])
    }

    @Test("features --merge: new lines replace old ones with the same id and the file keeps the labels' order")
    func merging() throws {
        let dir = EvalPaths.repo.appending(path: "build/analysis-eval-tests/merge-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "features.jsonl")
        let order = ["c", "a", "b"]
        let first = [try Self.line("a", bpm: 100, key: Self.key(0, .major))]
        #expect(try FeatureFile.merge(first, into: url, order: order) == 1)
        let second = [try Self.line("b", bpm: 110, key: Self.key(1, .minor)), try Self.line("a", bpm: 128, key: Self.key(2, .major))]
        #expect(try FeatureFile.merge(second, into: url, order: order) == 2)
        #expect(try FeatureFile.merge([try Self.line("c", bpm: 90, key: Self.key(3, .major))], into: url, order: order) == 3)
        let lines = try FeatureFile.read(url)
        #expect(lines.map(\.id) == ["c", "a", "b"])
        #expect(lines.map(\.bpm) == [90, 128, 110], "a was replaced, not duplicated")
    }

    @Test("A label with no features is reported, not scored; a stray line is ignored")
    func joining() throws {
        let labels = LabelSet(set: "t", kind: .preview, about: "", tracks: [Self.label("a"), Self.label("b")])
        let scoring = Scoring(labels: labels, lines: try [Self.line("a", bpm: 120, key: Self.key(0, .major)), Self.line("z", bpm: 120, key: Self.key(0, .major))])
        #expect(scoring.tracks.count == 1)
        #expect(scoring.missing.map(\.id) == ["b"])
        #expect(scoring.unlabelled == ["z"])
    }

    @Test("The report prints every metric, with counts and targets")
    func report() throws {
        let labels = LabelSet(set: "t", kind: .preview, about: "", tracks: [Self.label("a"), Self.label("b", key: "A minor")])
        let lines = try [Self.line("a", bpm: 120, key: Self.key(0, .major)), Self.line("b", bpm: 60, key: Self.key(0, .major))]
        let text = Report.render(Scoring(labels: labels, lines: lines))
        for needle in [
            "BPM within 2%, folded", "BPM within 2%, strict", "Key exact", "MIREX", "top two", "top three", "Clash",
            "Analysis time", "pooled", "tuning", "held-out", "dance", "german-rap", "2/2  100.0%", "1/2  50.0%",
        ] {
            #expect(text.contains(needle), "the report has no \"\(needle)\"")
        }
        #expect(!text.contains("\u{2014}") && !text.contains("\u{2013}"))
    }

    // MARK: - Labels and the feature file

    @Test("Labels refuse a repeated id, a stray split and a key that won't read")
    func labelValidation() {
        func set(_ tracks: [Label]) -> LabelSet { LabelSet(set: "t", kind: .preview, about: "", tracks: tracks) }
        #expect(throws: LabelError.self) { try set([Self.label("a"), Self.label("a")]).validate() }
        #expect(throws: LabelError.self) { try set([Self.label("a", split: "test")]).validate() }
        #expect(throws: LabelError.self) { try set([Self.label("a", key: "H sharp")]).validate() }
        #expect(throws: LabelError.self) { try set([Self.label("a", bpm: nil, key: nil)]).validate() }
        #expect(throws: Never.self) { try set([Self.label("a"), Self.label("b", bpm: nil)]).validate() }
    }

    @Test("A feature line survives the file: written sorted, read back equal, ignoring fields it doesn't know")
    func fileRoundTrip() throws {
        let silent = Analyzer.analyze(samples: [Float](repeating: 0, count: 44100), sampleRate: 44100)
        let line = FeatureLine(id: "x", pipeline: "clip", decoder: "f32", sampleRate: 44100, tempoRange: 78..<156, result: silent, decodeMs: 1.5, analysisMs: 2.5)
        let data = try FeatureFile.encode([line, line])
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.split(separator: "\n").count == 2)
        #expect(text.hasPrefix("{\"analysisMs\":2.5,"))
        #expect(try FeatureFile.decode(data) == [line, line])
        let extended = text.replacingOccurrences(of: "{\"analysisMs\"", with: "{\"futureField\":[1,2,3],\"analysisMs\"")
        #expect(try FeatureFile.decode(Data(extended.utf8)).count == 2)
        #expect(throws: FeatureFileError.self) { try FeatureFile.decode(Data("not json\n".utf8)) }
    }

    @Test("A silent clip has no key to rank, so it can't be exact")
    func silentClip() throws {
        let silent = Analyzer.analyze(samples: [Float](repeating: 0, count: 44100), sampleRate: 44100)
        let line = FeatureLine(id: "x", pipeline: "clip", decoder: "f32", sampleRate: 44100, tempoRange: 78..<156, result: silent)
        #expect(line.rankedKeys.isEmpty)
    }
}
