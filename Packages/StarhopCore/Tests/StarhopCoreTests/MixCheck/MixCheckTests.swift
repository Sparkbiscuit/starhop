import Foundation
import Testing
@testable import StarhopCore

/// The mix check against docs/spec/mix-check.md, table by table.
@Suite("MixCheck: bands and reasons from the spec's tables")
struct MixCheckTests {
    static let epoch = Date(timeIntervalSince1970: 0)

    static func year(_ y: Int) -> Date {
        var c = DateComponents()
        c.year = y
        c.month = 6
        c.day = 1
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar.date(from: c)!
    }

    /// A song with a key the user set (confidence 1) unless `confidence` says otherwise.
    static func song(
        _ id: String, bpm: Double? = nil, key: String? = nil, confidence: Double = 1, energy: Int? = nil,
        genres: [String] = [], tags: [String] = [], year: Int? = nil, title: String? = nil, deleted: Bool = false
    ) -> Song {
        Song(
            id: id,
            title: title ?? id,
            artist: "Artist",
            genres: genres,
            releaseDate: year.map(Self.year),
            bpm: bpm.map { ResolvedValue(value: $0, source: .previewEstimate, confidence: 0.6, date: epoch) },
            key: key.flatMap(Camelot.parseKey).map { ResolvedValue(value: $0, source: .previewEstimate, confidence: confidence, date: epoch) },
            energy: energy.map { ResolvedValue(value: $0, source: .previewEstimate, confidence: 0, date: epoch) },
            tags: tags,
            addedAt: epoch,
            deletedAt: deleted ? epoch : nil
        )
    }

    static func near(_ a: Double?, _ b: Double, _ tolerance: Double = 1e-6) -> Bool {
        guard let a else { return false }
        return abs(a - b) <= tolerance
    }

    // MARK: - Tempo

    @Test("Tempo: 1 up to 2%, falling to 0.6 at 4%, then straight to 0 at 16%, piecewise linear")
    func tempoTable() {
        let table: [(Double, Double)] = [
            (0, 1), (1, 1), (2, 1), (3, 0.8), (4, 0.6), (5, 0.55), (6, 0.5), (8, 0.4), (10, 0.3), (12, 0.2),
            (13, 0.15), (16, 0), (20, 0), (50, 0),
        ]
        for (pitch, score) in table {
            #expect(Self.near(MixCheck.tempoScore(pitch: pitch), score), "\(pitch)%")
        }
    }

    @Test("Tempo: the best of ×1, ×2 and ×½; half and double time score 0.9 of the line")
    func tempoMultiples() {
        let same = MixCheck.tempo(126, 128)!
        #expect(same.multiplier == .single)
        #expect(Self.near(same.percent, (128.0 / 126 - 1) * 100))
        #expect(same.score == 1)

        let double = MixCheck.tempo(128, 64)!
        #expect(double.multiplier == .double)
        #expect(Self.near(double.score, 0.9))
        let half = MixCheck.tempo(64, 128)!
        #expect(half.multiplier == .half)
        #expect(Self.near(half.score, 0.9))

        let close = MixCheck.tempo(100, 102.5)!
        #expect(close.multiplier == .single)
        #expect(Self.near(close.score, 0.9))

        #expect(MixCheck.tempo(nil, 120) == nil)
        #expect(MixCheck.tempo(120, 0) == nil)
        #expect(MixCheck.tempo(.nan, 120) == nil)
    }

    @Test("Tempo: past the maximum pitch (6% by default) the band is Needs a trick at best, and the trick is pitch")
    func maxPitch() {
        let a = Self.song("a", bpm: 120, key: "8A", energy: 5)
        let b = Self.song("b", bpm: 127.5, key: "8A", energy: 5)
        let result = MixCheck.check(from: a, to: b)
        #expect(result.reasons.tempo?.isOverMaxPitch == true)
        #expect(result.band >= .needsTrick)
        // A looser maximum lifts the cap; the tempo line still scores 6.25% at about 0.28.
        let loose = MixCheck.check(from: a, to: b, context: MixCheck.Context(maxPitchPercent: 8))
        #expect(loose.reasons.tempo?.isOverMaxPitch == false)

        let gentle = Self.song("c", bpm: 127, key: "8A", energy: 5)
        let capped = MixCheck.check(from: a, to: Self.song("d", bpm: 112.6, key: "8A", energy: 5))
        #expect(capped.reasons.tempo!.pitch > 6)
        #expect(MixCheck.check(from: a, to: gentle).reasons.tempo?.isOverMaxPitch == false)
    }

