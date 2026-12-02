import CoreGraphics
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// A pre-rendered nebula field (docs/design/desk/2026-11-17-nebula.md): soft, structured, static clouds in
/// the keys' colours, drawn once off the main actor and then shown through the camera as one image, never
/// blurred per frame. The Wheel's clouds sit on its cells, brighter where a key's songs gather; the
/// Constellations' clouds gather round their stars.
struct NebulaRecipe: Sendable, Hashable {
    /// One soft Gaussian blob, in layout points.
    struct Blob: Sendable, Hashable {
        var x: Double
        var y: Double
        /// 1σ.
        var sigma: Double
        var red: Double
        var green: Double
        var blue: Double
        /// Opacity at the middle.
        var peak: Double
    }

    /// The layout rect the image covers.
    var minX: Double
    var minY: Double
    var width: Double
    var height: Double
    /// Pixels per layout point.
    var scale: Double
    /// The noise texture repeats every this many layout points.
    var noisePeriod: Double
    var blobs: [Blob]
    /// Keeps the middle quiet (the Wheel's hub): inside this radius round the origin the clouds fade to 30%.
    var quietRadius: Double?
}

/// A rendered field and the layout rect it covers.
struct NebulaField: @unchecked Sendable {
    let image: CGImage
    let minX: Double
    let minY: Double
    let width: Double
    let height: Double

    /// The bitmap's size in memory.
    var byteCount: Int { image.bytesPerRow * image.height }
}

/// Fields rendered this run, by recipe, for every window, so switching back and forth costs nothing: kept to
/// `byteLimit` (a field is up to 2048 pixels a side at 8 bytes a pixel, 32 MB, and ten of them had held over
/// 100 MB), the least recently used going first. It empties when a sky leaves or memory runs short. The
/// fields stay 16 bits a channel: 8 bands into hard-edged islands at the clouds' faint peaks.
@MainActor
enum NebulaCache {
    static let byteLimit = 48 << 20

    private static var fields: [NebulaRecipe: NebulaField] = [:]
    /// Least recently used first.
    private static var order: [NebulaRecipe] = []
    private(set) static var bytes = 0

    static func field(for recipe: NebulaRecipe) -> NebulaField? {
        guard let field = fields[recipe] else { return nil }
        if let i = order.firstIndex(of: recipe) { order.append(order.remove(at: i)) }
        return field
    }

    static func store(_ field: NebulaField, for recipe: NebulaRecipe) {
        if let old = fields[recipe] {
            bytes -= old.byteCount
            order.removeAll { $0 == recipe }
        }
        fields[recipe] = field
        order.append(recipe)
        bytes += field.byteCount
        // The newest stays even alone over the limit: it's the one on screen.
        while bytes > byteLimit, order.count > 1 {
            let oldest = order.removeFirst()
            bytes -= fields.removeValue(forKey: oldest)?.byteCount ?? 0
        }
    }

    static func purge() {
        fields.removeAll()
        order.removeAll()
        bytes = 0
    }

    /// Posted on the main queue when memory runs short, after the cache has emptied.
    static let memoryWarning = Notification.Name("StarMapNebulaMemoryWarning")

    /// Watches for memory running short, once per run: iOS's memory warning, the Mac's memory pressure.
    static func watchMemory() {
        _ = watcher
    }

    private static let watcher: AnyObject? = {
        #if canImport(UIKit)
        return NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { memoryRanShort() }
        } as AnyObject
        #else
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler {
            MainActor.assumeIsolated { memoryRanShort() }
        }
        source.resume()
        return source
        #endif
    }()

    private static func memoryRanShort() {
        purge()
        NotificationCenter.default.post(name: memoryWarning, object: nil)
    }
}

enum NebulaRenderer {
    /// The biggest side an image gets, in pixels.
    static let maximumSide = 2048.0
    /// The inverse of the texture's average, so clouds keep their peak on average.
    static let noiseCompensation = 1.6

    @concurrent
    static func renderStill(_ recipe: NebulaRecipe) async -> NebulaField? {
        render(recipe, isCancelled: { Task.isCancelled })
    }

