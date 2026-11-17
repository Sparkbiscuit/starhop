import Foundation
import StarhopCore
import Testing
@testable import StarhopAnalysis

// The web's synthetic-signal tests (web/src/lib/audio/analyze.test.ts), with the same signals and bounds.

@Suite("Tempo and beat phase")
struct TempoTests {
    @Test("Finds 128 BPM and the beat offset on a kick track")
    func kicks128() {
        let a = Analyzer.analyze(channels: stereo(Synth.kicks(bpm: 128, offset: 0.137, seconds: 20)), sampleRate: Synth.rate)
        #expect(abs(a.bpm - 128) <= 0.2)
        #expect(Synth.distanceToGrid(a.beatOffset, offset: 0.137, period: 60 / 128) < 0.015)
        #expect(a.beatOffset >= 0 && a.beatOffset < 60 / 128)
        #expect(a.bpmConfidence > 0.5)
        #expect(a.bpmCandidates.first?.bpm == a.bpm)
        #expect(a.bpmCandidates.count >= 2)
    }

    @Test("Finds 95 BPM")
    func kicks95() {
        let a = Analyzer.analyze(channels: stereo(Synth.kicks(bpm: 95, offset: 0.137, seconds: 20)), sampleRate: Synth.rate)
        #expect(abs(a.bpm - 95) <= 0.2)
        #expect(Synth.distanceToGrid(a.beatOffset, offset: 0.137, period: 60 / 95) < 0.015)
    }

    @Test("Finds a tempo between whole numbers to 0.1 BPM")
    func fractional() {
        let a = Analyzer.analyze(channels: stereo(Synth.kicks(bpm: 123.5, offset: 0.05, seconds: 25)), sampleRate: Synth.rate)
        #expect(abs(a.bpm - 123.5) <= 0.15)
    }

    @Test("Folds 174 BPM to 87 by default, and reports 174 when the range allows it")
    func folding() {
        let clip = stereo(Synth.kicks(bpm: 174, offset: 0.137, seconds: 20))
        let folded = Analyzer.analyze(channels: clip, sampleRate: Synth.rate)
        #expect(abs(folded.bpm - 87) <= 0.2)
        #expect(Synth.distanceToGrid(folded.beatOffset, offset: 0.137, period: 60 / 174) < 0.015)
        #expect(folded.bpmCandidates.contains { abs($0.bpm - 174) < 0.5 })
        let fast = Analyzer.analyze(channels: clip, sampleRate: Synth.rate, tempoRange: 78..<200)
        #expect(abs(fast.bpm - 174) <= 0.2)
    }

    @Test("Works on mono samples")
    func mono() {
        let a = Analyzer.analyze(samples: Synth.kicks(bpm: 128, offset: 0.137, seconds: 15), sampleRate: Synth.rate)
        #expect(abs(a.bpm - 128) <= 0.2)
    }

    @Test("Works at 48 kHz")
    func rate48k() {
        // The same samples played at 48 kHz run 48/44.1 times faster.
        let a = Analyzer.analyze(samples: Synth.kicks(bpm: 120, offset: 0.2, seconds: 15), sampleRate: 48000)
        #expect(abs(a.bpm - 120 * 48000 / 44100) <= 0.3)
    }
}

@Suite("Key")
struct KeyTests {
    @Test("A minor from i, iv, v, i")
    func aMinor() {
        let clip = Synth.chords([Synth.triad(57, minor: true), Synth.triad(62, minor: true), Synth.triad(64, minor: true), Synth.triad(57, minor: true)], hold: 1.5, repeats: 2)
        let a = Analyzer.analyze(channels: stereo(clip), sampleRate: Synth.rate)
        #expect(a.key == MusicalKey(tonic: 9, mode: .minor))
        #expect(a.keyCandidates.first?.key == a.key)
        #expect(a.keyCandidates.count == 3)
        #expect(abs(a.tuningCents) < 8)
    }

    @Test("E flat major from I, IV, V, I")
    func eFlatMajor() {
        let clip = Synth.chords([Synth.triad(63, minor: false), Synth.triad(68, minor: false), Synth.triad(70, minor: false), Synth.triad(63, minor: false)], hold: 1.5, repeats: 2)
        #expect(Analyzer.analyze(channels: stereo(clip), sampleRate: Synth.rate).key == MusicalKey(tonic: 3, mode: .major))
    }

