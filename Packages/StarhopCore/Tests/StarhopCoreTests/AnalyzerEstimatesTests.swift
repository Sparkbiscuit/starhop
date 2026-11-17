import Foundation
import Testing
@testable import StarhopCore

@Suite("Analyzer estimates and the source ladder")
struct AnalyzerEstimatesTests {
    let then = Date(timeIntervalSince1970: 1_794_000_000)
    let now = Date(timeIntervalSince1970: 1_795_000_000)
    let aMinor = MusicalKey(tonic: 9, mode: .minor)
    let cMajor = MusicalKey(tonic: 0, mode: .major)

    func estimate<V>(_ value: V, version: Int? = 2, confidence: Double = 0.6) -> ResolvedValue<V> {
        ResolvedValue(value: value, source: .previewEstimate, confidence: confidence, date: now, analyzerVersion: version)
    }

    func song(previewURL: String? = "https://example.com/p.m4a") -> Song {
        Song(id: "am:1", title: "Spring", artist: "Mr. Polska", previewURL: previewURL, addedAt: then)
    }

    @Test("An estimate fills a gap")
    func fillsGaps() {
        let applied = song().applyingEstimates(AnalyzerEstimates(bpm: estimate(155.0), key: estimate(aMinor), energy: estimate(10)))
        #expect(applied.bpm?.value == 155)
        #expect(applied.key?.value == aMinor)
        #expect(applied.energy?.value == 10)
        #expect(applied.energy?.analyzerVersion == 2)
    }

    @Test("Never replaces a better source, and never touches an override")
    func keepsBetterSources() {
        var s = song()
        s.bpm = ResolvedValue(value: 154.9, source: .djay, confidence: 0.95, date: then)
        s.key = ResolvedValue(value: cMajor, source: .fileTags, confidence: 0.5, date: then)
        s.energy = ResolvedValue(value: 7, source: .web, confidence: 0, date: then)
        s.bpmOverride = 77.5
        s.energyOverride = 9
        let applied = s.applyingEstimates(AnalyzerEstimates(bpm: estimate(155.0), key: estimate(aMinor), energy: estimate(10)))
        #expect(applied == s)
        #expect(applied.effectiveBPM == 77.5)
        #expect(applied.effectiveEnergy == 9)
    }

    @Test("A newer analyzer replaces an older one's estimate; an older one never replaces a newer")
    func versions() {
        let web = ResolvedValue(value: 8, source: .previewEstimate, confidence: 0, date: then)
        #expect(web.effectiveAnalyzerVersion == 1)
        #expect(ResolvedValue.keeping(web, orEstimate: estimate(5))?.value == 5)
        let v3 = estimate(6, version: 3)
        #expect(ResolvedValue.keeping(v3, orEstimate: estimate(5)) == v3)
    }

    @Test("The same reading changes nothing, not even the date")
    func sameReading() {
        let stored = ResolvedValue(value: 128.0, source: .previewEstimate, confidence: 0.7, date: then, analyzerVersion: 2)
        let again = ResolvedValue(value: 128.0, source: .previewEstimate, confidence: 0.7, date: now, analyzerVersion: 2)
        #expect(ResolvedValue.keeping(stored, orEstimate: again) == stored)
        let different = ResolvedValue(value: 127.0, source: .previewEstimate, confidence: 0.7, date: now, analyzerVersion: 2)
        #expect(ResolvedValue.keeping(stored, orEstimate: different) == different)
    }

    @Test("Another weak source of the same tier stays; a full-track analysis beats a preview")
    func sameTier() {
        let getSongBPM = ResolvedValue(value: 126.0, source: .getSongBPM, confidence: 0.5, date: then)
        #expect(ResolvedValue.keeping(getSongBPM, orEstimate: estimate(128.0)) == getSongBPM)
        let fullTrack = ResolvedValue(value: 128.0, source: .fullTrackAnalysis, confidence: 0.8, date: now, analyzerVersion: 2)
        #expect(ResolvedValue.keeping(estimate(127.0), orEstimate: fullTrack) == fullTrack)
        #expect(ResolvedValue.keeping(fullTrack, orEstimate: estimate(127.0)) == fullTrack)
    }

    @Test("Wants analysis for a gap or an older estimate, with a preview and no override")
    func wants() {
        #expect(song().wantsPreviewAnalysis(analyzerVersion: 2))
        #expect(!song(previewURL: nil).wantsPreviewAnalysis(analyzerVersion: 2))
        #expect(!song(previewURL: "").wantsPreviewAnalysis(analyzerVersion: 2))

        var done = song()
        done.bpm = estimate(155.0)
        done.key = estimate(aMinor)
        done.energy = estimate(10)
        #expect(!done.wantsPreviewAnalysis(analyzerVersion: 2))
        #expect(done.wantsPreviewAnalysis(analyzerVersion: 3))

        var seeded = done
        seeded.energy = ResolvedValue(value: 8, source: .previewEstimate, confidence: 0, date: then)
        #expect(seeded.wantsPreviewAnalysis(analyzerVersion: 2))
        seeded.energyOverride = 5
        #expect(!seeded.wantsPreviewAnalysis(analyzerVersion: 2))

        var djay = song()
        djay.bpm = ResolvedValue(value: 155, source: .djay, confidence: 0.95, date: then)
        djay.key = ResolvedValue(value: aMinor, source: .djay, confidence: 0.95, date: then)
        #expect(djay.wantsPreviewAnalysis(analyzerVersion: 2), "djay gives no energy")
        djay.energy = ResolvedValue(value: 7, source: .web, confidence: 0, date: then)
        #expect(!djay.wantsPreviewAnalysis(analyzerVersion: 2))

        var deleted = song()
        deleted.deletedAt = now
        #expect(!deleted.wantsPreviewAnalysis(analyzerVersion: 2))
    }

    @Test("The analyzer version round-trips, and a value without one encodes as before")
    func coding() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        let value = estimate(10, version: 2)
        let decoded = try decoder.decode(ResolvedValue<Int>.self, from: encoder.encode(value))
        #expect(decoded == value)
        let plain = ResolvedValue(value: 7, source: .djay, confidence: 0.9, date: then)
        let text = String(decoding: try encoder.encode(plain), as: UTF8.self)
        #expect(!text.contains("analyzerVersion"))
        #expect(try decoder.decode(ResolvedValue<Int>.self, from: Data(text.utf8)) == plain)
    }
}
