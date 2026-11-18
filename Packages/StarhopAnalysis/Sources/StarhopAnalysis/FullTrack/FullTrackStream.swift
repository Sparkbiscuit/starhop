import Accelerate
import Foundation

/// Takes decoded buffers as they come: mixes each to mono and decimates it to the analysis rate, and keeps
/// full-rate audio only for the loudest 30-second block so far and the block being filled.
struct FullTrackStream {
    let channels: Int
    private let probe: Probe?
    private let blockFrames: Int
    private let maxDecimated: Int
    private var decimator = StreamingDecimator(factor: FullTrackAnalyzer.factor)
    private var decimated: [Float] = []
    private var current: FullRateBlock
    private var loudest: FullRateBlock?
    private var mono: [Float] = []
    /// Full-rate frames taken so far.
    private(set) var frames = 0

    init(channels: Int, expectedSeconds: Double, probe: Probe?) {
        self.channels = max(1, min(2, channels))
        self.probe = probe
        blockFrames = Int(FullTrackAnalyzer.blockSeconds * FullTrackAnalyzer.decodeRate)
        maxDecimated = Int(FullTrackAnalyzer.maxDuration * FullTrackAnalyzer.analysisRate)
        current = FullRateBlock(channels: self.channels, capacity: blockFrames, probe: probe)
        let expected = Int((min(expectedSeconds, FullTrackAnalyzer.maxDuration) + 1) * FullTrackAnalyzer.analysisRate)
        decimated.reserveCapacity(min(maxDecimated, max(expected, 1 << 16)))
    }

    var seconds: Double {
        Double(frames) / FullTrackAnalyzer.decodeRate
    }

    /// Takes one interleaved buffer. Throws `.tooLong` once the decimated signal would pass
    /// `FullTrackAnalyzer.maxDuration`, before it grows any further.
    mutating func append(_ interleaved: UnsafeBufferPointer<Float>) throws {
        let n = interleaved.count / channels
        guard n > 0 else { return }

        // Mono, as Resample.mixToMono makes it.
        mono.removeAll(keepingCapacity: true)
        if channels == 1 {
            mono.append(contentsOf: UnsafeBufferPointer(rebasing: interleaved[0..<n]))
        } else {
            mono.append(contentsOf: repeatElement(0, count: n))
            mono.withUnsafeMutableBufferPointer { out in
                for i in 0..<n { out[i] = (interleaved[2 * i] + interleaved[2 * i + 1]) * 0.5 }
            }
        }

        let before = decimated.count
        decimator.push(mono, into: &decimated)
        if decimated.count > maxDecimated {
            decimated.removeSubrange(before...)
            throw FullTrackError.tooLong
        }
        probe?.decimated(decimated.count)

        // Full rate, split at block edges.
        var offset = 0
        while offset < n {
            let take = min(n - offset, blockFrames - current.frames)
            current.append(interleaved, frames: offset..<(offset + take), mono: mono)
            offset += take
            if current.frames == blockFrames { closeBlock() }
        }
        frames += n
    }

    /// A full block either becomes the loudest or is emptied for reuse, so no more than two are ever alive.
    private mutating func closeBlock() {
        if let loudest, current.meanSquare <= loudest.meanSquare {
            current.reset()
            return
        }
        loudest = current
        current = FullRateBlock(channels: channels, capacity: blockFrames, probe: probe)
    }

    struct Decoded {
        var decimated: [Float]
        /// The loudest block's channels at full rate.
        var loudest: [[Float]]
        var frames: Int
    }

    /// Ends the stream. The last, partial block counts when it's the only one, or at least half a block and
    /// louder than the loudest full one.
    mutating func finish() -> Decoded {
        decimator.finish(into: &decimated)
        probe?.decimated(decimated.count)
        let partial = current
        var chosen = loudest
        if chosen == nil || (partial.frames * 2 >= blockFrames && partial.meanSquare > chosen!.meanSquare) {
            chosen = partial.frames > 0 ? partial : chosen
        }
        let decoded = Decoded(decimated: decimated, loudest: chosen?.samples ?? [], frames: frames)
        // The caller owns the audio now; drop this stream's references so it's freed when the caller lets go.
        decimated = []
        loudest = nil
        current.reset(keepingCapacity: false)
        return decoded
    }
}

/// Up to 30 seconds of full-rate audio, one array per channel, and its mean square (of the mono mix).
final class FullRateBlock {
    private(set) var samples: [[Float]]
    private(set) var frames = 0
    private var sumSquares = 0.0
    private let probe: Probe?