    @Test("C major tuned 30 cents sharp, with the tuning reported")
    func detuned() {
        let clip = Synth.chords([Synth.triad(60, minor: false), Synth.triad(65, minor: false), Synth.triad(67, minor: false), Synth.triad(60, minor: false)], hold: 1.5, repeats: 2, cents: 30)
        let a = Analyzer.analyze(channels: stereo(clip), sampleRate: Synth.rate)
        #expect(a.key == MusicalKey(tonic: 0, mode: .major))
        #expect(abs(a.tuningCents - 30) < 8)
    }
}

@Suite("Robustness and shape")
struct RobustnessTests {
    @Test("Silence gives no tempo or key, and energy 1")
    func silence() {
        let zero = [Float](repeating: 0, count: Int(Synth.rate) * 5)
        let a = Analyzer.analyze(channels: [zero, zero], sampleRate: Synth.rate)
        #expect(a.bpmConfidence == 0)
        #expect(a.keyConfidence == 0)
        #expect(a.energy == 1)
        #expect(a.isSilent)
        #expect(!a.hasTempo)
        #expect(a.loudness.isFinite)
    }

    @Test("Empty and very short clips don't crash")
    func shortClips() {
        _ = Analyzer.analyze(channels: [], sampleRate: Synth.rate)
        _ = Analyzer.analyze(channels: [[]], sampleRate: Synth.rate)
        _ = Analyzer.analyze(samples: [], sampleRate: 0)
        let a = Analyzer.analyze(samples: [Float](repeating: 0.1, count: 1000), sampleRate: Synth.rate)
        #expect(a.analyzerVersion == Analyzer.version)
        #expect(a.bpmConfidence == 0)
        #expect(!a.hasTempo)
    }

    @Test("A loud, busy clip rates above a quiet, sparse one")
    func energyOrder() {
        let quiet = Synth.kicks(bpm: 80, offset: 0, seconds: 12).map { $0 * 0.05 }
        var rnd = Synth.LCG(3)
        let loud = Synth.kicks(bpm: 140, offset: 0, seconds: 12).map { max(-1, min(1, $0 + Float(rnd.next() * 0.6))) }
        let q = Analyzer.analyze(channels: stereo(quiet), sampleRate: Synth.rate)
        let l = Analyzer.analyze(channels: stereo(loud), sampleRate: Synth.rate)
        #expect(l.energy > q.energy)
        #expect(l.loudness > q.loudness)
        #expect(q.energy >= 1 && l.energy <= 10)
    }

    @Test("A full-scale 997 Hz sine measures as BS.1770 says")
    func loudness() {
        let x = (0..<(Int(Synth.rate) * 3)).map { Float(sin(2 * Double.pi * 997 * Double($0) / Synth.rate)) }
        // One channel at 0 dBFS reads -3.01 LUFS; both channels of a stereo pair, 0.0.
        #expect(abs(Analyzer.analyze(samples: x, sampleRate: Synth.rate).loudness - -3.0) < 0.3)
        #expect(abs(Analyzer.analyze(channels: [x, x], sampleRate: Synth.rate).loudness) < 0.3)
    }

    @Test("A full track outranks a preview, and neither outranks the user's DJ software")
    func valueSources() {
        let fullTrack = Analyzer.valueSource(fullTrack: true)
        let preview = Analyzer.valueSource(fullTrack: false)
        #expect(fullTrack == .fullTrackAnalysis)
        #expect(preview == .previewEstimate)
        #expect(fullTrack.tier < preview.tier)
        #expect(fullTrack.tier > ValueSource.djay.tier)
    }
}

@Suite("Preview decoder")
struct PreviewDecoderTests {
    @Test("Decodes a stereo WAV from memory")
    func wav() throws {
        let left = Synth.kicks(bpm: 120, offset: 0.1, seconds: 3)
        let right = left.map { -$0 }
        let decoded = try PreviewDecoder.decode(Synth.wav([left, right]))
        #expect(decoded.sampleRate == 44100)
        #expect(decoded.channels.count == 2)
        #expect(decoded.channels[0].count == left.count)
        let worst = zip(decoded.channels[1], right).map { abs($0 - $1) }.max() ?? 1
        #expect(worst < 1e-3)
    }

    @Test("Refuses bytes that aren't audio")
    func garbage() {
        #expect(throws: PreviewDecodeError.self) {
            try PreviewDecoder.decode(Data("not a song".utf8))
        }
    }

    @Test("Stops at the time limit")
    func limit() throws {
        let clip = Synth.kicks(bpm: 120, offset: 0, seconds: 4)
        let decoded = try PreviewDecoder.decode(Synth.wav([clip]), maxSeconds: 2)
        #expect(decoded.channels.count == 1)
        #expect(decoded.channels[0].count == 88200)
    }
}

func stereo(_ x: [Float]) -> [[Float]] {
    [x, x]
}
