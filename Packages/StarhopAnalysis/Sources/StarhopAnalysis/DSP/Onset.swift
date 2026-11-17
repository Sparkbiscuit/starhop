import Foundation

/// The onset envelope from the web's `dsp/tempo.ts` (`onsetEnvelope`), plus the raw measures energy v2
/// reads, which the web didn't keep.
struct OnsetEnvelope {
    /// Full-band onset strength: local mean removed, half-wave rectified, unit RMS.
    var env: [Double]
    /// Low-band (kick, below 160 Hz) onset strength, the same treatment.
    var low: [Double]
    /// Frames per second.
    var fps: Double
    /// Time of frame 0 in seconds.
    var t0: Double
    /// Mean raw spectral flux per frame and band, before normalizing: how busy the clip is.
    var fluxMean: Double
    /// Detected onsets per second.
    var onsetRate: Double
    /// Mean raw low-band flux per frame, before normalizing: how hard the kicks hit (energy v2).
    var lowFluxMean: Double
    /// Mean of the strongest tenth of the raw full-band flux frames, per band: how hard the hits are
    /// (energy v2).
    var fluxPeak: Double

    static func empty(fps: Double, t0: Double, frames: Int) -> OnsetEnvelope {
        OnsetEnvelope(
            env: [Double](repeating: 0, count: frames), low: [Double](repeating: 0, count: frames),
            fps: fps, t0: t0, fluxMean: 0, onsetRate: 0, lowFluxMean: 0, fluxPeak: 0
        )
    }

    /// Log-compressed multi-band spectral flux of `x`, mono at `fs` (about 11 kHz).
    static func compute(_ x: [Float], fs: Double) -> OnsetEnvelope {
        let win = Params.onsetWin, hop = Params.onsetHop
        let fps = fs / Double(hop)
        let t0 = Double(win) / 2 / fs
        let nF = x.count >= win ? (x.count - win) / hop + 1 : 0
        guard nF >= 8 else { return .empty(fps: fps, t0: t0, frames: nF) }

        let half = win >> 1
        let fft = FFT(size: win)
        let w = FFT.hann(win)
        var re = [Double](repeating: 0, count: win), im = [Double](repeating: 0, count: win)

        // Bin to band, mel-spaced.
        let nb = Params.onsetBands
        func mel(_ f: Double) -> Double { 2595 * log10(1 + f / 700) }
        let mLo = mel(fs / Double(win) / 2), mHi = mel(fs / 2)
        var bandOf = [Int](repeating: 0, count: half + 1)
        var isLow = [Bool](repeating: false, count: half + 1)
        for k in 1...half {
            let f = Double(k) * fs / Double(win)
            bandOf[k] = min(nb - 1, max(0, Int(((mel(f) - mLo) / (mHi - mLo) * Double(nb)).rounded(.down))))
            isLow[k] = f <= Params.onsetLowHz
        }
        let lag = Params.onsetLag
        var hist = [Double](repeating: 0, count: (nb + 1) * (lag + 1))
        var cur = [Double](repeating: 0, count: nb + 1)
        var env = [Double](repeating: 0, count: nF), low = [Double](repeating: 0, count: nF)
        let gamma = Params.onsetGamma, scale = 2 / Double(win)
        var fluxSum = 0.0, lowSum = 0.0
        x.withUnsafeBufferPointer { x in
            for i in 0..<nF {
                let off = i * hop
                for j in 0..<win {
                    re[j] = Double(x[off + j]) * w[j]
                    im[j] = 0
                }
                fft.transform(&re, &im)
                for b in 0...nb { cur[b] = 0 }
                for k in 1...half {
                    let m = (re[k] * re[k] + im[k] * im[k]).squareRoot() * scale
                    cur[bandOf[k]] += m
                    if isLow[k] { cur[nb] += m }
                }
                let slot = (i % (lag + 1)) * (nb + 1)
                let prevSlot = ((i + 1) % (lag + 1)) * (nb + 1)
                var f = 0.0
                for b in 0...nb {
                    let v = log1p(gamma * cur[b])
                    hist[slot + b] = v
                    if i >= lag {
                        let d = v - hist[prevSlot + b]
                        if d > 0 {
                            if b < nb { f += d } else { low[i] = d }
                        }
                    }
                }
                env[i] = f
                fluxSum += f
                lowSum += low[i]
            }
        }
        let fluxMean = fluxSum / Double(nF) / Double(nb)
        let lowFluxMean = lowSum / Double(nF)
        let sorted = env.sorted(by: >)
        let top = max(1, nF / 10)
        let fluxPeak = sorted.prefix(top).reduce(0, +) / Double(top) / Double(nb)

        let halfWin = max(2, Int(jsRound(0.4 * fps)))
        removeLocalMean(&env, half: halfWin)
        removeLocalMean(&low, half: halfWin)
        normalizeRMS(&env)
        normalizeRMS(&low)

        // Onsets: local maxima above a floor, at least 50 ms apart.
        var count = 0, last = Int.min / 2
        let minGap = Int(jsRound(0.05 * fps))
        if nF > 2 {
            for i in 1..<(nF - 1) where env[i] > 1 && env[i] >= env[i - 1] && env[i] > env[i + 1] && i - last >= minGap {
                count += 1
                last = i
            }
        }
        return OnsetEnvelope(
            env: env, low: low, fps: fps, t0: t0, fluxMean: fluxMean,
            onsetRate: Double(count) / (Double(nF) / fps), lowFluxMean: lowFluxMean, fluxPeak: fluxPeak
        )
    }

    /// Subtracts the mean over `half` frames each side and keeps what's above it.
    static func removeLocalMean(_ x: inout [Double], half: Int) {
        let n = x.count
        var pre = [Double](repeating: 0, count: n + 1)
        for i in 0..<n { pre[i + 1] = pre[i] + x[i] }
        for i in 0..<n {
            let a = max(0, i - half), b = min(n, i + half + 1)
            let m = (pre[b] - pre[a]) / Double(b - a)
            let v = pre[i + 1] - pre[i] - m
            x[i] = v > 0 ? v : 0
        }
    }

    @discardableResult
    static func normalizeRMS(_ x: inout [Double]) -> Double {
        var s = 0.0
        for v in x { s += v * v }
        let r = (s / Double(max(1, x.count))).squareRoot()
        if r > 1e-9 {
            for i in x.indices { x[i] /= r }
        } else {
            for i in x.indices { x[i] = 0 }
        }
        return r
    }
}
