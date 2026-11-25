import Foundation
import StarhopCore

/// The key estimator from the web's `dsp/key.ts`: a tuning-aware harmonic pitch-class profile, correlated
/// with the 24 rotations of the Krumhansl-Kessler profiles.
enum Key {
    struct Chroma {
        /// 12 bins from C, the largest 1 (all zero for silence).
        var chroma = [Double](repeating: 0, count: 12)
        /// The recording's tuning against A 440, in cents (-50 to 50).
        var tuningCents = 0.0
        /// How tightly the peaks' tunings agree (0 to 1).
        var tuningStrength = 0.0
    }

    static let krumhanslMajor = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
    static let krumhanslMinor = [6.33, 2.68, 3.52, 5.38, 2.6, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]

    /// Chroma summed over the clip; `x` is mono at `fs` (about 11 kHz).
    static func chroma(_ x: [Float], fs: Double) -> Chroma {
        let win = Params.keyWin, hop = Params.keyHop
        guard x.count >= win else { return Chroma() }
        let nF = (x.count - win) / hop + 1
        let fft = FFT(size: win)
        let w = FFT.hann(win)
        var re = [Double](repeating: 0, count: win), im = [Double](repeating: 0, count: win)
        let half = win >> 1
        let kLo = max(2, Int((Params.keyMinHz * Double(win) / fs).rounded(.up)))
        let kHi = min(half - 2, Int((min(Params.keyMaxHz, fs * 0.45) * Double(win) / fs).rounded(.down)))
        guard kHi > kLo else { return Chroma() }

        // Magnitude spectrogram over the band, one guard bin each side.
        let nB = kHi - kLo + 3
        var spec = [Float](repeating: 0, count: nF * nB)
        x.withUnsafeBufferPointer { x in
            for i in 0..<nF {
                let off = i * hop
                for j in 0..<win {
                    re[j] = Double(x[off + j]) * w[j]
                    im[j] = 0
                }
                fft.transform(&re, &im)
                let row = i * nB
                var c = 0
                for k in (kLo - 1)...(kHi + 1) {
                    spec[row + c] = Float((re[k] * re[k] + im[k] * im[k]).squareRoot())
                    c += 1
                }
            }
        }

        // Harmonic emphasis: the median over time per bin drops drum hits and other short events.
        let l = Params.keyMedianFrames
        var harm = spec
        if l > 0, nF > 2 * l {
            var buf = [Float](repeating: 0, count: 2 * l + 1)
            for c in 0..<nB {
                for i in 0..<nF {
                    let lo = max(0, i - l), hi = min(nF - 1, i + l)
                    var m = 0
                    for t in lo...hi {
                        let v = spec[t * nB + c]
                        var p = m
                        m += 1
                        while p > 0, buf[p - 1] > v {
                            buf[p] = buf[p - 1]
                            p -= 1
                        }
                        buf[p] = v
                    }
                    harm[i * nB + c] = buf[m >> 1]
                }
            }
        }

        // Spectral peaks: pitch (fractional MIDI), weight and frame.
        var pk: [Float] = [], wt: [Float] = [], fr: [Int] = []
        pk.reserveCapacity(1 << 15)
        wt.reserveCapacity(1 << 15)
        fr.reserveCapacity(1 << 15)
        func binToMidi(_ k: Double) -> Double { 69 + 12 * log2(k * fs / Double(win) / 440) }
        let roll = Params.keyHiRolloffHz
        var mag = [Double](repeating: 0, count: nB)
        for i in 0..<nF {
            let row = i * nB
            var mx = 0.0
            for c in 0..<nB {
                let m = Double(harm[row + c])
                mag[c] = m
                if m > mx { mx = m }
            }
            if mx <= 1e-7 { continue }
            let thr = mx * Params.keyPeakRel
            for c in 1..<(nB - 1) {
                let m = mag[c]
                if m < thr || m <= mag[c - 1] || m < mag[c + 1] { continue }
                let a = mag[c - 1], cc = mag[c + 1]
                let den = a - 2 * m + cc
                let d = den < 0 ? 0.5 * (a - cc) / den : 0
                let pm = m - 0.25 * (a - cc) * d
                let k = kLo - 1 + c
                var weight = pm
                if roll > 0 {
                    let f = (Double(k) + d) * fs / Double(win)
                    if f > roll { weight *= roll / f }
                }
                pk.append(Float(binToMidi(Double(k) + d)))
                wt.append(Float(weight))
                fr.append(i)
            }
        }
        let np = pk.count
        guard np > 0 else { return Chroma() }

        // Tuning: the circular mean of each peak's distance from the nearest equal-tempered semitone.
        var cs = 0.0, sn = 0.0, tot = 0.0
        for i in 0..<np {
            let p = Double(pk[i]), weight = Double(wt[i])
            let ang = 2 * Double.pi * (p - jsRound(p))
            cs += weight * cos(ang)
            sn += weight * sin(ang)
            tot += weight
        }
        let tuning = atan2(sn, cs) / (2 * Double.pi)
        let tuningStrength = tot > 0 ? (cs * cs + sn * sn).squareRoot() / tot : 0

        // Each peak votes for its own class and, decaying, for the fundamentals it could be a partial of.
        let hCount = max(1, Params.keyHarmonics)
        let hShift = (0..<hCount).map { 12 * log2(Double($0 + 1)) }
        let hW = (0..<hCount).map { pow(Params.keyHarmonicDecay, Double($0)) }
        var total = [Double](repeating: 0, count: 12)
        var frame = [Double](repeating: 0, count: 12)
        var curFrame = -1
        func flush() {
            guard curFrame >= 0 else { return }
            var s = 0.0
            for c in 0..<12 { s += frame[c] }
            if s > 0 {
                for c in 0..<12 { total[c] += frame[c] }
            }
            for c in 0..<12 { frame[c] = 0 }
        }
        let minMidi = 69 + 12 * log2(Params.keyMinHz / 440) - 0.5
        for i in 0..<np {
            if fr[i] != curFrame {
                flush()
                curFrame = fr[i]
            }
            let weight = Double(wt[i])
            for h in 0..<hCount {
                let p = Double(pk[i]) - hShift[h] - tuning
                if p < minMidi { break }
                let r = jsRound(p)
                let d = p - r
                let cw = cos(Double.pi * d)
                let pc = ((Int(r) % 12) + 12) % 12
                frame[pc] += weight * hW[h] * cw * cw
            }
        }
        flush()

        var result = Chroma()
        let mx = total.max() ?? 0
        if mx > 0 { result.chroma = total.map { $0 / mx } }
        result.tuningCents = tuning * 100
        result.tuningStrength = tuningStrength
        return result
    }

