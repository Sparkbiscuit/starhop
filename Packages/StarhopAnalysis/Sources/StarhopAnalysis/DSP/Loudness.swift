import Foundation

/// The web's `dsp/loudness.ts`: biquads, BS.1770 loudness, and the band shares of its waveform.
enum Loudness {
    struct Biquad {
        var b0, b1, b2, a1, a2: Double
    }

    /// Runs a biquad (transposed direct form II) over `x` into `out`, which may be `x` itself. The state is
    /// double precision and every output is stored as a Float, as the web's Float32Arrays do.
    static func biquad(_ x: UnsafeBufferPointer<Float>, _ out: UnsafeMutableBufferPointer<Float>, _ c: Biquad) {
        let (b0, b1, b2, a1, a2) = (c.b0, c.b1, c.b2, c.a1, c.a2)
        var z1 = 0.0, z2 = 0.0
        for i in 0..<x.count {
            let v = Double(x[i])
            let y = b0 * v + z1
            z1 = b1 * v - a1 * y + z2
            z2 = b2 * v - a2 * y
            out[i] = Float(y)
        }
    }

    static func biquad(_ x: [Float], _ c: Biquad) -> [Float] {
        var out = [Float](repeating: 0, count: x.count)
        x.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { dst in biquad(src, dst, c) }
        }
        return out
    }

    /// Applies `c` to `x` in place.
    static func biquadInPlace(_ x: inout [Float], _ c: Biquad) {
        x.withUnsafeMutableBufferPointer { buffer in
            biquad(UnsafeBufferPointer(buffer), buffer, c)
        }
    }

    static func lowpass(_ fc: Double, _ fs: Double, q: Double = 0.5.squareRoot()) -> Biquad {
        let w = 2 * Double.pi * min(fc, fs * 0.45) / fs
        let cs = cos(w), al = sin(w) / (2 * q)
        let a0 = 1 + al
        return Biquad(b0: (1 - cs) / 2 / a0, b1: (1 - cs) / a0, b2: (1 - cs) / 2 / a0, a1: -2 * cs / a0, a2: (1 - al) / a0)
    }

    static func highpass(_ fc: Double, _ fs: Double, q: Double = 0.5.squareRoot()) -> Biquad {
        let w = 2 * Double.pi * min(fc, fs * 0.45) / fs
        let cs = cos(w), al = sin(w) / (2 * q)
        let a0 = 1 + al
        return Biquad(b0: (1 + cs) / 2 / a0, b1: -(1 + cs) / a0, b2: (1 + cs) / 2 / a0, a1: -2 * cs / a0, a2: (1 - al) / a0)
    }

    /// ITU-R BS.1770 K-weighting for any sample rate: the high shelf, then the RLB high-pass.
    static func kWeighting(_ fs: Double) -> (shelf: Biquad, highPass: Biquad) {
        let f0 = 1681.974450955533, gain = 3.999843853973347, q = 0.7071752369554196
        var k = tan(Double.pi * f0 / fs)
        let vh = pow(10, gain / 20), vb = pow(vh, 0.4996667741545416)
        var a0 = 1 + k / q + k * k
        let shelf = Biquad(
            b0: (vh + vb * k / q + k * k) / a0,
            b1: 2 * (k * k - vh) / a0,
            b2: (vh - vb * k / q + k * k) / a0,
            a1: 2 * (k * k - 1) / a0,
            a2: (1 - k / q + k * k) / a0
        )
        let f1 = 38.13547087602444, q1 = 0.5003270373238773
        k = tan(Double.pi * f1 / fs)
        a0 = 1 + k / q1 + k * k
        let highPass = Biquad(b0: 1, b1: -2, b2: 1, a1: 2 * (k * k - 1) / a0, a2: (1 - k / q1 + k * k) / a0)
        return (shelf, highPass)
    }

    struct Measured {
        /// Integrated loudness in LUFS, BS.1770 gated. The floor is -70.
        var integrated = -70.0
        /// The 90th percentile of short-term loudness (3 second windows, 1 second apart), in LUFS: how loud
        /// the loudest stretch is, so an intro or a breakdown in the clip doesn't hide the drop. The
        /// integrated loudness when the clip is under 3 seconds.
        var peakShortTerm = -70.0
    }

    /// Integrated loudness in LUFS: BS.1770 gating over 400 ms blocks with 75% overlap. The floor is -70.
    static func integratedLUFS(_ channels: [[Float]], _ fs: Double) -> Double {
        measure(channels, fs).integrated
    }

    static func measure(_ channels: [[Float]], _ fs: Double) -> Measured {
        let n = channels.map(\.count).min() ?? 0
        guard n > 0, fs > 0 else { return Measured() }
        let (shelf, highPass) = kWeighting(fs)
        let seg = max(1, Int(jsRound(0.1 * fs)))
        let nSeg = n / seg
        var tmp = [Float](repeating: 0, count: n)

        func weigh(_ channel: [Float]) {
            channel.withUnsafeBufferPointer { src in
                tmp.withUnsafeMutableBufferPointer { dst in
                    biquad(UnsafeBufferPointer(rebasing: src[0..<n]), dst, shelf)
                    biquad(UnsafeBufferPointer(dst), dst, highPass)
                }
            }
        }

        if nSeg < 4 {
            var ms = 0.0
            for channel in channels {
                weigh(channel)
                var s = 0.0
                for v in tmp { s += Double(v) * Double(v) }
                ms += s / Double(n)
            }
            let lufs = ms > 1e-7 ? max(-70, -0.691 + 10 * log10(ms)) : -70
            return Measured(integrated: lufs, peakShortTerm: lufs)
        }
        var segPow = [Double](repeating: 0, count: nSeg)
        for channel in channels {
            weigh(channel)
            tmp.withUnsafeBufferPointer { t in
                for s in 0..<nSeg {
                    var acc = 0.0
                    let base = s * seg
                    for i in 0..<seg {
                        let v = Double(t[base + i])
                        acc += v * v
                    }
                    segPow[s] += acc / Double(seg)
                }
            }
        }
        let nBlk = nSeg - 3
        var blk = [Double](repeating: 0, count: nBlk)
        for b in 0..<nBlk { blk[b] = (segPow[b] + segPow[b + 1] + segPow[b + 2] + segPow[b + 3]) / 4 }
        let absThr = pow(10, (-70 + 0.691) / 10)
        var result = Measured()
        var sum = 0.0, cnt = 0
        for v in blk where v > absThr {
            sum += v
            cnt += 1
        }
        if cnt > 0 {
            let relThr = sum / Double(cnt) * 0.1
            sum = 0
            cnt = 0
            for v in blk where v > absThr && v > relThr {
                sum += v
                cnt += 1
            }
            if cnt > 0 { result.integrated = max(-70, -0.691 + 10 * log10(sum / Double(cnt))) }
        }

        // Short-term loudness: 30 segments (3 s), every 10 (1 s).
        var shortTerm: [Double] = []
        var start = 0
        while start + 30 <= nSeg {
            var p = 0.0
            for s in start..<(start + 30) { p += segPow[s] }
            shortTerm.append(p > 0 ? max(-70, -0.691 + 10 * log10(p / 30)) : -70)
            start += 10
        }
        result.peakShortTerm = shortTerm.isEmpty ? result.integrated : percentile(shortTerm, 0.9)
        return result
    }

    /// The value at `q` (0 to 1) of the sorted values, by nearest rank below.
    static func percentile(_ values: [Double], _ q: Double) -> Double {
        let sorted = values.sorted()
        return sorted[min(sorted.count - 1, Int(q * Double(sorted.count - 1)))]
    }

    /// The whole clip's band shares and crest factor, the parts of the web's `computeWaveform` that feed
    /// energy. Bands use 4th-order crossovers at 200 Hz and 2 kHz.
    struct Bands {
        /// Share of band power below 200 Hz, from 200 Hz to 2 kHz, and above 2 kHz. They sum to about 1.
        var lowShare = 0.0
        var midShare = 0.0
        var highShare = 0.0
        /// Peak over RMS in dB, the peak taken over every channel and the RMS of the mono mix.
        var crestDB = 0.0
        /// The 90th percentile of the low band's level (below 200 Hz) over one-second stretches, in dBFS:
        /// how heavy the bass and kick are where they're loudest. -100 when there's none.
        var lowLevel = -100.0
    }

    static func bands(_ channels: [[Float]], mono: [Float], _ fs: Double) -> Bands {
        let n = mono.count
        var result = Bands()
        guard n > 0, fs > 0 else { return result }
        let lp200 = lowpass(200, fs), hp200 = highpass(200, fs), lp2k = lowpass(2000, fs), hp2k = highpass(2000, fs)
        var lo = biquad(mono, lp200)
        biquadInPlace(&lo, lp200)
        var mi = biquad(mono, hp200)
        biquadInPlace(&mi, hp200)
        biquadInPlace(&mi, lp2k)
        biquadInPlace(&mi, lp2k)
        var hi = biquad(mono, hp2k)
        biquadInPlace(&hi, hp2k)

        var maxPeak: Float = 0
        for channel in channels {
            channel.withUnsafeBufferPointer { c in
                for i in 0..<min(n, c.count) {
                    let v = abs(c[i])
                    if v > maxPeak { maxPeak = v }
                }
            }
        }
        var totLow = 0.0, totMid = 0.0, totHigh = 0.0, totSq = 0.0
        for i in 0..<n {
            let v = Double(mono[i]), a = Double(lo[i]), c = Double(mi[i]), d = Double(hi[i])
            totSq += v * v
            totLow += a * a
            totMid += c * c
            totHigh += d * d
        }
        let tot = totLow + totMid + totHigh
        if tot > 0 {
            result.lowShare = totLow / tot
            result.midShare = totMid / tot
            result.highShare = totHigh / tot
        }
        let r = (totSq / Double(n)).squareRoot()
        result.crestDB = r > 0 && maxPeak > 0 ? 20 * log10(Double(maxPeak) / r) : 0

        let second = max(1, Int(fs))
        var levels: [Double] = []
        var start = 0
        while start + second <= n {
            var sq = 0.0
            for i in start..<(start + second) { sq += Double(lo[i]) * Double(lo[i]) }
            levels.append(sq > 0 ? max(-100, 10 * log10(sq / Double(second))) : -100)
            start += second
        }
        if !levels.isEmpty { result.lowLevel = percentile(levels, 0.9) }
        return result
    }
}
