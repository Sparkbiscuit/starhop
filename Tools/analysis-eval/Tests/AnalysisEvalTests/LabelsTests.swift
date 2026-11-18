import AnalysisEval
import Foundation
import StarhopCore
import Testing

/// previews-71's labels were converted from the web harness's ground truth. The web file is still where the
/// sources live, so a drift between the two would be a quiet change of the truth.
@Suite("analysis-eval: previews-71 labels")
struct LabelsTests {
    static let groundTruth = EvalPaths.repo.appending(path: "web/tools/analyzer-eval/ground-truth.json")

    @Test(
        "The labels agree with web/tools/analyzer-eval/ground-truth.json: id, tempo, key, confirmed, split",
        .enabled(if: FileManager.default.fileExists(atPath: LabelsTests.groundTruth.path))
    )
    func agreesWithTheWebGroundTruth() throws {
        struct Web: Decodable {
            struct Track: Decodable {
                struct ITunes: Decodable { var trackId: Int }
                var artist: String
                var title: String
                var split: String
                var bpm: Double
                var key: String
                var keyDisputed: Bool
                var bpmDisputed: Bool
                var itunes: ITunes
            }
            var tracks: [Track]
        }
        let web = try JSONDecoder().decode(Web.self, from: Data(contentsOf: Self.groundTruth)).tracks
        let labels = try LabelSet.load("previews-71")
        #expect(labels.tracks.count == web.count)
        for (label, truth) in zip(labels.tracks, web) {
            #expect(label.id == String(truth.itunes.trackId), "\(truth.title): id")
            #expect(label.artist == truth.artist && label.title == truth.title, "\(truth.title): name")
            #expect(label.split == truth.split, "\(truth.title): split")
            #expect(label.bpm == truth.bpm, "\(truth.title): tempo")
            #expect(label.labelledKey == Camelot.parseKey(truth.key), "\(truth.title): key")
            #expect(label.hasConfirmedKey == !truth.keyDisputed, "\(truth.title): confirmed")
            #expect((label.countedBPM != nil) == !truth.bpmDisputed, "\(truth.title): tempo disputed")
        }
    }

    @Test("previews-71 holds RESULTS.md's counts: 71 songs, 59 tuning and 12 held out, 46 confirmed keys")
    func counts() throws {
        let labels = try LabelSet.load("previews-71")
        #expect(labels.kind == .preview)
        #expect(labels.tracks.count == 71)
        #expect(labels.tracks.filter { $0.split == Split.tuning }.count == 59)
        #expect(labels.tracks.filter { $0.split == Split.heldout }.count == 12)
        #expect(labels.tracks.filter(\.hasConfirmedKey).count == 46)
        #expect(labels.tracks.filter { $0.hasConfirmedKey && $0.split == Split.tuning }.count == 40)
    }
}