    /// The pitch classes of the strongest low peaks (50 to 250 Hz), for the key reranker: the bass line's
    /// notes, which a pad-heavy chroma blurs. `x` is mono at `fs` (about 11 kHz) and `tuningCents` the
    /// window's tuning from `chroma`, so the two agree on where the semitones are. Longer frames than
    /// `chroma`'s (a semitone at 55 Hz is three hertz), each peak voting for its own pitch class only (a
    /// bass note is a fundamental, not a partial), weighted by its strength. 12 bins from C, the largest
    /// 1; all zero when there's nothing to hear. A kick drum's fundamental sits in this band and counts
    /// like a note: the reranker decides how much to trust the result.
    static func bassChroma(_ x: [Float], fs: Double, tuningCents: Double) -> [Double] {
        var out = [Double](repeating: 0, count: 12)
        let win = Params.bassWin, hop = Params.bassHop
        guard x.count >= win else { return out }
        let nF = (x.count - win) / hop + 1
        let fft = FFT(size: win)
        let w = FFT.hann(win)
        let half = win >> 1
        let kLo = max(2, Int((Params.bassMinHz * Double(win) / fs).rounded(.up)))
        let kHi = min(half - 2, Int((Params.bassMaxHz * Double(win) / fs).rounded(.down)))
        guard kHi > kLo else { return out }
        let nB = kHi - kLo + 3
        let tuning = tuningCents / 100
        var re = [Double](repeating: 0, count: win), im = [Double](repeating: 0, count: win)
        var mag = [Double](repeating: 0, count: nB)
        x.withUnsafeBufferPointer { x in
            for i in 0..<nF {
                let off = i * hop
                for j in 0..<win {
                    re[j] = Double(x[off + j]) * w[j]
                    im[j] = 0
                }
                fft.transform(&re, &im)
                var mx = 0.0
                for c in 0..<nB {
                    let k = kLo - 1 + c
                    let m = (re[k] * re[k] + im[k] * im[k]).squareRoot()
                    mag[c] = m
                    if m > mx { mx = m }
                }
                if mx <= 1e-7 { continue }
                // A frame whose low band is 40 dB under its strongest bin has no bass to read (a band of
                // leakage would otherwise count as notes).
                var loudest = 0.0
                for k in 1..<half { loudest = max(loudest, re[k] * re[k] + im[k] * im[k]) }
                if mx < Params.bassFloor * loudest.squareRoot() { continue }
                let thr = mx * Params.bassPeakRel
                for c in 1..<(nB - 1) {
                    let m = mag[c]
                    if m < thr || m <= mag[c - 1] || m < mag[c + 1] { continue }
                    let a = mag[c - 1], cc = mag[c + 1]
                    let den = a - 2 * m + cc
                    let d = den < 0 ? 0.5 * (a - cc) / den : 0
                    let weight = m - 0.25 * (a - cc) * d
                    let k = Double(kLo - 1 + c) + d
                    let p = 69 + 12 * log2(k * fs / Double(win) / 440) - tuning
                    let r = jsRound(p)
                    let cw = cos(Double.pi * (p - r))
                    out[((Int(r) % 12) + 12) % 12] += weight * cw * cw
                }
            }
        }
        let mx = out.max() ?? 0
        return mx > 0 ? out.map { $0 / mx } : out
    }