    @Test("Tempo past the maximum caps a pair that would otherwise work at Needs a trick: pitch")
    func maxPitchCapsTheBand() {
        // 6.5% scores about 0.26 on the line, so to see the cap alone the maximum is lowered under a small change.
        let a = Self.song("a", bpm: 120, key: "8A", energy: 5, genres: ["Dance"], year: 2020)
        let b = Self.song("b", bpm: 123, key: "8A", energy: 5, genres: ["Dance"], year: 2020)
        let free = MixCheck.check(from: a, to: b)
        #expect(free.band == .shouldWork)
        let strict = MixCheck.check(from: a, to: b, context: MixCheck.Context(maxPitchPercent: 2))
        #expect(strict.band == .needsTrick)
        #expect(strict.trick == .pitch)
        #expect(strict.score == free.score)
    }

    // MARK: - Key

    @Test("Key: same 1, ±1 or relative 0.9, +2 or diagonal 0.7, +7 0.6, −2 or −7 0.5, anything else 0.2")
    func keyTable() {
        let table: [(String, String, KeyRelation.Kind, Double)] = [
            ("8A", "8A", .same, 1),
            ("8A", "9A", .up1, 0.9),
            ("8A", "7A", .down1, 0.9),
            ("8A", "8B", .relative, 0.9),
            ("8A", "10A", .boost2, 0.7),
            ("8A", "9B", .diagonal, 0.7),
            ("8A", "3A", .lift7, 0.6),
            ("8A", "6A", .drop2, 0.5),
            ("8A", "1A", .drop7, 0.5),
            ("8A", "11A", .clash, 0.2),
        ]
        for (from, to, kind, score) in table {
            let relation = Camelot.keyRelation(Camelot.parseKey(from), Camelot.parseKey(to))
            #expect(relation.kind == kind, "\(from) to \(to)")
            #expect(MixCheck.baseKeyScore(kind) == score, "\(kind)")
        }
        #expect(MixCheck.baseKeyScore(.unknown) == nil)
    }

    private func keyFactor(_ from: String, _ to: String, confidence: Double = 1, toKey: String? = nil, keyLock: Bool = true, bpm: (Double, Double)? = nil) -> MixReasons.Key? {
        let a = Self.song("a", bpm: bpm?.0, key: from, confidence: confidence)
        let b = Self.song("b", bpm: bpm?.1, key: to, confidence: confidence)
        let tempo = bpm.flatMap { MixCheck.tempo($0.0, $0.1) }
        return MixCheck.key(a, b, fromKey: nil, toKey: toKey.flatMap(Camelot.parseKey), tempo: tempo, assumesKeyLock: keyLock)
    }

    @Test("Key: a semitone or two of pitch shift on B is tried, a tenth off per semitone, and says so when it wins")
    func pitchShiftOptions() {
        // 8A to 3A is up a semitone (0.6); B a semitone down is 8A, the same key, at 0.9.
        let up = keyFactor("8A", "3A")!
        #expect(up.relation == .lift7)
        #expect(up.shift == -1)
        #expect(Self.near(up.score, 0.9))
        #expect(up.isShifted)

        // 8A to 11A clashes (0.2); B two semitones down is 9A, one step up (0.9 − 0.2).
        let clash = keyFactor("8A", "11A")!
        #expect(clash.shift == -2)
        #expect(Self.near(clash.score, 0.7))

        // A shift never wins a tie: 8A to 9A stays put at 0.9.
        let step = keyFactor("8A", "9A")!
        #expect(step.shift == 0)
        #expect(!step.isShifted)
        #expect(Self.near(step.score, 0.9))
    }

    @Test("Key: weighted by confidence, c × score + (1 − c) × 0.6, with c the lower of the two; 0.5 and up counts in full")
    func keyConfidence() {
        #expect(Self.near(keyFactor("8A", "8A", confidence: 0.5)!.score, 1))
        #expect(Self.near(keyFactor("8A", "9A", confidence: 0.6)!.score, 0.9))
        #expect(Self.near(keyFactor("8A", "8A", confidence: 0.4)!.score, 0.4 + 0.6 * 0.6))
        #expect(Self.near(keyFactor("8A", "8A", confidence: 0)!.score, 0.6))
        #expect(Self.near(keyFactor("8A", "9A", confidence: 0.25)!.score, 0.25 * 0.9 + 0.75 * 0.6))
        let a = Self.song("a", key: "8A", confidence: 0.9)
        let b = Self.song("b", key: "8A", confidence: 0.4)
        #expect(Self.near(MixCheck.key(a, b, fromKey: nil, toKey: nil, tempo: nil, assumesKeyLock: true)!.confidence, 0.4))
        // A key the user set is sure.
        var set = b
        set.keyOverride = Camelot.parseKey("8A")
        #expect(MixCheck.key(a, set, fromKey: nil, toKey: nil, tempo: nil, assumesKeyLock: true)!.confidence == 0.9)
    }

    @Test("Key: without key lock the tempo change moves B's key, by 12 × log2 of the speed it's played at")
    func withoutKeyLock() {
        // B at 127.2 is slowed 6% to meet 120: about a semitone down, so 8A plays as 1A (−7 on the wheel),
        // and a semitone up brings it back.
        let drifted = keyFactor("8A", "8A", keyLock: false, bpm: (120, 127.2))!
        #expect(drifted.drift == -1)
        #expect(drifted.relation == .drop7)
        #expect(drifted.shift == 1)
        let locked = keyFactor("8A", "8A", keyLock: true, bpm: (120, 127.2))!
        #expect(locked.drift == 0)
        #expect(locked.relation == .same)
    }

