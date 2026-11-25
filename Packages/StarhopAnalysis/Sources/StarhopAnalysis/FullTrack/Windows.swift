import Accelerate
import Foundation
import StarhopCore

/// One 30-second window of a whole file, read as a preview would be.
struct WindowReading: Sendable {
    /// Decimated samples.
    var range: Range<Int>
    /// Seconds.
    var start: Double
    var end: Double
    /// RMS level of the decimated mono, dBFS.
    var level: Double
    var bpm: Double
    var bpmConfidence: Double
    var pulse: Double
    /// Onsets per second.
    var onsetRate: Double
    var chroma: [Double]
    var tuningCents: Double
    var tuningStrength = 0.0
    /// The window's bass chroma (50 to 250 Hz), only when `Windows.read` was asked for it.
    var bassChroma: [Double]?
    /// Whether it counted: loud enough, with a pulse like the body's.
    var kept = false
    fileprivate var tempo = TempoResult()
}

/// The windowed reading of a whole file's decimated signal (FullTrackAnalyzer).
enum Windows {
    /// Reads each window. Checks for cancelling between windows. `bass` also reads each window's bass chroma,
    /// for `KeyFeatures`; nothing else about a window changes.
    static func read(
        _ x: [Float], fs: Double, tempoRange: Range<Double>, bass: Bool = false, isCancelled: () -> Bool = { false },
        progress: (Double) -> Void
    ) throws(FullTrackError) -> [WindowReading] {
        let ranges = ranges(count: x.count, fs: fs)
        var windows: [WindowReading] = []
        windows.reserveCapacity(ranges.count)
        for (i, range) in ranges.enumerated() {
            if isCancelled() { throw .cancelled }
            let slice = range == x.indices ? x : Array(x[range])
            var ms: Float = 0
            vDSP_measqv(slice, 1, &ms, vDSP_Length(slice.count))
            let onset = OnsetEnvelope.compute(slice, fs: fs)
            let tempo = Tempo.estimate(onset, bpmMin: tempoRange.lowerBound, bpmMax: tempoRange.upperBound)
            let chroma = Key.chroma(slice, fs: fs)
            windows.append(WindowReading(
                range: range, start: Double(range.lowerBound) / fs, end: Double(range.upperBound) / fs,
                level: 10 * log10(max(Double(ms), 1e-12)), bpm: tempo.bpm, bpmConfidence: tempo.confidence,
                pulse: tempo.pulseClarity, onsetRate: onset.onsetRate, chroma: chroma.chroma, tuningCents: chroma.tuningCents,
                tuningStrength: chroma.tuningStrength,
                bassChroma: bass ? Key.bassChroma(slice, fs: fs, tuningCents: chroma.tuningCents) : nil, tempo: tempo
            ))
            progress(Double(i + 1) / Double(ranges.count))
        }
        markKept(&windows)
        return windows
    }

    /// 30-second windows 15 seconds apart, the last one flush with the end. Under 45 seconds, one window.
    static func ranges(count n: Int, fs: Double) -> [Range<Int>] {
        let length = Int(FullTrackAnalyzer.windowSeconds * fs)
        let hop = Int(FullTrackAnalyzer.windowHop * fs)
        guard Double(n) >= FullTrackAnalyzer.singleWindowBelow * fs else { return [0..<n] }
        var ranges: [Range<Int>] = []
        var start = 0
        while start + length <= n {
            ranges.append(start..<(start + length))
            start += hop
        }
        if let last = ranges.last, last.upperBound < n { ranges.append((n - length)..<n) }
        return ranges
    }

