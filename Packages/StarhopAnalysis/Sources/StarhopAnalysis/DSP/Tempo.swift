import Foundation

/// The tempo estimator from the web's `dsp/tempo.ts` (`estimateTempo`), step for step.
struct TempoResult {
    var bpm = 0.0
    var confidence = 0.0
    var candidates: [TempoCandidate] = []
    /// Seconds from the start of the audio to the first beat of the grid.
    var beatOffset = 0.0
    /// Mean autocorrelation at multiples of the beat period (0 to 1): how periodic the clip is.
    var pulseClarity = 0.0
    /// comb(period / 2) / comb(period): how strongly the double-time level is there.
    var doubleRatio = 0.0
    /// Mean onset strength half a beat after the grid over that on the grid, full band and low band.
    var offbeatRatio = 0.0
    var lowOffbeatRatio = 0.0
    /// How much of the low band's (kick's) onset strength sits on one sixteenth of the bar: the peak of
    /// the bar's sixteen-step low-band pattern over its mean. About 2 to 3.5 when kicks land on every beat,
    /// 5 and up when one kick a bar carries it, a half-time feel. 0 under two bars (energy v2).
    var kickConcentration = 0.0
}

enum Tempo {
    static func estimate(_ o: OnsetEnvelope, bpmMin bpmMinIn: Double, bpmMax bpmMaxIn: Double) -> TempoResult {
        let env = o.env, low = o.low, fps = o.fps
        let n = env.count
        var bpmMin = bpmMinIn, bpmMax = bpmMaxIn
        if !(bpmMin > 20) { bpmMin = 20 }
        if !(bpmMax > bpmMin * 1.05) { bpmMax = bpmMin * 2 }
        var energy = 0.0
        for v in env { energy += v }
        guard Double(n) >= fps * 2.5, energy > 0 else { return TempoResult() }

        let maxLag = min(n - 1, Int((0.7 * Double(n)).rounded(.down)))
        let acfRaw = autocorr(env, maxLag: maxLag)
        let acf = autocorr(smooth3(env, passes: 2), maxLag: maxLag)
        let combMax = Double(min(maxLag, Int(jsRound(Params.combSeconds * fps))))

        /// Mean ACF at whole multiples of the period (frames). The binary multiples (beat, two beats, bar,
        /// two bars) count extra: a true beat repeats at bar lengths, a 3:2 or 4:3 impostor doesn't.
        func comb(_ period: Double) -> Double {
            let kMax = Int((combMax / period).rounded(.down))
            guard kMax >= 1 else { return 0 }
            var s = 0.0
            for k in 1...kMax { s += interp(acf, Double(k) * period) }
            var s2 = 0.0, c2 = 0.0
            var k = 1
            while k <= kMax {
                s2 += interp(acf, Double(k) * period)
                c2 += 1
                k *= 2
            }
            let wb = Params.combBinaryWeight
            return (1 - wb) * (s / Double(kMax)) + wb * (s2 / c2)
        }
        func periodOf(_ bpm: Double) -> Double { 60 * fps / bpm }
        func prior(_ bpm: Double) -> Double {
            let d = log2(bpm / Params.priorCenter) / Params.priorSigma
            return exp(-0.5 * d * d)
        }

        // 1. Octave-invariant pulse search over the allowed range.
        let step = Params.tempoStep
        let nG = max(2, Int(((bpmMax - bpmMin) / step).rounded(.down)))
        var scores = [Double](repeating: 0, count: nG)
        for g in 0..<nG {
            let t = periodOf(bpmMin + Double(g) * step)
            scores[g] = max(comb(t), Params.twoBeatWeight * comb(2 * t))
        }
        struct Peak { var bpm: Double; var s: Double }
        var peaks: [Peak] = []
        for g in 0..<nG {
            let l = g > 0 ? scores[g - 1] : -Double.infinity
            let r = g < nG - 1 ? scores[g + 1] : -Double.infinity
            if scores[g] >= l, scores[g] > r, scores[g] > 0 {
                peaks.append(Peak(bpm: bpmMin + Double(g) * step, s: scores[g]))
            }
        }
        guard !peaks.isEmpty else { return TempoResult() }
        peaks = stableSorted(peaks) { $0.s * prior($0.bpm) > $1.s * prior($1.bpm) }
        let best = peaks[0]

        // 2. The slowest octave of the winner inside the range.
        var bpm = best.bpm
        while bpm / 2 >= bpmMin { bpm /= 2 }

        // 3. Refine the period on a long comb over the unsmoothed ACF.
        var period = periodOf(bpm)
        do {
            func fine(_ p: Double) -> Double {
                let kMax = Int((Double(maxLag - 1) / p).rounded(.down))
                guard kMax >= 1 else { return 0 }
                var sum = 0.0
                for k in 1...kMax { sum += interp(acfRaw, Double(k) * p) }
                return sum / Double(kMax)
            }
            let span = bpm * 0.012, fstep = 0.01
            var bb = bpm, bs = fine(period)
            var b = bpm - span
            while b <= bpm + span {
                let sc = fine(periodOf(b))
                if sc > bs {
                    bs = sc
                    bb = b
                }
                b += fstep
            }
            bpm = bb
            period = periodOf(bpm)
        }

        // 4. Beat phase: slide the grid over the kick-weighted envelope.
        var mix = [Double](repeating: 0, count: n)
        for i in 0..<n { mix[i] = env[i] + Params.phaseLowWeight * low[i] }
        let mixS = smooth3(mix, passes: 1)
        func gridScore(_ period: Double, _ phase: Double) -> Double {
            var s = 0.0, c = 0.0
            var p = phase
            while p < Double(n - 1) {
                s += interp(mixS, p)
                c += 1
                p += period
            }
            return c > 0 ? s / c : 0
        }
        func bestPhase(_ period: Double) -> (phase: Double, score: Double, mean: Double) {
            var bp = 0.0, bs = -Double.infinity, sum = 0.0, cnt = 0.0
            var ph = 0.0
            while ph < period {
                let s = gridScore(period, ph)
                sum += s
                cnt += 1
                if s > bs {
                    bs = s
                    bp = ph
                }
                ph += 0.25
            }
            let a = gridScore(period, bp - 0.25 < 0 ? bp - 0.25 + period : bp - 0.25)
            let c = gridScore(period, (bp + 0.25).truncatingRemainder(dividingBy: period))
            let den = a - 2 * bs + c
            if den < 0 { bp += 0.25 * 0.5 * (a - c) / den }
            let phase = (bp.truncatingRemainder(dividingBy: period) + period).truncatingRemainder(dividingBy: period)
            return (phase, bs, sum / cnt)
        }
        let envS = smooth3(env, passes: 1), lowS0 = smooth3(low, passes: 1)
        func meanAt(_ a: [Double], _ period: Double, _ phase: Double) -> Double {
            var sum = 0.0, c = 0.0
            var p = phase
            while p < Double(n - 1) {
                var m = 0.0
                for d in -1...1 { m = max(m, interp(a, p + Double(d))) }
                sum += m
                c += 1
                p += period
            }
            return c > 0 ? sum / c : 0
        }
        func offbeat(_ period: Double, _ phase: Double) -> (full: Double, low: Double) {
            let half = (phase + period / 2).truncatingRemainder(dividingBy: period)
            let onF = meanAt(envS, period, phase), onL = meanAt(lowS0, period, phase)
            return (
                onF > 0 ? meanAt(envS, period, half) / onF : 0,
                onL > 0 ? meanAt(lowS0, period, half) / onL : 0
            )
        }

        var ph = bestPhase(period)
        var ob = offbeat(period, ph.phase)
        // Octave: move to double time when the off-beats are as strong as the beats. Above bpmMax the
        // off-beat has to be clearly stronger in some band (a backbeat at the fast level).
        for _ in 0..<4 {
            let dbl = bpm * 2
            let inRange = dbl < bpmMax
            if !inRange, dbl > Params.fastMaxBPM || bpmMax > Params.fastMaxBPM { break }
            let need = inRange ? Params.inRangeOffbeatRatio : Params.fastOffbeatRatio
            let cT = comb(period), cH = comb(period / 2)
            if max(ob.full, ob.low) < need || cH < Params.fastCombRatio * cT { break }
            bpm = dbl
            period /= 2
            ph = bestPhase(period)
            ob = offbeat(period, ph.phase)
            if !inRange { break }
        }

        // Snap to a whole BPM when close and the grid fits almost as well.
        let rounded = jsRound(bpm)
        if abs(bpm - rounded) <= Params.snapTolerance, bpm != rounded {
            let tr = periodOf(rounded)
            let phr = bestPhase(tr)
            if phr.score >= 0.97 * ph.score {
                bpm = rounded
                period = tr
                ph = phr
            }
        }
        bpm = jsRound(bpm * 10) / 10
        if abs(bpm - jsRound(bpm)) < 0.05 { bpm = jsRound(bpm) }

        let periodSec = period / fps
        var beatOffset = o.t0 + ph.phase / fps
        beatOffset = (beatOffset.truncatingRemainder(dividingBy: periodSec) + periodSec).truncatingRemainder(dividingBy: periodSec)

        // 5. The kick pattern: low-band onsets averaged over the sixteen sixteenths of a bar. (The web's
        //    downbeat pass, which only names a slot, isn't ported: nothing here reports a downbeat.)
        var kickConcentration = 0.0
        do {
            var steps = [Double](repeating: 0, count: 16), counts = [Double](repeating: 0, count: 16)
            var k = 0
            var p = ph.phase
            while p < Double(n - 1) {
                var m = 0.0
                for d in -1...1 { m = max(m, interp(low, p + Double(d))) }
                steps[k % 16] += m
                counts[k % 16] += 1
                p += period / 4
                k += 1
            }
            if k >= 32 {
                for s in 0..<16 { steps[s] /= max(1, counts[s]) }
                let mean = steps.reduce(0, +) / 16
                if mean > 0 { kickConcentration = (steps.max() ?? 0) / mean }
            }
        }

        // 6. Confidence and candidates.
        let beatLevel = max(0, comb(period))
        let pulse = max(beatLevel, comb(2 * period))
        let doubleRatio = beatLevel > 0 ? max(0, comb(period / 2)) / beatLevel : 0
        func isOctave(_ a: Double, _ b: Double) -> Bool {
            let r = log2(a / b)
            return abs(r - jsRound(r)) < 0.06
        }
        var rival: Peak?
        for p in peaks where !isOctave(p.bpm, bpm) {
            if rival == nil || p.s > rival!.s { rival = p }
        }
        let bestS = max(best.s, 1e-9)
        let margin = rival.map { max(0, 1 - $0.s / bestS) } ?? 1
        let contrast = ph.score > 0 ? max(0, 1 - ph.mean / ph.score) : 0
        let confidence = max(0, min(1, confidenceFrom(pulse: pulse, margin: margin, contrast: contrast)))

        var candidates = [TempoCandidate(bpm: bpm, score: round3(best.s))]
        let alt = bpm * 2 <= 220 ? bpm * 2 : bpm / 2
        let altAlt = bpm / 2 >= 55 && alt != bpm / 2 ? bpm / 2 : 0
        let altScore = max(0, comb(periodOf(alt)))
        candidates.append(TempoCandidate(bpm: jsRound(alt * 10) / 10, score: round3(min(altScore, best.s * 0.99))))
        if let rival {
            candidates.append(TempoCandidate(bpm: jsRound(rival.bpm * 10) / 10, score: round3(min(rival.s, best.s * 0.99))))
        } else if altAlt != 0 {
            let s = min(max(0, comb(periodOf(altAlt))), best.s * 0.99)
            candidates.append(TempoCandidate(bpm: jsRound(altAlt * 10) / 10, score: round3(s)))
        }
        let rest = stableSorted(Array(candidates.dropFirst())) { $0.score > $1.score }

        return TempoResult(
            bpm: bpm, confidence: confidence, candidates: [candidates[0]] + rest, beatOffset: beatOffset,
            pulseClarity: pulse, doubleRatio: doubleRatio, offbeatRatio: ob.full, lowOffbeatRatio: ob.low,
            kickConcentration: kickConcentration
        )
    }