    @Test("Key: a cut, drop or spinback halves the key's weight")
    func cutsHalveTheKey() {
        let a = Self.song("a", bpm: 128, key: "8A", energy: 5)
        let b = Self.song("b", bpm: 128, key: "2A", energy: 5)
        let blend = MixCheck.check(from: a, to: b, context: MixCheck.Context(technique: .blend)).score!
        let cut = MixCheck.check(from: a, to: b, context: MixCheck.Context(technique: .cut)).score!
        let key = MixCheck.check(from: a, to: b).reasons.key!.score
        #expect(Self.near(blend, (0.45 * key + 0.2) / 0.65))
        #expect(Self.near(cut, (0.225 * key + 0.2) / 0.425))
        #expect(cut > blend)
        #expect(Technique.drop.masksKeyClash && Technique.spinback.masksKeyClash && !Technique.echo.masksKeyClash)
    }

    @Test("A played key counts as the trick: Needs a trick, key shift")
    func playedKey() {
        let a = Self.song("a", bpm: 128, key: "8A", energy: 5, genres: ["Dance"], year: 2020)
        let b = Self.song("b", bpm: 128, key: "3A", energy: 5, genres: ["Dance"], year: 2020)
        let played = MixCheck.check(from: a, to: b, context: MixCheck.Context(toKey: Camelot.parseKey("8A")))
        #expect(played.reasons.key?.isPlayedKey == true)
        #expect(played.reasons.key?.relation == .same)
        #expect(played.reasons.key?.shift == 0)
        #expect(played.band == .needsTrick)
        #expect(played.trick == .keyShift)
        // The check's own shift lands in the same place.
        let suggested = MixCheck.check(from: a, to: b)
        #expect(suggested.reasons.key?.shift == -1)
        #expect(suggested.band == .needsTrick)
        #expect(suggested.trick == .keyShift)
        // A played key that is the song's own key is no shift.
        let own = MixCheck.check(from: a, to: a, context: MixCheck.Context(toKey: Camelot.parseKey("8A")))
        #expect(own.reasons.key?.isPlayedKey == false)
    }

    // MARK: - Energy

    @Test("Energy: exp(−((ΔE − slope)²) / (2 × 1.2²)), slope 0 for a pair on its own")
    func energy() {
        #expect(MixCheck.energyScore(step: 0, slope: 0) == 1)
        #expect(Self.near(MixCheck.energyScore(step: 1, slope: 0), exp(-1 / 2.88)))
        #expect(Self.near(MixCheck.energyScore(step: -2, slope: 0), exp(-4 / 2.88)))
        #expect(MixCheck.energyScore(step: 1, slope: 1) == 1)
        #expect(MixCheck.energyScore(step: 1, slope: 0.5) == MixCheck.energyScore(step: 0, slope: 0.5))
    }

    @Test("Energy slope: from the set's shape, else build through the first two thirds and hold")
    func setSlope() {
        #expect(MixCheck.setSlope(at: 0, count: 9) == MixCheck.buildSlope)
        #expect(MixCheck.setSlope(at: 4, count: 9) == MixCheck.buildSlope)
        #expect(MixCheck.setSlope(at: 6, count: 9) == 0)
        #expect(MixCheck.setSlope(at: 7, count: 9) == 0)
        #expect(MixCheck.setSlope(at: 8, count: 9) == 0)
        #expect(MixCheck.setSlope(at: 0, count: 1) == 0)
        // 4 to 8 over five songs: up one a song.
        for i in 0..<4 {
            #expect(Self.near(MixCheck.setSlope(at: i, count: 5, energyShape: [4, 8]), 1))
        }
        // Up, then down.
        #expect(MixCheck.setSlope(at: 0, count: 3, energyShape: [4, 8, 4]) == 4)
        #expect(MixCheck.setSlope(at: 1, count: 3, energyShape: [4, 8, 4]) == -4)
    }

    // MARK: - Graph

    @Test("Graph: Adamic-Adar over shared neighbours, a bridge at least 0.8, a saved reverse at least 0.6, silent otherwise")
    func graphFactor() {
        let t = { (from: String, to: String) in Transition(from: from, to: to, createdAt: Self.epoch) }
        // z neighbours both a and b, and only them: one shared neighbour with two links.
        let shared = TransitionGraph([t("z", "a"), t("z", "b")])
        let factor = MixCheck.graph("a", "b", in: shared)!
        #expect(factor.sharedNeighbours == 1)
        #expect(Self.near(factor.score, 1 - exp(-1 / log(2.0))))
        #expect(!factor.hasBridge && !factor.hasReverse)

        let bridge = MixCheck.graph("a", "b", in: TransitionGraph([t("a", "x"), t("x", "b")]))!
        #expect(bridge.hasBridge)
        #expect(bridge.score >= 0.8)

        let reverse = MixCheck.graph("a", "b", in: TransitionGraph([t("b", "a")]))!
        #expect(reverse.hasReverse)
        #expect(reverse.score >= 0.6)

        #expect(MixCheck.graph("a", "b", in: TransitionGraph([t("a", "c"), t("d", "b")])) == nil)
        #expect(MixCheck.adamicAdarScore(0) == 0)
    }

