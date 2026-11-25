import Foundation
import StarhopCore
import Testing
@testable import StarhopAnalysis

/// What the analyzer reads under a tempo range and what the store keeps of it agree (`TempoFold`). Above the
/// range's top the analyzer reports a doubled tempo, up to `Params.fastMaxBPM`, when the off-beat is clearly
/// stronger: drum and bass at 174 in the default 78 to 156. The store once halved everything from 156 up, so
/// such a track read 174 and was written 87 (the code review, 2026-11-25).
@Suite("Tempo range: what the analyzer reads, the store keeps")
struct TempoRangeAgreementTests {
    @Test("The store's ceiling for a doubled reading is the analyzer's")
    func ceiling() {
        #expect(TempoFold.fastCeiling == Params.fastMaxBPM)
    }

    @Test("A track read at 174 under the default range is written at 174, and the launch pass leaves it")
    func doubledReadingKept() {
        let range = SyncedSettings.defaultTempoFoldRange
        let a = Analyzer.analyze(samples: Self.offbeatHeavy(), sampleRate: Synth.rate, tempoRange: range)
        #expect(abs(a.bpm - 174) <= 0.2, "the off-beat rule reads it double: \(a.bpm)")
        #expect(TempoFold.analyzerReads(a.bpm, under: range))
        let written = a.estimates(source: .previewEstimate, at: Date()).refolded(to: range)
        #expect(written.bpm?.value == a.bpm, "written as read")
        #expect(TempoFold.refold(a.bpm, to: range) == nil, "and the launch pass leaves it")
    }

    /// Kicks on the beats of 87 and a loud noise burst, a snare or a clap, on every off-beat: what drum and
    /// bass looks like to the octave rule.
    static func offbeatHeavy() -> [Float] {
        let rate = Synth.rate, seconds = 20.0, beat = 60.0 / 87
        var x = Synth.kicks(bpm: 87, offset: 0.1, seconds: seconds).map(Double.init)
        var seed: UInt64 = 7
        func noise() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(Int64(bitPattern: seed >> 1) % 2000) / 1000 - 1
        }
        var t = 0.1 + beat / 2
        while t < seconds {
            let start = Int(t * rate)
            for j in 0..<Int(0.08 * rate) where start + j < x.count {
                x[start + j] += noise() * exp(-Double(j) / rate / 0.03)
            }
            t += beat
        }
        let peak = x.map(abs).max() ?? 1
        return x.map { Float($0 * 0.9 / peak) }
    }
}