    /// Drops windows much quieter than the loud stretches (intros, outros, fades) and, of the rest, those
    /// with no clear pulse next to the body's (beatless breakdowns): a much weaker periodicity, or far fewer
    /// onsets. Periodicity alone isn't enough: chords changing every two seconds repeat on the bar and
    /// scored 0.5 against a drum loop's 0.9; their onset rate is what gives them away. A file that's
    /// beatless throughout keeps its loud windows.
    static func markKept(_ windows: inout [WindowReading]) {
        guard windows.count > 1 else {
            for i in windows.indices { windows[i].kept = true }
            return
        }
        let loudRef = Loudness.percentile(windows.map(\.level), 0.9)
        let loud = windows.indices.filter { windows[$0].level >= loudRef - FullTrackAnalyzer.quietDropDB }
        let pulseRef = Loudness.percentile(loud.map { windows[$0].pulse }, 0.75)
        let rateRef = Loudness.percentile(loud.map { windows[$0].onsetRate }, 0.75)
        var kept = loud.filter {
            windows[$0].bpm > 0 && windows[$0].pulse >= FullTrackAnalyzer.weakPulseShare * pulseRef
                && windows[$0].onsetRate >= FullTrackAnalyzer.sparseOnsetShare * rateRef
        }
        if kept.isEmpty { kept = loud }
        for i in kept { windows[i].kept = true }
    }

    struct Pooled {
        var tempo: TempoResult
        /// Seconds from the file's start to the first beat of the grid.
        var beatOffset: Double
        /// The winning cluster's share of the tempo votes' weight, 0 to 1.
        var agreement: Double
        var tempoSpan: Range<Double>
        var key: Key.Estimate
        var tuningCents: Double
        /// The reranker's inputs, when the windows carry bass chroma.
        var features: KeyFeatures?
    }

    /// BPM by vote, cluster and a second read of the longest agreeing run; key from the kept windows'
    /// chroma, weighted by level: the template's top five, reordered by `reranker` when there is one
    /// (`Key.wholeFile`).
    static func pool(
        _ windows: [WindowReading], decimated x: [Float], fs: Double, tempoRange: Range<Double>, reranker: KeyReranker?
    ) -> Pooled {
        let kept = windows.indices.filter { windows[$0].kept }
        let topLevel = kept.map { windows[$0].level }.max() ?? 0
        func weight(_ i: Int) -> Double {
            pow(10, (windows[i].level - topLevel) / 20)
        }

        // Key: level-weighted chroma, the loudest window at weight 1.
        var chroma = [Double](repeating: 0, count: 12)
        var tuning = 0.0, tuningWeight = 0.0
        for i in kept {
            let w = weight(i)
            for c in 0..<12 { chroma[c] += w * windows[i].chroma[c] }
            tuning += w * windows[i].tuningCents
            tuningWeight += w
        }
        let peak = chroma.max() ?? 0
        if peak > 0 { chroma = chroma.map { $0 / peak } }
        let scores = Key.templateScores(chroma)
        let features = keyFeatures(windows, kept: kept, weight: weight, pooled: chroma, scores: scores)
        let key = Key.wholeFile(features, scores: scores, reranker: reranker)

        // BPM: votes folded into one octave from the range's floor, clustered within 1.5%.
        let floor = max(20, tempoRange.lowerBound)
        func folded(_ bpm: Double) -> Double {
            let f = log2(bpm / floor)
            return f - f.rounded(.down)
        }
        func apart(_ a: Double, _ b: Double) -> Double {
            let d = abs(a - b)
            return min(d, 1 - d)
        }
        let tolerance = log2(1 + FullTrackAnalyzer.clusterTolerance)
        let voters = kept.filter { windows[$0].bpm > 0 }
        guard !voters.isEmpty else {
            let span = windows.first.map { $0.start..<$0.end } ?? 0..<0
            return Pooled(
                tempo: TempoResult(), beatOffset: 0, agreement: 0, tempoSpan: span, key: key,
                tuningCents: tuningWeight > 0 ? tuning / tuningWeight : 0, features: features
            )
        }
        let votes = voters.map { (index: $0, at: folded(windows[$0].bpm), weight: max(1e-6, windows[$0].bpmConfidence) * weight($0)) }
        var center = votes[0].at, best = -1.0
        for v in votes {
            let score = votes.filter { apart($0.at, v.at) <= tolerance }.reduce(0) { $0 + $1.weight }
            if score > best {
                best = score
                center = v.at
            }
        }
        let members = votes.filter { apart($0.at, center) <= tolerance }
        let total = votes.reduce(0) { $0 + $1.weight }
        let agreement = total > 0 ? members.reduce(0) { $0 + $1.weight } / total : 0

        // The longest run of neighbouring windows in the cluster (the heavier on a tie).
        var runs: [[Int]] = []
        for m in members.map(\.index) {
            if let last = runs.last?.last, last == m - 1 { runs[runs.count - 1].append(m) } else { runs.append([m]) }
        }
        func runWeight(_ run: [Int]) -> Double {
            run.reduce(0) { sum, i in sum + (members.first { $0.index == i }?.weight ?? 0) }
        }
        let run = runs.max { a, b in a.count != b.count ? a.count < b.count : runWeight(a) < runWeight(b) } ?? [members[0].index]

        // Read the run again as one stretch. One window is already read.
        let first = windows[run.first!], last = windows[run.last!]
        var tempo = first.tempo
        var spanStart = first.start
        if run.count > 1 {
            let span = first.range.lowerBound..<last.range.upperBound
            let onset = OnsetEnvelope.compute(Array(x[span]), fs: fs)
            let stretch = Tempo.estimate(onset, bpmMin: tempoRange.lowerBound, bpmMax: tempoRange.upperBound)
            if stretch.bpm > 0, apart(folded(stretch.bpm), center) <= tolerance {
                tempo = stretch
            } else {
                // The stretch disagrees with its own windows: keep the surest of them.
                let surest = run.max { windows[$0].bpmConfidence < windows[$1].bpmConfidence }!
                tempo = windows[surest].tempo
                spanStart = windows[surest].start
            }
        }
        // Back onto the file's clock. (fmod is exact, so a run starting at 0 keeps its offset to the bit.)
        var beatOffset = spanStart + tempo.beatOffset
        if tempo.bpm > 0 {
            beatOffset = beatOffset.truncatingRemainder(dividingBy: 60 / tempo.bpm)
            if beatOffset < 0 { beatOffset += 60 / tempo.bpm }
        }
        return Pooled(
            tempo: tempo, beatOffset: beatOffset, agreement: agreement, tempoSpan: first.start..<last.end, key: key,
            tuningCents: tuningWeight > 0 ? tuning / tuningWeight : 0, features: features
        )
    }