    // MARK: - Genre and era

    @Test("Genre and era: 0.6 × Jaccard over genres and tags + 0.4 × exp(−year gap / 8)")
    func genreAndEra() {
        let a = Self.song("a", genres: ["Dance"], year: 2020)
        #expect(Self.near(MixCheck.genre(a, Self.song("b", genres: ["Dance"], year: 2020))!.score, 1))
        #expect(Self.near(MixCheck.genre(a, Self.song("b", genres: ["Pop"], year: 2012))!.score, 0.4 * exp(-1)))
        let tagged = MixCheck.genre(Self.song("a", genres: ["Dance"], tags: ["party"]), Self.song("b", genres: ["Pop"], tags: ["Party"]))!
        #expect(Self.near(tagged.overlap!, 1.0 / 3))
        #expect(tagged.yearGap == nil)
        #expect(Self.near(tagged.score, 1.0 / 3))
        #expect(MixCheck.genre(Self.song("a"), Self.song("b")) == nil)
        // Apple's catch-all says nothing.
        #expect(MixCheck.genre(Self.song("a", genres: ["Music"]), Self.song("b", genres: ["Music"])) == nil)
    }

    // MARK: - Combining

    @Test("The spec's line: 126 to 128 BPM (+1.6%), 8A to 9A, energy up one, Should work")
    func specExample() {
        let a = Self.song("a", bpm: 126, key: "8A", energy: 6)
        let b = Self.song("b", bpm: 128, key: "9A", energy: 7)
        let result = MixCheck.check(from: a, to: b)
        let tempo = result.reasons.tempo!
        #expect(tempo.fromBPM == 126 && tempo.toBPM == 128 && tempo.multiplier == .single)
        #expect(abs(tempo.percent - 1.587) < 0.001)
        #expect(result.reasons.key?.relation == .up1)
        #expect(result.reasons.energy?.step == 1)
        // Tempo 1 × (0.45 × 0.9 + 0.2 × e^(−1/2.88)) / 0.65; no graph, no genre.
        #expect(Self.near(result.score, (0.45 * 0.9 + 0.2 * exp(-1 / 2.88)) / 0.65))
        #expect(result.band == .shouldWork)
        #expect(result.trick == nil)
        #expect(!result.reasons.isPartial)
    }

    @Test("Past a 13% pitch ride the tempo gates the score, so an impossible tempo can't be rescued")
    func tempoGates() {
        let a = Self.song("a", bpm: 100, key: "8A", energy: 5, genres: ["Dance"], year: 2020)
        // 14%: past the ride, 0.6 × 2 / 12 of a perfect pair.
        let past = MixCheck.check(from: a, to: Self.song("b", bpm: 114, key: "8A", energy: 5, genres: ["Dance"], year: 2020))
        #expect(Self.near(past.score, 0.1))
        #expect(past.band == .unlikely)
        // 17%: nothing.
        let far = MixCheck.check(from: a, to: Self.song("c", bpm: 117, key: "8A", energy: 5, genres: ["Dance"], year: 2020))
        #expect(far.score == 0)
        #expect(far.band == .unlikely)
    }

    @Test("Up to 13% a tempo change is a pitch ride: Needs a trick, pitch, never hidden; Nick's own links ride 11 to 13%")
    func pitchRide() {
        let a = Self.song("a", bpm: 100, key: "8A", energy: 5, genres: ["Dance"], year: 2020)
        for bpm in [107.0, 110, 112, 113] {
            let result = MixCheck.check(from: a, to: Self.song("b", bpm: bpm, key: "8A", energy: 5, genres: ["Dance"], year: 2020))
            #expect(result.band == .needsTrick, "\(bpm)")
            #expect(result.trick == .pitch, "\(bpm)")
            #expect(result.band.isSuggestible)
        }
        // A pair that's hard on its own stays Hard on a ride (shown, not hidden), and never gains a band.
        let clash = MixCheck.check(from: a, to: Self.song("c", bpm: 112, key: "2B", confidence: 1, energy: 9, genres: ["Pop"], year: 1990))
        #expect(clash.band >= .hard)

        // Ritual (115, 2B, energy 8) into Saving Up (130, 2A, energy 7): 13.04%, his five-flame link, as a
        // prediction with the analyzer's key confidences. The score is low; the band is the rest of the pair's.
        let ritual = Self.song("ritual", bpm: 115, key: "2B", confidence: 0.62, energy: 8, genres: ["Dance"], year: 2019)
        let savingUp = Self.song("savingUp", bpm: 130, key: "2A", confidence: 0.7, energy: 7, genres: ["Dance"], year: 2023)
        let ride = MixCheck.check(from: ritual, to: savingUp)
        #expect(ride.reasons.tempo!.pitch > 13)
        #expect(ride.score! < MixCheck.hardFrom)
        #expect(ride.band == .needsTrick)
        #expect(ride.trick == .pitch)
    }