    init(channels: Int, capacity: Int, probe: Probe?) {
        samples = (0..<channels).map { _ in
            var channel = [Float]()
            channel.reserveCapacity(capacity)
            return channel
        }
        self.probe = probe
        probe?.blockAllocated()
    }

    deinit {
        probe?.blockFreed()
    }

    var meanSquare: Double {
        frames > 0 ? sumSquares / Double(frames) : 0
    }

    func append(_ interleaved: UnsafeBufferPointer<Float>, frames range: Range<Int>, mono: [Float]) {
        let count = samples.count
        for c in 0..<count {
            for i in range { samples[c].append(interleaved[i * count + c]) }
        }
        var s: Float = 0
        mono.withUnsafeBufferPointer { m in
            vDSP_svesq(m.baseAddress! + range.lowerBound, 1, &s, vDSP_Length(range.count))
        }
        sumSquares += Double(s)
        frames += range.count
    }

    func reset(keepingCapacity: Bool = true) {
        for c in samples.indices { samples[c].removeAll(keepingCapacity: keepingCapacity) }
        frames = 0
        sumSquares = 0
    }
}

/// `Resample.decimate` a buffer at a time: the same Hamming-windowed sinc and the same arithmetic per
/// output sample, so the whole stream comes out as one call on the whole signal would.
struct StreamingDecimator {
    let factor: Int
    private let halfLen: Int
    private let taps: [Double]
    /// Input from global index `start` on (negative while it holds the zeros before the first sample).
    private var buffer: [Double]
    private var start: Int
    private var next = 0
    private var inputCount = 0
    private var scratch: [Double] = []

    init(factor: Int) {
        self.factor = factor
        halfLen = 8 * factor
        let len = 2 * halfLen + 1
        let fc = 0.435 / Double(factor)
        var taps = [Double](repeating: 0, count: len)
        var sum = 0.0
        for i in 0..<len {
            let m = Double(i - halfLen)
            let s = m == 0 ? 2 * fc : sin(2 * Double.pi * fc * m) / (Double.pi * m)
            let w = 0.54 - 0.46 * cos(2 * Double.pi * Double(i) / Double(len - 1))
            taps[i] = s * w
            sum += taps[i]
        }
        for i in 0..<len { taps[i] /= sum }
        self.taps = taps
        buffer = [Double](repeating: 0, count: halfLen)
        start = -halfLen
    }

    mutating func push(_ x: [Float], into out: inout [Float]) {
        guard !x.isEmpty else { return }
        let old = buffer.count
        buffer.append(contentsOf: repeatElement(0, count: x.count))
        buffer.withUnsafeMutableBufferPointer { b in
            x.withUnsafeBufferPointer { src in
                vDSP_vspdp(src.baseAddress!, 1, b.baseAddress! + old, 1, vDSP_Length(x.count))
            }
        }
        inputCount += x.count
        let last = inputCount - 1 - halfLen
        if last >= 0 { produce(through: last / factor, into: &out) }
    }

    /// Flushes the tail, reading zeros past the end as `Resample.decimate` does.
    mutating func finish(into out: inout [Float]) {
        guard inputCount > 0 else { return }
        buffer.append(contentsOf: repeatElement(0, count: halfLen))
        produce(through: (inputCount - 1) / factor, into: &out)
    }

    private mutating func produce(through last: Int, into out: inout [Float]) {
        let count = last - next + 1
        guard count > 0 else { return }
        let offset = next * factor - halfLen - start
        if scratch.count < count { scratch = [Double](repeating: 0, count: count) }
        buffer.withUnsafeBufferPointer { b in
            scratch.withUnsafeMutableBufferPointer { s in
                vDSP_desampD(b.baseAddress! + offset, vDSP_Stride(factor), taps, s.baseAddress!, vDSP_Length(count), vDSP_Length(taps.count))
            }
        }
        let old = out.count
        out.append(contentsOf: repeatElement(0, count: count))
        out.withUnsafeMutableBufferPointer { o in
            scratch.withUnsafeBufferPointer { s in
                vDSP_vdpsp(s.baseAddress!, 1, o.baseAddress! + old, 1, vDSP_Length(count))
            }
        }
        next = last + 1
        let drop = next * factor - halfLen - start
        if drop > 0 {
            buffer.removeFirst(drop)
            start += drop
        }
    }
}