    /// Renders the field: every blob a radial Gaussian (three σ out), added together (`plusLighter`), then
    /// multiplied by the shared noise texture (alpha × (0.45 + 0.55 × noise)) so the blobs break into wisps
    /// and dark lanes. Pure; safe off the main actor.
    static func render(_ recipe: NebulaRecipe, isCancelled: () -> Bool = { false }) -> NebulaField? {
        guard !isCancelled(), recipe.width > 0, recipe.height > 0, !recipe.blobs.isEmpty else { return nil }
        let scale = min(recipe.scale, maximumSide / max(recipe.width, recipe.height))
        let w = max(1, Int((recipe.width * scale).rounded(.up)))
        let h = max(1, Int((recipe.height * scale).rounded(.up)))
        // 16 bits a channel: the clouds peak at a few percent, and premultiplied 8-bit has only a handful of
        // levels there, so it bands into hard-edged islands.
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 16, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
              ) else { return nil }
        context.interpolationQuality = .high
        // Layout points, y down, onto the bitmap.
        context.translateBy(x: 0, y: CGFloat(h))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -recipe.minX, y: -recipe.minY)
        let field = CGRect(x: recipe.minX, y: recipe.minY, width: recipe.width, height: recipe.height)

        context.saveGState()
        if let mask = noiseMask(for: recipe, scale: scale) {
            context.clip(to: field, mask: mask)
        }
        context.setBlendMode(.plusLighter)
        for blob in recipe.blobs where blob.peak > 0.0005 && blob.sigma > 0 {
            guard !isCancelled() else { return nil }
            // The texture averages about 0.62 (0.45 + 0.55 × noise, then the second tiling at half
            // strength): lifting the peak by its inverse keeps a cloud's average where the spec puts it.
            let peak = min(1, blob.peak * noiseCompensation)
            let color = { (alpha: Double) in [blob.red, blob.green, blob.blue, alpha].map { CGFloat($0) } }
            // A Gaussian, sampled at 0, 1σ, 2σ and 3σ.
            let components = color(peak) + color(peak * 0.6065) + color(peak * 0.1353) + color(0)
            guard let gradient = CGGradient(colorSpace: space, colorComponents: components, locations: [0, 1.0 / 3, 2.0 / 3, 1], count: 4) else { continue }
            let center = CGPoint(x: blob.x, y: blob.y)
            context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: blob.sigma * 3, options: [])
        }
        context.restoreGState()

        if let quiet = recipe.quietRadius, quiet > 0 {
            // Keep the hub's readout crisp: the middle down to 30%.
            context.setBlendMode(.destinationOut)
            let black = { (alpha: Double) -> [CGFloat] in [0, 0, 0, CGFloat(alpha)] }
            if let gradient = CGGradient(colorSpace: space, colorComponents: black(0.7) + black(0.7) + black(0), locations: [0, 0.7, 1], count: 3) {
                context.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: quiet * 1.4, options: [])
            }
        }
        guard !isCancelled(), let image = context.makeImage() else { return nil }
        return NebulaField(image: image, minX: recipe.minX, minY: recipe.minY, width: recipe.width, height: recipe.height)
    }

    /// The noise texture tiled across the field at its period, as a grayscale mask (white keeps a cloud).
    static func noiseMask(for recipe: NebulaRecipe, scale: Double) -> CGImage? {
        guard let tile = tile.image, recipe.noisePeriod > 0 else { return nil }
        // The texture is soft: a third of the image's resolution is plenty.
        let maskScale = min(scale, 0.75)
        let w = max(1, Int((recipe.width * maskScale).rounded(.up)))
        let h = max(1, Int((recipe.height * maskScale).rounded(.up)))
        guard let context = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.scaleBy(x: maskScale, y: maskScale)
        // Anchored to the layout's origin, so the texture stays put however the field is framed.
        context.translateBy(x: -recipe.minX, y: -recipe.minY)
        // Two tilings at periods a golden ratio apart, the second multiplied in at half strength, so the
        // repeat never lines up into a visible grid.
        for (k, period) in [recipe.noisePeriod, recipe.noisePeriod * 1.618].enumerated() {
            let shift = k == 0 ? 0 : period * 0.37
            let x0 = ((recipe.minX - shift) / period).rounded(.down) * period + shift
            let y0 = ((recipe.minY - shift) / period).rounded(.down) * period + shift
            if k == 1 {
                context.setBlendMode(.multiply)
                context.setAlpha(0.5)
            }
            context.draw(tile, in: CGRect(x: x0, y: y0, width: period, height: period), byTiling: true)
        }
        return context.makeImage()
    }

    // MARK: - The noise texture

    /// One seeded, tileable fBm texture (4 octaves, 256×256, gently warped), made once; stored as 0.45 +
    /// 0.55 × noise, so the darkest lane keeps 45% of a cloud.
    static let tile = NoiseTile.make(size: 256, seed: 0x4E45_4255_4C41)

    struct NoiseTile: @unchecked Sendable {
        let image: CGImage?

        static func make(size: Int, seed: UInt64) -> NoiseTile {
            var values = [Double](repeating: 0, count: size * size)
            var low = Double.infinity, high = -Double.infinity
            for j in 0..<size {
                for i in 0..<size {
                    let u = Double(i) / Double(size), v = Double(j) / Double(size)
                    // A gentle warp turns round blobs into wisps; it uses the same periodic noise, so the
                    // texture still tiles.
                    let wx = fbm(u + 0.37, v + 0.11, seed: seed &+ 1, base: 2) - 0.5
                    let wy = fbm(u + 0.73, v + 0.59, seed: seed &+ 2, base: 2) - 0.5
                    let n = fbm(u + 0.1 * wx, v + 0.1 * wy, seed: seed, base: 3)
                    values[j * size + i] = n
                    low = min(low, n)
                    high = max(high, n)
                }
            }
            var bytes = [UInt8](repeating: 0, count: size * size)
            let span = max(high - low, 1e-9)
            for k in values.indices {
                // Stretched to the full range and eased, so lanes and wisps both read.
                var n = (values[k] - low) / span
                n = n * n * (3 - 2 * n)
                bytes[k] = UInt8(max(0, min(255, (0.45 + 0.55 * n) * 255)))
            }
            let data = Data(bytes)
            guard let provider = CGDataProvider(data: data as CFData) else { return NoiseTile(image: nil) }
            let image = CGImage(
                width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: size,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
            )
            return NoiseTile(image: image)
        }

        /// Four octaves of periodic value noise over the unit square, `base` cells across at the first.
        private static func fbm(_ u: Double, _ v: Double, seed: UInt64, base: Int) -> Double {
            var total = 0.0, amplitude = 0.5, weight = 0.0
            var cells = base
            for octave in 0..<4 {
                total += amplitude * valueNoise(u, v, cells: cells, seed: seed &+ UInt64(octave) &* 0x9E37)
                weight += amplitude
                amplitude *= 0.5
                cells *= 2
            }
            return total / weight
        }

        /// Value noise on a `cells`-wide lattice that wraps, so the unit square tiles.
        private static func valueNoise(_ u: Double, _ v: Double, cells: Int, seed: UInt64) -> Double {
            let x = (u - (u).rounded(.down)) * Double(cells)
            let y = (v - (v).rounded(.down)) * Double(cells)
            let i0 = Int(x.rounded(.down)), j0 = Int(y.rounded(.down))
            let fx = x - Double(i0), fy = y - Double(j0)
            let sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy)
            func lattice(_ i: Int, _ j: Int) -> Double {
                let a = UInt64((i % cells + cells) % cells), b = UInt64((j % cells + cells) % cells)
                var h = seed &+ a &* 0x9E37_79B9_7F4A_7C15 &+ b &* 0xBF58_476D_1CE4_E5B9
                h = (h ^ (h >> 31)) &* 0x94D0_49BB_1331_11EB
                h ^= h >> 29
                return Double(h >> 11) / Double(UInt64(1) << 53)
            }
            let a = lattice(i0, j0), b = lattice(i0 + 1, j0), c = lattice(i0, j0 + 1), d = lattice(i0 + 1, j0 + 1)
            return (a * (1 - sx) + b * sx) * (1 - sy) + (c * (1 - sx) + d * sx) * sy
        }
    }
}