    @Test("Missing factors drop out and the weights renormalize; the reasons say the line is partial")
    func missingFactors() {
        let a = Self.song("a", bpm: 128, key: "8A")
        let b = Self.song("b", bpm: 128, key: "9A")
        let result = MixCheck.check(from: a, to: b)
        #expect(result.reasons.energy == nil)
        #expect(result.reasons.isPartial)
        #expect(Self.near(result.score, 0.9))

        let noTempo = MixCheck.check(from: Self.song("a", key: "8A", energy: 5), to: Self.song("b", key: "8A", energy: 5))
        #expect(noTempo.reasons.tempo == nil)
        #expect(Self.near(noTempo.score, 1))

        // Tempo alone: 2.5% scores 0.9 on the line, and there's nothing to average.
        let tempoOnly = MixCheck.check(from: Self.song("a", bpm: 120), to: Self.song("b", bpm: 123))
        #expect(Self.near(tempoOnly.score, 0.9))
    }

    @Test("With neither tempo nor key the check has nothing to say")
    func unknown() {
        let result = MixCheck.check(from: Self.song("a", energy: 5, genres: ["Pop"]), to: Self.song("b", energy: 5, genres: ["Pop"]))
        #expect(result.band == .unknown)
        #expect(result.score == nil)
        #expect(!result.band.isSuggestible)
    }

    @Test("Bands: Should work from 0.75, Needs a trick from 0.5, Hard from 0.3, Unlikely under")
    func bands() {
        #expect(MixBand(score: 1) == .shouldWork)
        #expect(MixBand(score: 0.75) == .shouldWork)
        #expect(MixBand(score: 0.7499) == .needsTrick)
        #expect(MixBand(score: 0.5) == .needsTrick)
        #expect(MixBand(score: 0.4999) == .hard)
        #expect(MixBand(score: 0.3) == .hard)
        #expect(MixBand(score: 0.2999) == .unlikely)
        #expect(MixBand(score: 0) == .unlikely)
        #expect(MixBand.proven < .shouldWork && MixBand.shouldWork < .needsTrick && MixBand.hard < .unlikely)
    }

    @Test("Needs a trick names it: a key shift, pitch for a stretch of tempo, a cut for a leap in energy")
    func tricks() {
        // 8A to 2B clashes (0.2); B a semitone up is 9B, the diagonal (0.7 − 0.1).
        let a = Self.song("a", bpm: 128, key: "8A", energy: 5)
        let clash = MixCheck.check(from: a, to: Self.song("b", bpm: 128, key: "2B", energy: 5))
        #expect(clash.reasons.key?.shift == 1)
        #expect(Self.near(clash.score, (0.45 * 0.6 + 0.2) / 0.65))
        #expect(clash.band == .needsTrick)
        #expect(clash.trick == .keyShift)
        // Up four in energy at the same key and tempo: a cut, a drop or a spinback.
        let leap = MixCheck.check(from: a, to: Self.song("e", bpm: 128, key: "8A", energy: 9))
        #expect(leap.band == .needsTrick)
        #expect(leap.trick == .cut)
        // The same key at 3.5%: the tempo is what's in the way.
        let stretch = MixCheck.check(from: a, to: Self.song("c", bpm: 132.5, key: "8A", energy: 5))
        #expect(stretch.band == .needsTrick)
        #expect(stretch.trick == .pitch)
        // Other bands name no trick.
        #expect(MixCheck.check(from: a, to: Self.song("d", bpm: 128, key: "8A", energy: 5)).trick == nil)
    }

    @Test("Estimated keys from 0.5 count in full: Wasted into Messy should work, and says its keys are estimated")
    func estimatedKeysShouldWork() {
        // Wasted into Messy: −0.9%, 10B to 11B, the same energy, another genre ten years on, with the
        // analyzer's key confidences (0.75 and 0.6). Before 2026-11-18 it was Worth a try.
        let wasted = Self.song("wasted", bpm: 112, key: "10B", confidence: 0.75, energy: 6, genres: ["Dance"], year: 2014)
        let messy = Self.song("messy", bpm: 111, key: "11B", confidence: 0.6, energy: 6, genres: ["Alternative"], year: 2024)
        let result = MixCheck.check(from: wasted, to: messy)
        #expect(result.band == .shouldWork)
        #expect(result.reasons.key?.isEstimated == true)
        #expect(result.reasons.key?.confidence == 0.6)
        // The same key at 1.5% with estimates at 0.55: Should work.
        let a = Self.song("a", bpm: 120, key: "8A", confidence: 0.55, energy: 5)
        #expect(MixCheck.check(from: a, to: Self.song("b", bpm: 121.8, key: "8A", confidence: 0.55, energy: 5)).band == .shouldWork)
        // Under 0.5 the spec's weighting holds.
        let unsure = Self.song("c", bpm: 120, key: "8A", confidence: 0.3, energy: 5)
        #expect(Self.near(MixCheck.check(from: unsure, to: unsure).reasons.key!.score, 0.3 + 0.7 * 0.6))
        // A key the user set isn't an estimate.
        var set = messy
        set.keyOverride = Camelot.parseKey("11B")
        var setWasted = wasted
        setWasted.keyOverride = Camelot.parseKey("10B")
        #expect(MixCheck.check(from: setWasted, to: set).reasons.key?.isEstimated == false)
    }

