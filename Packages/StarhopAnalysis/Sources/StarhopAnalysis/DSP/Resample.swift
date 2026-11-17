import Accelerate
import Foundation

/// The web's `dsp/resample.ts`.
enum Resample {
    /// The channels averaged into one, cut to the shortest. One channel comes back as it is.
    static func mixToMono(_ channels: [[Float]]) -> [Float] {
        guard let first = channels.first else { return [] }
        if channels.count == 1 { return first }
        let n = channels.map(\.count).min() ?? 0
        if channels.count == 2 {
            let a = channels[0], b = channels[1]
            return [Float](unsafeUninitializedCapacity: n) { out, count in
                for i in 0..<n { out[i] = (a[i] + b[i]) * 0.5 }
                count = n
            }
        }
        let g = 1 / Float(channels.count)
        var out = [Float](repeating: 0, count: n)
        for c in channels {
            for i in 0..<n { out[i] += c[i] * g }
        }
        return out
    }

    /// Integer-factor decimation through a Hamming-windowed sinc low-pass (cutoff about 0.435 of the new
    /// rate). Output sample j sits on input sample j * factor; the window runs onto zeros past either end.
    /// The filter runs in double precision, as the web's does, through `vDSP_desampD`.
    static func decimate(_ x: [Float], factor: Int) -> [Float] {
        guard factor > 1 else { return x }
        let n = x.count
        guard n > 0 else { return [] }
        let halfLen = 8 * factor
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

        let outLen = (n - 1) / factor + 1
        var padded = [Double](repeating: 0, count: n + 2 * halfLen)
        padded.withUnsafeMutableBufferPointer { p in
            x.withUnsafeBufferPointer { src in
                vDSP_vspdp(src.baseAddress!, 1, p.baseAddress! + halfLen, 1, vDSP_Length(n))
            }
        }
        var out = [Double](repeating: 0, count: outLen)
        vDSP_desampD(padded, vDSP_Stride(factor), taps, &out, vDSP_Length(outLen), vDSP_Length(len))
        return vDSP.doubleToFloat(out)
    }
}
