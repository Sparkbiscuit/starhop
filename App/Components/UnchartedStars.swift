import SwiftUI

/// The mark of a list with nothing in it yet (docs/design/desk/2026-11-28-app-audit.md, F): three hollow stars
/// in `ink3` joined by a dotted line, 64pt wide, rising left to right as a hop does, the small star first.
/// Hollow is the map's own mark for a star not reached yet (a route's visitor); dotted is a line not drawn
/// yet. Over the empty Sets and Ideas, where the unlit hop was. It grows with the title under it, up to twice
/// its size, so at AX5 it stays the title's ornament rather than a speck over it (the gate on group F). On the
/// phone, at most one and a half: `ContentUnavailableView` drops an icon that doesn't fit, and at AX5 empty
/// Sets had no room for twice (the mark went altogether). Decorative, so VoiceOver skips it.
struct UnchartedStars: View {
    static let width: CGFloat = 64
    static let height: CGFloat = 32
    /// The most it grows with Dynamic Type, and on a compact width (the phone).
    static let largestScale: CGFloat = 2
    static let largestCompactScale: CGFloat = 1.5

    @ScaledMetric(relativeTo: .title) private var textScale: CGFloat = 1
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    private var largest: CGFloat {
        #if os(iOS)
        sizeClass == .compact ? Self.largestCompactScale : Self.largestScale
        #else
        Self.largestScale
        #endif
    }

    /// Centre and radius of each star in the 64 by 32 box, low left to high right.
    private static let stars: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [(6, 25, 3.5), (31, 16, 4.5), (57.5, 7, 5.5)]
    /// Each link's bend: the control point of the quadratic from one star to the next, bowing up as the
    /// mark's hop does.
    private static let controls: [CGPoint] = [CGPoint(x: 15, y: 16), CGPoint(x: 41, y: 8)]

    var body: some View {
        let scale = min(max(textScale, 1), largest)
        Canvas { context, _ in
            // The whole mark scales as one, its lines and dots with it.
            context.scaleBy(x: scale, y: scale)
            let line = StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0.01, 4])
            for k in Self.controls.indices {
                let a = Self.stars[k], b = Self.stars[k + 1], c = Self.controls[k]
                var path = Path()
                // Off each rim by 3pt along the bend, as the map's lines leave their stars.
                path.move(to: Self.toward(c, from: CGPoint(x: a.x, y: a.y), by: a.r + 3))
                path.addQuadCurve(to: Self.toward(c, from: CGPoint(x: b.x, y: b.y), by: b.r + 3), control: c)
                context.stroke(path, with: .color(.ink3), style: line)
            }
            for star in Self.stars {
                let rect = CGRect(x: star.x - star.r, y: star.y - star.r, width: star.r * 2, height: star.r * 2)
                context.stroke(Path(ellipseIn: rect), with: .color(.ink3), lineWidth: 1.5)
            }
        }
        .frame(width: Self.width * scale, height: Self.height * scale)
        .accessibilityHidden(true)
    }

    private static func toward(_ p: CGPoint, from q: CGPoint, by d: CGFloat) -> CGPoint {
        let vx = p.x - q.x, vy = p.y - q.y
        let l = max(hypot(vx, vy), 0.001)
        return CGPoint(x: q.x + vx / l * d, y: q.y + vy / l * d)
    }
}

/// An action as a gold word (art-bar rule 16: no filled pill as the default button): its glyph and words in
/// `goldText`, semibold, with no capsule, fill or border, in a 44pt target. Wraps at the largest text sizes
/// rather than truncating.
struct GoldWordButton: View {
    let title: LocalizedStringResource
    var systemImage: String?
    let action: () -> Void

    init(_ title: LocalizedStringResource, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Group {
                if let systemImage {
                    Label {
                        Text(title)
                    } icon: {
                        Image(systemName: systemImage)
                    }
                } else {
                    Text(title)
                }
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(Color.goldText)
            .multilineTextAlignment(.center)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
    }
}

#if DEBUG
#Preview("Uncharted stars") {
    VStack(spacing: 24) {
        UnchartedStars()
        GoldWordButton(.commandNewSet, systemImage: "plus") {}
    }
    .padding(40)
    .background(Color.nightNavy)
    .preferredColorScheme(.dark)
}
#endif