    @Test("Worth a try: in Needs a trick's range with no trick to name, led by what holds it back")
    func worthATry() {
        // Wasted into Messy as above, but with keys the analyzer is unsure of (0.4): another genre ten years
        // on holds it back, and no trick fixes that.
        let wasted = Self.song("wasted", bpm: 112, key: "10B", confidence: 0.4, energy: 6, genres: ["Dance"], year: 2014)
        let messy = Self.song("messy", bpm: 111, key: "11B", confidence: 0.4, energy: 6, genres: ["Alternative"], year: 2024)
        let result = MixCheck.check(from: wasted, to: messy)
        #expect((MixCheck.needsTrickFrom..<MixCheck.shouldWorkFrom).contains(result.score!))
        #expect(result.band == .worthATry)
        #expect(result.trick == nil)
        #expect(result.lead == .genre)
        #expect(result.band.isFit && result.band.isSuggestible)
    }

    @Test("Needs a trick always names its trick, and says what set it first")
    func needsATrickNamesIt() {
        let a = Self.song("a", bpm: 120, key: "8A", confidence: 0.4, energy: 5, genres: ["Dance"], year: 2015)
        var seen: Set<MixBand> = []
        for bpm in stride(from: 100.0, through: 140, by: 1.5) {
            for key in ["8A", "9A", "3A", "11A", "2B", "8B"] {
                for energy in [3, 5, 8] {
                    for (genre, year) in [("Dance", 2015), ("Rock", 1995)] {
                        let b = Self.song("b", bpm: bpm, key: key, confidence: 0.4, energy: energy, genres: [genre], year: year)
                        let result = MixCheck.check(from: a, to: b)
                        seen.insert(result.band)
                        switch result.band {
                        case .needsTrick:
                            #expect(result.trick != nil, "\(bpm) \(key) \(energy) \(genre)")
                            #expect(result.lead != nil)
                        case .worthATry:
                            #expect(result.trick == nil)
                            #expect(result.lead != nil)
                        default:
                            #expect(result.trick == nil && result.lead == nil)
                        }
                    }
                }
            }
        }
        #expect(seen.isSuperset(of: [.shouldWork, .needsTrick, .worthATry, .hard, .unlikely]))
        // What sets each trick leads: the tempo for pitch, the shift for a key shift, the leap for a cut.
        let b = Self.song("a", bpm: 128, key: "8A", energy: 5)
        #expect(MixCheck.check(from: b, to: Self.song("c", bpm: 132.5, key: "8A", energy: 5)).lead == .tempo)
        #expect(MixCheck.check(from: b, to: Self.song("d", bpm: 128, key: "3A", energy: 5)).lead == .keyShift)
        #expect(MixCheck.check(from: b, to: Self.song("e", bpm: 128, key: "3A", energy: 5),
                               context: MixCheck.Context(toKey: Camelot.parseKey("8A"))).lead == .key)
        #expect(MixCheck.check(from: b, to: Self.song("f", bpm: 128, key: "8A", energy: 9)).lead == .energy)
    }

    @Test("Fits is the tight list: proven, Should work, Needs a trick within 6%; rides past it, Worth a try and Hard stay out")
    func tightFit() {
        let a = Self.song("a", bpm: 100, key: "8A", energy: 5, genres: ["Dance"], year: 2020)
        func check(_ bpm: Double, _ key: String = "8A", energy: Int = 5, genre: String = "Dance", year: Int = 2020) -> MixCheckResult {
            MixCheck.check(from: a, to: Self.song("b", bpm: bpm, key: key, energy: energy, genres: [genre], year: year))
        }
        let same = check(101)
        #expect(same.band == .shouldWork && same.isTightFit)
        let ride5 = check(105)
        #expect(ride5.band == .needsTrick && ride5.trick == .pitch && ride5.isTightFit)
        let ride8 = check(108)
        #expect(ride8.band == .needsTrick && ride8.trick == .pitch)
        #expect(ride8.band.isFit && !ride8.isTightFit)
        let shift = check(101, "3A")
        #expect(shift.trick == .keyShift && shift.isTightFit)
        let cut = check(101, energy: 9, genre: "Rock")
        #expect(cut.trick == .cut && cut.isTightFit)
        let saved = MixCheck.check(
            from: a, to: Self.song("b", bpm: 130, key: "2B"),
            context: MixCheck.Context(graph: TransitionGraph([Transition(from: "a", to: "b", createdAt: Self.epoch)]))
        )
        #expect(saved.band == .proven && saved.isTightFit)
        let unsure = MixCheck.check(
            from: Self.song("u", bpm: 112, key: "10B", confidence: 0.4, energy: 6, genres: ["Dance"], year: 2014),
            to: Self.song("v", bpm: 111, key: "11B", confidence: 0.4, energy: 6, genres: ["Alternative"], year: 2024)
        )
        #expect(unsure.band == .worthATry && !unsure.isTightFit)
    }

    // MARK: - Proven

    @Test("A saved transition is proven and never scored; a mashup is proven both ways")
    func proven() {
        let a = Self.song("a", bpm: 128, key: "8A")
        let b = Self.song("b", bpm: 100, key: "2B")
        let saved = Transition(from: "a", to: "b", rating: Rating(3), createdAt: Self.epoch)
        let context = MixCheck.Context(graph: TransitionGraph([saved]))
        let result = MixCheck.check(from: a, to: b, context: context)
        #expect(result.band == .proven)
        #expect(result.score == nil)
        #expect(result.transition?.id == saved.id)
        #expect(result.reasons.tempo != nil)
        // The other way it's a prediction (with the saved reverse in the graph factor).
        let back = MixCheck.check(from: b, to: a, context: context)
        #expect(back.band != .proven)
        #expect(back.reasons.graph?.hasReverse == true)

        let mashup = Transition(from: "a", to: "b", kind: .mashup, createdAt: Self.epoch)
        let both = MixCheck.Context(graph: TransitionGraph([mashup]))
        #expect(MixCheck.check(from: b, to: a, context: both).band == .proven)
        // A deleted transition proves nothing.
        var gone = saved
        gone.deletedAt = Self.epoch
        #expect(MixCheck.check(from: a, to: b, context: MixCheck.Context(graph: TransitionGraph([gone]))).band != .proven)
    }

    // MARK: - Suggestions

    @Test("Suggestions: ranked, Unlikely hidden, the song itself, excluded and deleted songs left out, proven first")
    func suggestions() {
        let a = Self.song("a", bpm: 128, key: "8A", energy: 5)
        let library = [
            a,
            Self.song("same", bpm: 128, key: "8A", energy: 5),
            Self.song("step", bpm: 128, key: "9A", energy: 6),
            Self.song("far", bpm: 100, key: "8A", energy: 5),
            Self.song("noKey", bpm: 128, energy: 5),
            Self.song("nothing", energy: 5),
            Self.song("gone", bpm: 128, key: "8A", energy: 5, deleted: true),
            Self.song("saved", bpm: 90, key: "3B", energy: 9),
            Self.song("skip", bpm: 128, key: "8A", energy: 5),
        ]
        let graph = TransitionGraph([Transition(from: "a", to: "saved", createdAt: Self.epoch)])
        let found = MixCheck.suggestions(after: a, among: library, excluding: ["skip"], limit: 10, context: MixCheck.Context(graph: graph))
        #expect(found.map(\.id) == ["saved", "same", "step", "noKey"])
        #expect(found[0].result.band == .proven)
        #expect(found.allSatisfy { $0.result.band.isSuggestible })

        let ranked = MixCheck.ranked(after: a, among: library, excluding: ["skip"])
        // Both "far" and "saved" score 0 (no tempo multiple within 10%): the title breaks the tie.
        #expect(ranked.map(\.id) == ["same", "step", "far", "saved", "noKey", "nothing"])
        #expect(ranked.last?.result.band == .unknown)

        #expect(MixCheck.suggestions(after: a, among: library, limit: 2).count == 2)
        #expect(MixCheck.suggestions(after: a, among: library, limit: 0).isEmpty)
        // Without a graph nothing is proven.
        #expect(!MixCheck.suggestions(after: a, among: library).contains { $0.result.band == .proven })
    }

    @Test("Lists ship in the baseline's order (the eval's rule); the mix check's own order is one argument away")
    func rankings() {
        let a = Self.song("a", bpm: 128, key: "8A", energy: 5)
        // Same key and tempo, but up four in energy: the baseline's 1.0, the mix check's 0.69.
        let leap = Self.song("leap", bpm: 128, key: "8A", energy: 9)
        // One step up, same energy: the baseline's 0.95, the mix check's 0.93.
        let step = Self.song("step", bpm: 128, key: "9A", energy: 5)
        #expect(MixCheck.shippedRanking == .baseline)
        #expect(MixCheck.ranked(after: a, among: [step, leap]).map(\.id) == ["leap", "step"])
        #expect(MixCheck.ranked(after: a, among: [step, leap], ranking: .mixCheck).map(\.id) == ["step", "leap"])
        // Either way the bands are the mix check's.
        let shipped = MixCheck.suggestions(after: a, among: [step, leap])
        #expect(shipped.map(\.result.band) == [.needsTrick, .shouldWork])
        #expect(shipped[0].result.trick == .cut)
    }

    @Test("A song with no tempo or no key goes after every song that has both, whatever its score")
    func incompleteGoLast() {
        let a = Self.song("a", bpm: 128, key: "8A", energy: 5)
        let library = [
            Self.song("noTempo", key: "8A", energy: 5),
            Self.song("hardish", bpm: 128, key: "2B", energy: 8),
        ]
        let ranked = MixCheck.ranked(after: a, among: library)
        #expect(ranked.map(\.id) == ["hardish", "noTempo"])
    }

    // MARK: - Before

    @Test("Before: each candidate is checked into the song, candidate first, so the key's direction is its own")
    func beforeChecksCandidateFirst() {
        let b = Self.song("b", bpm: 128, key: "8A", energy: 5)
        // 6A into 8A is up two (0.7); 8A into 6A would be down two (0.5).
        let below = Self.song("below", bpm: 128, key: "6A", energy: 5)
        // Up four in energy into b is a leap down when played before it.
        let hot = Self.song("hot", bpm: 128, key: "8A", energy: 9)
        let context = MixCheck.Context(graph: TransitionGraph([]))
        let ranked = MixCheck.ranked(before: b, among: [b, below, hot], context: context)
        #expect(ranked.map(\.id).sorted() == ["below", "hot"])
        for suggestion in ranked {
            #expect(suggestion.result == MixCheck.check(from: suggestion.song, to: b, context: context))
        }
        let into = ranked.first { $0.id == "below" }!.result
        #expect(into.reasons.key?.from == Camelot.parseKey("6A"))
        #expect(into.reasons.key?.to == Camelot.parseKey("8A"))
        #expect(into != MixCheck.check(from: b, to: below, context: context))
        #expect(ranked.first { $0.id == "hot" }!.result.reasons.energy?.step == -4)
    }

    @Test("Before: ranked as after is, proven first in the order of what leads in; the song, excluded and deleted left out")
    func beforeRanking() {
        let b = Self.song("b", bpm: 128, key: "8A", energy: 5)
        let library = [
            b,
            Self.song("same", bpm: 128, key: "8A", energy: 5),
            Self.song("step", bpm: 128, key: "7A", energy: 4),
            Self.song("far", bpm: 100, key: "8A", energy: 5),
            Self.song("noKey", bpm: 128, energy: 5),
            Self.song("nothing", energy: 5),
            Self.song("gone", bpm: 128, key: "8A", energy: 5, deleted: true),
            Self.song("savedA", bpm: 90, key: "3B", energy: 9),
            Self.song("savedB", bpm: 92, key: "4B", energy: 9),
            Self.song("skip", bpm: 128, key: "8A", energy: 5),
        ]
        // Rated higher, savedB leads in first; a link out of b proves nothing about what comes before it.
        let graph = TransitionGraph([
            Transition(from: "savedA", to: "b", rating: Rating(2), createdAt: Self.epoch),
            Transition(from: "savedB", to: "b", rating: Rating(4), createdAt: Self.epoch),
            Transition(from: "b", to: "same", createdAt: Self.epoch),
        ])
        let context = MixCheck.Context(graph: graph)
        let ranked = MixCheck.ranked(before: b, among: library, excluding: ["skip"], context: context)
        #expect(ranked.map(\.id) == ["savedB", "savedA", "same", "step", "far", "noKey", "nothing"])
        #expect(ranked.prefix(2).allSatisfy { $0.result.band == .proven })
        #expect(ranked[2].result.band == .shouldWork)
        #expect(ranked.last?.result.band == .unknown)

        let found = MixCheck.suggestions(before: b, among: library, excluding: ["skip"], limit: 10, context: context)
        #expect(found.allSatisfy { $0.result.band.isSuggestible })
        #expect(!found.contains { $0.id == "far" || $0.id == "nothing" })
        #expect(MixCheck.suggestions(before: b, among: library, limit: 2).count == 2)
        #expect(MixCheck.suggestions(before: b, among: library, limit: 0).isEmpty)
    }

    @Test("Before and after agree on a pair: what ranks before b is what ranks after it, the other way round")
    func beforeMirrorsAfter() {
        let a = Self.song("a", bpm: 124, key: "5B", energy: 6, genres: ["House"], year: 2015)
        let b = Self.song("b", bpm: 126, key: "6B", energy: 7, genres: ["House"], year: 2018)
        let context = MixCheck.Context(graph: TransitionGraph([]))
        let before = MixCheck.ranked(before: b, among: [a], context: context)
        let after = MixCheck.ranked(after: a, among: [b], context: context)
        #expect(before.map(\.result) == after.map(\.result))
    }
}
