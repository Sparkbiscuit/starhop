import Foundation
import Testing
@testable import StarhopCore

@Suite("Tempo folding")
struct TempoFoldTests {
    @Test("Doubles or halves into the range, and leaves a tempo in range alone")
    func folds() {
        #expect(TempoFold.fold(87, into: 100..<200) == 174)
        #expect(TempoFold.fold(174, into: 78..<156) == 87)
        #expect(TempoFold.fold(43.5, into: 100..<200) == 174)
        #expect(TempoFold.fold(124, into: 78..<156) == 124)
        #expect(TempoFold.fold(156, into: 78..<156) == 78, "the top is open")
        #expect(TempoFold.fold(70, into: 70..<140) == 70)
    }

    @Test("Folding twice is folding once, and there and back is where it started")
    func idempotentAndExact() {
        for bpm in [61.7, 87.0, 123.456, 140.0, 172.5, 199.99] {
            for range in TempoFold.presets {
                let once = TempoFold.fold(bpm, into: range)
                #expect(once.flatMap { TempoFold.fold($0, into: range) } == once)
                for other in TempoFold.presets {
                    let there = once.flatMap { TempoFold.fold($0, into: other) }
                    let back = there.flatMap { TempoFold.fold($0, into: range) }
                    #expect(back == once, "\(bpm) via \(other) back to \(range)")
                }
            }
        }
    }

    @Test("No fold for a tempo that isn't one, or a range too narrow to hold it")
    func noFold() {
        #expect(TempoFold.fold(0, into: 78..<156) == nil)
        #expect(TempoFold.fold(-120, into: 78..<156) == nil)
        #expect(TempoFold.fold(.nan, into: 78..<156) == nil)
        #expect(TempoFold.fold(.infinity, into: 78..<156) == nil)
        #expect(TempoFold.fold(160, into: 100..<150) == nil)
    }

    @Test("Every preset is an octave and the default is one of them")
    func presets() {
        for range in TempoFold.presets { #expect(range.upperBound == range.lowerBound * 2) }
        #expect(TempoFold.presets.contains(SyncedSettings.defaultTempoFoldRange))
    }

    @Test("Only the analyzer's tempos move; a song's override never does")
    func onlyTheAnalyzers() {
        let date = Date(timeIntervalSince1970: 0)
        func song(_ source: ValueSource, override: Double? = nil) -> Song {
            Song(
                id: "s", title: "s", artist: "a",
                bpm: ResolvedValue(value: 87, source: source, confidence: 0.5, candidates: [87, 174], date: date, analyzerVersion: 4),
                bpmOverride: override
            )
        }
        #expect(song(.previewEstimate).refoldingAnalyzerTempo(into: 100..<200)?.bpm?.value == 174)
        #expect(song(.fullTrackAnalysis).refoldingAnalyzerTempo(into: 100..<200)?.bpm?.candidates == [87, 174])
        for source in ValueSource.allCases where source != .previewEstimate && source != .fullTrackAnalysis {
            #expect(song(source).refoldingAnalyzerTempo(into: 100..<200) == nil, "\(source)")
        }
        let overridden = song(.previewEstimate, override: 88).refoldingAnalyzerTempo(into: 100..<200)
        #expect(overridden?.bpmOverride == 88)
        #expect(song(.previewEstimate).refoldingAnalyzerTempo(into: 78..<156) == nil, "in range already")
    }
}
