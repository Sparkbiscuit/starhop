import Foundation

/// Synthetic test signals, the same ones the web's analyze.test.ts builds, so the two suites check the
/// same things. Nothing here is recorded audio.
enum Synth {
    static let rate = 44100.0

    /// The web's deterministic noise: a 32-bit LCG, centred on zero.
    struct LCG {
        var state: UInt32

        init(_ seed: UInt32) {
            state = seed
        }

        mutating func next() -> Double {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Double(state) / 4_294_967_296 - 0.5
        }
    }

    /// A kick drum (a pitch-swept sine and a click) on every beat from `offset` seconds, over faint noise.
    static func kicks(bpm: Double, offset: Double, seconds: Double, rate: Double = rate) -> [Float] {
        let n = Int(seconds * rate)
        var x = [Float](repeating: 0, count: n)
        var rnd = LCG(7)
        for i in 0..<n { x[i] = Float(rnd.next() * 0.002) }
        let period = 60 / bpm
        var t = offset
        while t < seconds {
            let start = Int((t * rate).rounded())
            var phase = 0.0
            var j = 0
            while Double(j) < 0.12 * rate, start + j < n {
                let tt = Double(j) / rate
                let f = 50 + 110 * exp(-tt / 0.02)
                phase += 2 * Double.pi * f / rate
                var v = Double(x[start + j]) + 0.8 * sin(phase) * exp(-tt / 0.045)
                if Double(j) < 0.004 * rate { v += 0.3 * rnd.next() * (1 - Double(j) / (0.004 * rate)) }
                x[start + j] = Float(v)
                j += 1
            }
            t += period
        }
        return x
    }

    /// A drum loop: a kick on the given beats of each four-beat bar, a hat on every eighth, over a held sub
    /// note at `subLevel` and a saw pad low-passed at `padCutoff` Hz (brighter as it rises), normalized to
    /// peak at -0.5 dBFS.
    static func loop(
        bpm: Double, seconds: Double, kickBeats: Set<Int>, subLevel: Double = 0.1, padCutoff: Double = 2000,
        rate: Double = rate
    ) -> [Float] {
        let n = Int(seconds * rate)
        var x = [Double](repeating: 0, count: n)
        var rnd = LCG(11)
        let beat = 60 / bpm
        // Sub and pad: A1 and an A minor triad of saws, through a one-pole low-pass.
        let sub = midiHz(33)
        var lp = 0.0
        let a = exp(-2 * Double.pi * padCutoff / rate)
        for i in 0..<n {
            let t = Double(i) / rate
            var pad = 0.0
            for m in [57.0, 60, 64] {
                let ph = (t * midiHz(m)).truncatingRemainder(dividingBy: 1)
                pad += 2 * ph - 1
            }
            lp = (1 - a) * pad * 0.2 + a * lp
            x[i] = subLevel * sin(2 * Double.pi * sub * t) + lp
        }
        var k = 0
        var t = 0.0
        while t < seconds {
            let start = Int((t * rate).rounded())
            if kickBeats.contains(k % 4) {
                var phase = 0.0
                for j in 0..<Int(0.15 * rate) where start + j < n {
                    let tt = Double(j) / rate
                    phase += 2 * Double.pi * (45 + 120 * exp(-tt / 0.02)) / rate
                    x[start + j] += 0.7 * sin(phase) * exp(-tt / 0.06)
                }
            }
            for half in 0..<2 {
                let hs = start + Int(Double(half) * beat / 2 * rate)
                for j in 0..<Int(0.03 * rate) where hs + j < n {
                    x[hs + j] += 0.12 * rnd.next() * exp(-Double(j) / rate / 0.008)
                }
            }
            t += beat
            k += 1
        }
        // Mastered loud, as club tracks are: peaks at -0.5 dBFS.
        let peak = x.map(abs).max() ?? 1
        return x.map { Float($0 * 0.944 / max(peak, 1e-9)) }
    }

    static func midiHz(_ m: Double, cents: Double = 0) -> Double {
        440 * pow(2, (m - 69 + cents / 100) / 12)
    }

    /// Saw-like chords (six harmonics) over their root two and one octaves down, each held `hold` seconds.
    static func chords(_ chords: [[Double]], hold: Double, repeats: Int, cents: Double = 0) -> [Float] {
        let per = Int(hold * rate)
        let n = Int(Double(chords.count) * hold * Double(repeats) * rate)
        var x = [Double](repeating: 0, count: n)
        for c in 0..<(chords.count * repeats) {
            let notes = chords[c % chords.count]
            for m in [notes[0] - 24, notes[0] - 12] + notes {
                let f = midiHz(m, cents: cents)
                for h in 1...6 {
                    if f * Double(h) > 8000 { break }
                    let w = 2 * Double.pi * f * Double(h) / rate
                    let amp = 0.05 / Double(h)
                    for j in 0..<per where c * per + j < n {
                        let env = min(1, Double(j) / 400) * min(1, Double(per - j) / 2000)
                        x[c * per + j] += amp * env * sin(w * Double(j))
                    }
                }
            }
        }
        return x.map { Float($0) }
    }

    static func triad(_ root: Double, minor: Bool) -> [Double] {
        [root, root + (minor ? 3 : 4), root + 7]
    }

    /// Distance from `t` to the nearest beat of a grid with this offset and period.
    static func distanceToGrid(_ t: Double, offset: Double, period: Double) -> Double {
        let d = ((t - offset).truncatingRemainder(dividingBy: period) + period).truncatingRemainder(dividingBy: period)
        return min(d, period - d)
    }

    /// A 16-bit PCM WAV file of `samples`, built in memory.
    static func wav(_ channels: [[Float]], rate: Int = 44100) -> Data {
        let frames = channels[0].count, count = channels.count
        var data = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8))
        u32(UInt32(36 + frames * count * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        u32(16)
        u16(1)
        u16(UInt16(count))
        u32(UInt32(rate))
        u32(UInt32(rate * count * 2))
        u16(UInt16(count * 2))
        u16(16)
        data.append(contentsOf: Array("data".utf8))
        u32(UInt32(frames * count * 2))
        for i in 0..<frames {
            for c in 0..<count {
                u16(UInt16(bitPattern: Int16(max(-1, min(1, channels[c][i])) * 32767)))
            }
        }
        return data
    }
}
