import Foundation
import StarhopCore
import Testing
@testable import StarhopAnalysis

// The key reranker's inputs (docs/plans/analyzer.md, 3.5; plan step 4a). They must be the analyzer's own
// numbers: the template scores are the ones the key was ranked by, and the reranker moves nothing but the key.

private func tone(_ hz: Double, seconds: Double, rate: Double, amplitude: Double = 0.3) -> [Float] {
    (0..<Int(seconds * rate)).map { Float(amplitude * sin(2 * Double.pi * hz * Double($0) / rate)) }
}

@Suite("Key features")
struct KeyFeaturesTests {
    /// The six-minute track read twice: in the template order (no reranker) and as the app reads it.
    static func both() async throws -> (plain: FullTrackAnalyzer.Reading, with: FullTrackAnalyzer.Reading) {
        let source = StubSource.samples(Synth.sixMinutes)
        let plain = try await FullTrackAnalyzer.analyze(source: source, tempoRange: Analyzer.defaultTempoRange, reranker: nil)
        let with = try await FullTrackAnalyzer.analyze(source: source, tempoRange: Analyzer.defaultTempoRange)
        return (plain, with)
    }

    @Test("Every reading carries its key's features, and the reranker changes no number but the key's")
    func additive() async throws {
        let (plain, with) = try await Self.both()
        #expect(plain.keyFeatures != nil)
        #expect(with.keyFeatures == plain.keyFeatures)
        var keyAside = with.result
        keyAside.key = plain.result.key
        keyAside.keyConfidence = plain.result.keyConfidence
        keyAside.keyCandidates = plain.result.keyCandidates
        #expect(keyAside == plain.result)
        #expect(with.tempoSpan == plain.tempoSpan)
        #expect(with.windows.map(\.chroma) == plain.windows.map(\.chroma))
        #expect(with.windows.map(\.kept) == plain.windows.map(\.kept))
    }

    @Test("The shape is the plan's: 12, 12, 12, 24 and one number, chroma and bass chroma summing to 1")
    func shape() async throws {
        let (_, with) = try await Self.both()
        let f = try #require(with.keyFeatures)
        #expect(f.chroma.count == 12 && f.bassChroma.count == 12 && f.chromaSpread.count == 12)
        #expect(f.templateScores.count == 24)
        #expect(abs(f.chroma.reduce(0, +) - 1) < 1e-9)
        #expect(abs(f.bassChroma.reduce(0, +) - 1) < 1e-9)
        #expect(f.chroma.allSatisfy { $0 >= 0 } && f.bassChroma.allSatisfy { $0 >= 0 } && f.chromaSpread.allSatisfy { $0 >= 0 })
        #expect(f.templateScores.allSatisfy { abs($0) <= 1 + 1e-9 })
        #expect((0...1).contains(f.tuningStrength))
    }

    @Test("The template scores are the ones that ranked the key: the winner and the top three match the result")
    func scoresPickedTheKey() async throws {
        let (with, _) = try await Self.both()
        let f = try #require(with.keyFeatures)
        let ranked = f.templateScores.enumerated().sorted { $0.element > $1.element }.prefix(3).map { index in
            MusicalKey(tonic: index.offset % 12, mode: index.offset < 12 ? .major : .minor)
        }
        #expect(ranked == with.result.keyCandidates.map(\.key))
        #expect(ranked.first == with.result.key)
        let top = try #require(f.templateScores.max())
        #expect(round3(top) == with.result.keyCandidates[0].score)
        // The body is A minor, with the pooled chroma pointing at it.
        #expect(with.result.key == MusicalKey(tonic: 9, mode: .minor))
        #expect(f.templateScores[12 + 9] == top)
    }