    /// Pulse clarity, margin over the best non-octave rival and grid contrast, mapped onto 0 to 0.95.
    static func confidenceFrom(pulse: Double, margin: Double, contrast: Double) -> Double {
        let a = min(1, pulse / 0.35)
        let b = min(1, margin / 0.4)
        let c = min(1, contrast / 0.6)
        return min(0.95, 0.45 * a + 0.35 * b + 0.2 * c)
    }

    /// Unbiased autocorrelation of x minus its mean, normalized so lag 0 is 1. Two forward FFTs, as the
    /// web does: the power spectrum is real and even, so the second forward pass is the inverse times N.
    static func autocorr(_ x: [Double], maxLag: Int) -> [Double] {
        let n = x.count
        let size = FFT.nextPow2(2 * n)
        var re = [Double](repeating: 0, count: size), im = [Double](repeating: 0, count: size)
        var mean = 0.0
        for v in x { mean += v }
        mean /= Double(n)
        for i in 0..<n { re[i] = x[i] - mean }
        let fft = FFT(size: size)
        fft.transform(&re, &im)
        for i in 0..<size {
            re[i] = re[i] * re[i] + im[i] * im[i]
            im[i] = 0
        }
        fft.transform(&re, &im)
        var out = [Double](repeating: 0, count: maxLag + 1)
        let r0 = re[0] / Double(n)
        guard r0 > 0 else { return out }
        for l in 0...maxLag { out[l] = re[l] / Double(n - l) / r0 }
        return out
    }

    static func interp(_ a: [Double], _ pos: Double) -> Double {
        if pos <= 0 { return a[0] }
        let i = Int(pos.rounded(.down))
        if i >= a.count - 1 { return a[a.count - 1] }
        let f = pos - Double(i)
        return a[i] * (1 - f) + a[i + 1] * f
    }

    static func smooth3(_ x: [Double], passes: Int) -> [Double] {
        var a = x
        for _ in 0..<passes {
            var b = [Double](repeating: 0, count: a.count)
            for i in a.indices {
                let l = i > 0 ? a[i - 1] : a[i], r = i < a.count - 1 ? a[i + 1] : a[i]
                b[i] = 0.25 * l + 0.5 * a[i] + 0.25 * r
            }
            a = b
        }
        return a
    }
}

/// A stable sort, as JavaScript's `Array.prototype.sort` is: ties keep their order.
func stableSorted<T>(_ items: [T], by areInIncreasingOrder: (T, T) -> Bool) -> [T] {
    items.enumerated().sorted { a, b in
        if areInIncreasingOrder(a.element, b.element) { return true }
        if areInIncreasingOrder(b.element, a.element) { return false }
        return a.offset < b.offset
    }.map(\.element)
}
