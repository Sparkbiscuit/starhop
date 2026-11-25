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

    @Test("A result becomes preview estimates stamped with this analyzer's version; silence becomes none")
    func estimates() {
        let date = Date(timeIntervalSince1970: 1_795_000_000)
        let a = Analyzer.analyze(channels: stereo(Synth.kicks(bpm: 128, offset: 0.1, seconds: 12)), sampleRate: Synth.rate)
        let e = a.estimates(at: date)
        #expect(e.bpm?.value == a.bpm)
        #expect(e.bpm?.source == .previewEstimate)
        #expect(e.bpm?.analyzerVersion == Analyzer.version)
        #expect(e.bpm?.candidates.first == a.bpm)
        #expect(e.energy?.value == a.energy)
        #expect(e.energy?.date == date)
        #expect(a.estimates(source: .fullTrackAnalysis, at: date).bpm?.source == .fullTrackAnalysis)
        let zero = [Float](repeating: 0, count: Int(Synth.rate) * 4)
        #expect(Analyzer.analyze(channels: [zero, zero], sampleRate: Synth.rate).estimates(at: date).isEmpty)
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

    @Test("A preview keeps its tempo only when the beat is sure; a whole file keeps what it read")
    func weakPreviewTempo() {
        let date = Date(timeIntervalSince1970: 1_795_000_000)
        var a = Analyzer.analyze(channels: stereo(Synth.kicks(bpm: 128, offset: 0.1, seconds: 12)), sampleRate: Synth.rate)
        #expect(a.hasPreviewTempo)
        #expect(a.estimates(at: date).noTempo == nil)
        a.bpmConfidence = Analyzer.minPreviewTempoConfidence - 0.01
        #expect(a.hasTempo && !a.hasPreviewTempo)
        let preview = a.estimates(at: date)
        #expect(preview.bpm == nil)
        #expect(preview.noTempo == .previewEstimate)
        #expect(preview.key != nil && preview.energy != nil, "the key and energy still count")
        let whole = a.estimates(source: .fullTrackAnalysis, at: date)
        #expect(whole.bpm?.value == a.bpm)
        #expect(whole.noTempo == nil)
        a.bpmConfidence = Analyzer.minPreviewTempoConfidence
        #expect(a.estimates(at: date).bpm?.value == a.bpm)
        // No tempo at all from a clip that isn't silent says so too.
        a.bpm = 0
        #expect(a.estimates(at: date).noTempo == .previewEstimate)
        #expect(!Analyzer.keepsPreviewTempo(bpm: 0, confidence: 0.9))
    }

    @Test("Noise has no beat: a preview of it stores no tempo")
    func noisePreview() {
        var rnd = Synth.LCG(11)
        let noise = (0..<(Int(Synth.rate) * 20)).map { _ in Float(rnd.next() * 0.4) }
        let a = Analyzer.analyze(channels: [noise, noise], sampleRate: Synth.rate)
        #expect(!a.isSilent)
        #expect(a.bpmConfidence < Analyzer.minPreviewTempoConfidence, "confidence \(a.bpmConfidence)")
        #expect(a.estimates(at: Date(timeIntervalSince1970: 1_795_000_000)).bpm == nil)
    }

    @Test("Whole files have floors of their own; version 4 moved no floor (weak preview tempos are cleared in place), and version 5 only the whole-file key's")
    func versionsPerPipeline() {
        #expect(Analyzer.version == 5)
        #expect(Analyzer.fullTrackVersions == AnalyzerVersions(current: 5, bpm: 3, key: 5, energy: 3))
        #expect(Analyzer.versions == AnalyzerVersions(current: 5, bpm: 1, key: 1, energy: 2))
        // Every floor is a version that has been stamped, so a floor can't ask for a reading nobody can make.
        for versions in [Analyzer.versions, Analyzer.fullTrackVersions] {
            #expect(versions.current == Analyzer.version)
            #expect([versions.bpm, versions.key, versions.energy].allSatisfy { $0 <= Analyzer.version })
        }
        let date = Date(timeIntervalSince1970: 1_795_000_000)
        let a = Analyzer.analyze(channels: stereo(Synth.kicks(bpm: 128, offset: 0.1, seconds: 12)), sampleRate: Synth.rate)
        let whole = a.estimates(source: Analyzer.valueSource(fullTrack: true), at: date)
        // A whole-file reading is current against its own floors, so it isn't read again until they rise.
        #expect(whole.bpm.map { !$0.isEstimate(olderThan: Analyzer.fullTrackVersions.bpm) } == true)
        #expect(whole.key.map { !$0.isEstimate(olderThan: Analyzer.fullTrackVersions.key) } == true)
        #expect(whole.energy.map { !$0.isEstimate(olderThan: Analyzer.fullTrackVersions.energy) } == true)
    }
}