    /// `KeyFeatures` from the windows `pool` just read the key from: `pooled` and `scores` are its own
    /// (the peak-scaled chroma the key was picked from and that chroma's 24 template scores); the bass
    /// chroma, spread and tuning strength are pooled over the same kept windows with the same weights.
    /// Nil unless the windows carry bass chroma.
    private static func keyFeatures(
        _ windows: [WindowReading], kept: [Int], weight: (Int) -> Double, pooled: [Double], scores: [Double]
    ) -> KeyFeatures? {
        guard windows.allSatisfy({ $0.bassChroma != nil }) else { return nil }
        func unit(_ a: [Double]) -> [Double] {
            let sum = a.reduce(0, +)
            return sum > 0 ? a.map { $0 / sum } : a
        }
        var bass = [Double](repeating: 0, count: 12)
        var mean = [Double](repeating: 0, count: 12), meanSquare = [Double](repeating: 0, count: 12)
        var strength = 0.0, total = 0.0
        for i in kept {
            let w = weight(i)
            let own = unit(windows[i].chroma)
            for c in 0..<12 {
                bass[c] += w * (windows[i].bassChroma?[c] ?? 0)
                mean[c] += w * own[c]
                meanSquare[c] += w * own[c] * own[c]
            }
            strength += w * windows[i].tuningStrength
            total += w
        }
        var spread = [Double](repeating: 0, count: 12)
        if total > 0 {
            for c in 0..<12 {
                let m = mean[c] / total
                spread[c] = max(0, meanSquare[c] / total - m * m).squareRoot()
            }
        }
        return KeyFeatures(
            chroma: unit(pooled), bassChroma: unit(bass), chromaSpread: spread, templateScores: scores,
            tuningStrength: total > 0 ? strength / total : 0
        )
    }
}
