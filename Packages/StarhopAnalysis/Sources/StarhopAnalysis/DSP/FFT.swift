import Accelerate
import Foundation

/// An in-place, unscaled, double-precision complex FFT of one power-of-two size: the web's `fft.ts` on
/// vDSP. Forward is e^(-i...), as there. One per analysis and per size, never shared between threads.
final class FFT {
    let size: Int
    private let log2n: vDSP_Length
    private let setup: FFTSetupD

    init(size: Int) {
        precondition(size >= 2 && size & (size - 1) == 0, "FFT size must be a power of two, got \(size)")
        self.size = size
        log2n = vDSP_Length(size.trailingZeroBitCount)
        guard let setup = vDSP_create_fftsetupD(log2n, FFTRadix(kFFTRadix2)) else {
            fatalError("vDSP couldn't set up an FFT of size \(size)")
        }
        self.setup = setup
    }

    deinit {
        vDSP_destroy_fftsetupD(setup)
    }

    /// Forward transform of `re` + i`im` in place. Both must hold `size` values.
    func transform(_ re: inout [Double], _ im: inout [Double]) {
        precondition(re.count == size && im.count == size)
        re.withUnsafeMutableBufferPointer { r in
            im.withUnsafeMutableBufferPointer { i in
                var split = DSPDoubleSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                vDSP_fft_zipD(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
            }
        }
    }

    static func nextPow2(_ n: Int) -> Int {
        var p = 1
        while p < n { p <<= 1 }
        return p
    }

    /// A periodic Hann window of length `n`.
    static func hann(_ n: Int) -> [Double] {
        (0..<n).map { 0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(n)) }
    }
}

/// JavaScript's `Math.round`: halves go up, toward positive infinity.
@inline(__always)
func jsRound(_ x: Double) -> Double {
    (x + 0.5).rounded(.down)
}

@inline(__always)
func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
    v < lo ? lo : (v > hi ? hi : v)
}

func round3(_ v: Double) -> Double { jsRound(v * 1000) / 1000 }
func round4(_ v: Double) -> Double { jsRound(v * 10000) / 10000 }