@Suite("Energy v2")
struct EnergyTests {
    /// The two songs Nick rated by ear, as the analyzer measured their previews.
    static var friendsNow: AnalysisFeatures {
        var f = AnalysisFeatures()
        f.lufs = -6.38
        f.peakLoudness = -5.97
        f.lowLevel = -8.46
        f.brightness = 408
        f.onsetRate = 6.34
        f.fluxMean = 0.174
        f.pulseClarity = 0.738
        f.doubleRatio = 0.932
        f.lowOffbeatRatio = 0.152
        f.kickConcentration = 5.56
        f.highShare = 0.03
        f.bpm = 145
        return f
    }

    static var spring: AnalysisFeatures {
        var f = AnalysisFeatures()
        f.lufs = -5.98
        f.peakLoudness = -4.37
        f.lowLevel = -5.87
        f.brightness = 687
        f.onsetRate = 5.5
        f.fluxMean = 0.157
        f.pulseClarity = 0.673
        f.doubleRatio = 0.866
        f.lowOffbeatRatio = 0.56
        f.kickConcentration = 3.76
        f.highShare = 0.041
        f.bpm = 155
        return f
    }

    @Test("Friends Now is about a 5 and Spring a 10, where the web said 8 for both")
    func anchors() {
        #expect(Energy.webRating(Self.friendsNow) == 8)
        #expect(Energy.webRating(Self.spring) == 8)
        #expect(Energy.rating(Self.friendsNow) == 5)
        #expect(Energy.rating(Self.spring) == 10)
        // Not on a rounding edge.
        #expect(abs(Energy.raw(Self.friendsNow) - 5) < 0.35)
        #expect(Energy.raw(Self.spring) > 9.8)
    }

    @Test("One kick a bar halves the felt tempo; a fast track read at half is felt at double")
    func feltTempo() {
        #expect(Energy.feltBPM(Self.friendsNow) == 72.5)
        #expect(Energy.feltBPM(Self.spring) == 155)
        var slow = Self.spring
        slow.bpm = 80
        slow.lowOffbeatRatio = 0.9
        slow.doubleRatio = 0.95
        #expect(Energy.feltBPM(slow) == 160)
        slow.lowOffbeatRatio = 0.3
        #expect(Energy.feltBPM(slow) == 80)
        // Half time only from 120 BPM.
        var hipHop = Self.friendsNow
        hipHop.bpm = 93
        #expect(Energy.feltBPM(hipHop) == 93)
    }

    @Test("Silence is 1, and every rating is 1 to 10")
    func bounds() {
        var silent = Self.spring
        silent.lufs = -70
        #expect(Energy.rating(silent) == 1)
        var loud = Self.spring
        loud.peakLoudness = 0
        loud.lowLevel = 0
        loud.brightness = 4000
        loud.onsetRate = 20
        #expect(Energy.rating(loud) == 10)
        var quiet = Self.friendsNow
        quiet.lufs = -40
        quiet.peakLoudness = -40
        quiet.onsetRate = 0
        quiet.pulseClarity = 0
        #expect(Energy.rating(quiet) == 1)
    }

    @Test("A kick on every beat rates above the same loop with one kick a bar")
    func halfTimeLoop() {
        let fourOnTheFloor = Analyzer.analyze(samples: Synth.loop(bpm: 150, seconds: 20, kickBeats: [0, 1, 2, 3]), sampleRate: Synth.rate)
        let halfTime = Analyzer.analyze(samples: Synth.loop(bpm: 150, seconds: 20, kickBeats: [0]), sampleRate: Synth.rate)
        #expect(abs(fourOnTheFloor.bpm - 150) <= 0.5)
        #expect(halfTime.features.kickConcentration > fourOnTheFloor.features.kickConcentration)
        #expect(Energy.feltBPM(halfTime.features) < Energy.feltBPM(fourOnTheFloor.features))
        #expect(Energy.raw(halfTime.features) < Energy.raw(fourOnTheFloor.features))
    }

    @Test("A heavier low end and a brighter mix both raise the energy")
    func lowEndAndBrightness() {
        func energy(sub: Double, cutoff: Double) -> (Double, AnalysisFeatures) {
            let a = Analyzer.analyze(samples: Synth.loop(bpm: 128, seconds: 15, kickBeats: [0, 1, 2, 3], subLevel: sub, padCutoff: cutoff), sampleRate: Synth.rate)
            return (Energy.raw(a.features), a.features)
        }
        let base = energy(sub: 0.1, cutoff: 600)
        let heavy = energy(sub: 0.6, cutoff: 600)
        let bright = energy(sub: 0.1, cutoff: 5000)
        #expect(heavy.1.lowLevel > base.1.lowLevel + 6)
        #expect(heavy.0 > base.0)
        #expect(bright.1.brightness > base.1.brightness)
        #expect(bright.0 > base.0)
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