    @Test("Chroma from the same windows as the key: the pooled chroma's profile scores are the template scores")
    func chromaAgreesWithScores() async throws {
        let (_, with) = try await Self.both()
        let f = try #require(with.keyFeatures)
        // Pearson correlation doesn't care about scale, so the sum-1 chroma scores as the peak-1 one did.
        let again = Key.templateScores(f.chroma)
        for (a, b) in zip(again, f.templateScores) { #expect(abs(a - b) < 1e-9) }
    }

    @Test("A file read as one window has no spread, and one that changes key has some")
    func spread() async throws {
        let aMinor = [Synth.triad(57, minor: true), Synth.triad(62, minor: true), Synth.triad(64, minor: false)]
        let eFlat = [Synth.triad(63, minor: false), Synth.triad(68, minor: false), Synth.triad(70, minor: false)]
        let steady = Synth.chords(aMinor, hold: 2, repeats: 16)
        // Four 24-second stretches, alternating keys: the 30-second windows straddle the changes.
        let first = Synth.chords(aMinor, hold: 2, repeats: 4), second = Synth.chords(eFlat, hold: 2, repeats: 4)
        let changing = first + second + first + second
        let oneWindow = Array(steady.prefix(Int(20 * Synth.rate)))

        func features(_ x: [Float]) async throws -> KeyFeatures {
            try #require(try await FullTrackAnalyzer.analyze(source: StubSource.samples(x), tempoRange: Analyzer.defaultTempoRange).keyFeatures)
        }
        let single = try await features(oneWindow)
        #expect(single.chromaSpread == [Double](repeating: 0, count: 12))
        let flat = try await features(steady)
        let moving = try await features(changing)
        let flatPeak = flat.chromaSpread.max() ?? 0
        let movingPeak = moving.chromaSpread.max() ?? 0
        #expect(movingPeak > 3 * flatPeak + 0.005, "steady \(flatPeak), changing \(movingPeak)")
    }

    @Test("Bass chroma follows the bass note, whatever the tuning")
    func bassChroma() {
        let rate = 11025.0
        // D2 is 73.42 Hz: pitch class 2. A fifth above it sits in the band too, weaker.
        let d2 = Synth.midiHz(38)
        let bass = zip(tone(d2, seconds: 12, rate: rate), tone(d2 * 1.5, seconds: 12, rate: rate, amplitude: 0.1)).map { $0 + $1 }
        let plain = Key.bassChroma(bass, fs: rate, tuningCents: 0)
        #expect(plain.firstIndex(of: 1) == 2, "peak at \(String(describing: plain.firstIndex(of: 1)))")
        #expect(plain.count == 12)

        // 30 cents flat: the same note, found as the same class once the tuning is told.
        let flat = tone(Synth.midiHz(38, cents: -30), seconds: 12, rate: rate)
        #expect(Key.bassChroma(flat, fs: rate, tuningCents: -30).firstIndex(of: 1) == 2)

        // A note above the band, and silence, leave nothing.
        #expect(Key.bassChroma(tone(1000, seconds: 12, rate: rate), fs: rate, tuningCents: 0).allSatisfy { $0 == 0 })
        #expect(Key.bassChroma([Float](repeating: 0, count: 90_000), fs: rate, tuningCents: 0).allSatisfy { $0 == 0 })
        // Shorter than one frame: nothing, not a crash.
        #expect(Key.bassChroma(tone(d2, seconds: 0.5, rate: rate), fs: rate, tuningCents: 0).allSatisfy { $0 == 0 })
    }

    @Test("Key.estimate(chroma) is estimate(scores:) over templateScores, and the scores are in key order")
    func templateOrder() {
        // A major triad on E: chroma at E, G sharp and B.
        var chroma = [Double](repeating: 0, count: 12)
        chroma[4] = 1; chroma[8] = 0.8; chroma[11] = 0.9
        let scores = Key.templateScores(chroma)
        #expect(scores.count == 24)
        let viaScores = Key.estimate(scores: scores)
        let direct = Key.estimate(chroma)
        #expect(viaScores.key == direct.key && viaScores.candidates == direct.candidates && viaScores.confidence == direct.confidence)
        #expect(scores[4] > scores[0] && scores[4] > scores[12 + 4], "E major beats C major and E minor")
    }

    @Test("The features go to JSON and back unchanged, under the names the harness README documents")
    func json() throws {
        let f = KeyFeatures(
            chroma: (0..<12).map { Double($0) / 66 }, bassChroma: [Double](repeating: 1.0 / 12, count: 12),
            chromaSpread: [Double](repeating: 0.01, count: 12), templateScores: (0..<24).map { Double($0) / 24 - 0.5 },
            tuningStrength: 0.5
        )
        let data = try JSONEncoder().encode(f)
        #expect(try JSONDecoder().decode(KeyFeatures.self, from: data) == f)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == ["chroma", "bassChroma", "chromaSpread", "templateScores", "tuningStrength"])
    }
}
