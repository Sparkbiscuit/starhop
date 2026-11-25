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

    @Test("The analyzer's doubled readings, 156 to 190 in the default range, never move while the range stays")
    func fastReadingsStay() {
        let standard = SyncedSettings.defaultTempoFoldRange
        for bpm in stride(from: 78.0, through: 190.0, by: 0.5) {
            #expect(TempoFold.analyzerReads(bpm, under: standard), "\(bpm)")
            #expect(TempoFold.refold(bpm, to: standard) == nil, "\(bpm) moved with no change of range")
            #expect(TempoFold.refold(bpm, from: standard, to: standard) == nil, "\(bpm) moved re-picking the range")
        }
        #expect(TempoFold.refold(190.5, to: standard) == 95.25, "past the analyzer's ceiling, it couldn't be a reading")
        #expect(TempoFold.refold(60, to: standard) == 120)
        // A range whose top is past 190 has no doubled readings above it.
        #expect(!TempoFold.isFastReading(200, under: 100..<200))
        #expect(TempoFold.isFastReading(174, under: 85..<170))
    }

    @Test("A change of range keeps a doubled reading the new range can read, and puts the rest back exactly")
    func changeOfRange() {
        let standard = SyncedSettings.defaultTempoFoldRange
        // Into drum and bass: half time doubles; 174 is in range.
        #expect(TempoFold.refold(87, from: standard, to: 100..<200) == 174)
        #expect(TempoFold.refold(174, from: standard, to: 100..<200) == nil)
        // And back: what was folded there comes back.
        #expect(TempoFold.refold(174, from: 100..<200, to: standard) == 87)
        // A doubled 174 read under 78 to 156 is still one under 85 to 170 and 70 to 140: it stays.
        #expect(TempoFold.refold(174, from: standard, to: 85..<170) == nil)
        #expect(TempoFold.refold(174, from: standard, to: 70..<140) == nil)
        // A plain 150 under 78 to 156 halves into 70 to 140; a plain 165 under 85 to 170 halves back into 78 to 156.
        #expect(TempoFold.refold(150, from: standard, to: 70..<140) == 75)
        #expect(TempoFold.refold(165, from: 85..<170, to: standard) == 82.5)
        // Round trips through every preset, for tempos read in range, land where they started.
        for bpm in [78.0, 87.0, 99.5, 124.0, 140.0, 150.0, 155.9] {
            for other in TempoFold.presets {
                let there = TempoFold.refold(bpm, from: standard, to: other) ?? bpm
                let back = TempoFold.refold(there, from: other, to: standard) ?? there
                #expect(back == bpm, "\(bpm) via \(other)")
            }
        }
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
        #expect(song(.previewEstimate).refoldingAnalyzerTempo(to: 100..<200)?.bpm?.value == 174)
        #expect(song(.fullTrackAnalysis).refoldingAnalyzerTempo(to: 100..<200)?.bpm?.candidates == [87, 174])
        for source in ValueSource.allCases where source != .previewEstimate && source != .fullTrackAnalysis {
            #expect(song(source).refoldingAnalyzerTempo(to: 100..<200) == nil, "\(source)")
        }
        let overridden = song(.previewEstimate, override: 88).refoldingAnalyzerTempo(to: 100..<200)
        #expect(overridden?.bpmOverride == 88)
        #expect(song(.previewEstimate).refoldingAnalyzerTempo(to: 78..<156) == nil, "in range already")
    }
}