    struct Estimate {
        var key: MusicalKey
        var confidence: Double
        /// The top three, best first.
        var candidates: [KeyCandidate]
    }

    static func pearson(_ a: [Double], _ b: [Double], rotation: Int) -> Double {
        var ma = 0.0, mb = 0.0
        for i in 0..<12 {
            ma += a[i]
            mb += b[i]
        }
        ma /= 12
        mb /= 12
        var num = 0.0, da = 0.0, db = 0.0
        for i in 0..<12 {
            let x = a[(i + rotation) % 12] - ma, y = b[i] - mb
            num += x * y
            da += x * x
            db += y * y
        }
        return da > 0 && db > 0 ? num / (da * db).squareRoot() : 0
    }

    /// The 24 template scores of a chroma: the 12 major keys from C, then the 12 minor keys from C. What
    /// `estimate` ranks, and what `KeyFeatures` hands the reranker: one computation, so the model sees the
    /// numbers that picked the key.
    static func templateScores(_ chroma: [Double]) -> [Double] {
        (0..<12).map { pearson(chroma, krumhanslMajor, rotation: $0) }
            + (0..<12).map { pearson(chroma, krumhanslMinor, rotation: $0) }
    }

    static func estimate(_ chroma: [Double]) -> Estimate {
        estimate(scores: templateScores(chroma))
    }

    /// The key from `templateScores`: the best, a confidence, and the top three.
    static func estimate(scores: [Double]) -> Estimate {
        var all: [(key: MusicalKey, score: Double)] = []
        for t in 0..<12 {
            all.append((MusicalKey(tonic: t, mode: .major), scores[t]))
            all.append((MusicalKey(tonic: t, mode: .minor), scores[12 + t]))
        }
        all = stableSorted(all) { $0.score > $1.score }
        let top = all.prefix(3).map { KeyCandidate(key: $0.key, score: round3($0.score)) }
        let s1 = all[0].score, s2 = all[1].score
        var confidence = 0.0
        if s1 > 0 {
            // Margin over the runner-up plus absolute fit, kept inside about 0.45 to 0.75: on real previews
            // the top key was right about half the time at the low end and two times in three at the top.
            let raw = max(0, min(1, 0.7 * min(1, (s1 - s2) / 0.2) + 0.3 * min(1, s1 / 0.8)))
            confidence = (0.45 + 0.3 * raw) * min(1, s1 / 0.5)
        }
        return Estimate(key: all[0].key, confidence: confidence, candidates: Array(top))
    }
}
