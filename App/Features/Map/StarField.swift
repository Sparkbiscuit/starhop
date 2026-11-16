import SwiftUI

/// The night sky behind the map (docs/design/m0-screens.md, Layers): one star per 4,000pt², radius 0.5 to
/// 1.2, white at 10 to 35%, from a seed. Static: no twinkle, no drift. The stars are fixed in the sky the
/// focus moves through (`world`), so they scroll with the map and a hop travels across them.
///
/// Animatable, so during a hop or a zoom the stars move in step with the cards and the camera.
struct StarField: View, Animatable {
    let seed: UInt64
    /// The scroll content's size.
    let size: CGSize
    /// Where the layout's origin sits in the content.
    var origin: CGPoint
    /// Where the focus sits in the sky, in zoom-1 points.
    var world: CGPoint
    var zoom: CGFloat

    nonisolated var animatableData: AnimatablePair<
        AnimatablePair<CGFloat, CGFloat>, AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat>
    > {
        get { AnimatablePair(AnimatablePair(origin.x, origin.y), AnimatablePair(AnimatablePair(world.x, world.y), zoom)) }
        set {
            origin = CGPoint(x: newValue.first.first, y: newValue.first.second)
            world = CGPoint(x: newValue.second.first.first, y: newValue.second.first.second)
            zoom = newValue.second.second
        }
    }

    /// One star per cell: √4000 points a side.
    private static let cell: Double = 4000.0.squareRoot()
    /// Stars are grouped into this many opacities, each group filled as one path.
    private static let buckets = 6

    var body: some View {
        Canvas(opaque: false, rendersAsynchronously: false) { context, canvasSize in
            let z = max(Double(zoom), 0.05)
            let cell = Self.cell
            // The sky in view, in zoom-1 sky coordinates.
            let x0 = (0 - origin.x) / z + world.x, x1 = (canvasSize.width - origin.x) / z + world.x
            let y0 = (0 - origin.y) / z + world.y, y1 = (canvasSize.height - origin.y) / z + world.y
            let i0 = Int((x0 / cell).rounded(.down)), i1 = Int((x1 / cell).rounded(.down))
            let j0 = Int((y0 / cell).rounded(.down)), j1 = Int((y1 / cell).rounded(.down))
            guard i1 >= i0, j1 >= j0, (i1 - i0 + 1) * (j1 - j0 + 1) < 40_000 else { return }
            var paths = Array(repeating: Path(), count: Self.buckets)
            for i in i0...i1 {
                for j in j0...j1 {
                    var rng = Self.hash(seed, i, j)
                    let sx = (Double(i) + Self.unit(&rng)) * cell
                    let sy = (Double(j) + Self.unit(&rng)) * cell
                    let radius = (0.5 + 0.7 * Self.unit(&rng)) * z
                    let bucket = min(Self.buckets - 1, Int(Self.unit(&rng) * Double(Self.buckets)))
                    let cx = (sx - world.x) * z + origin.x, cy = (sy - world.y) * z + origin.y
                    paths[bucket].addEllipse(in: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2))
                }
            }
            for (index, path) in paths.enumerated() {
                // 10% to 35% white.
                let alpha = 0.10 + 0.25 * (Double(index) + 0.5) / Double(Self.buckets)
                context.fill(path, with: .color(.white.opacity(alpha)))
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A per-cell generator state from the seed and the cell.
    private static func hash(_ seed: UInt64, _ i: Int, _ j: Int) -> UInt64 {
        var h = seed &+ 0x9E37_79B9_7F4A_7C15
        h ^= UInt64(bitPattern: Int64(i)) &* 0xBF58_476D_1CE4_E5B9
        h = (h ^ (h >> 31)) &* 0x94D0_49BB_1331_11EB
        h ^= UInt64(bitPattern: Int64(j)) &* 0xD6E8_FEB8_6659_FD93
        h = (h ^ (h >> 29)) &* 0xBF58_476D_1CE4_E5B9
        return h ^ (h >> 32)
    }

    /// The next number in 0..<1 (SplitMix64).
    private static func unit(_ state: inout UInt64) -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(UInt64(1) << 53)
    }
}
