import SwiftUI

/// What the window shows while a file is dragged over it (docs/design/m0-screens.md, Import): a scrim and
/// a rounded rect (radius 24, inset 16) with a 2pt dashed gold stroke [8, 6], and the arrow over "Drop to
/// import". On iPad and the Mac it sits over the detail column, below the toolbar and beside the sidebar.
/// It never takes a touch.
///
/// The scrim is 40% rather than the spec's 30%, since the arrow and words sit straight on the content
/// now (no tile), often over the focus card's art. The dashes are stretched a hair so a whole number of
/// them goes round, with no short dash where the line meets itself.
struct DropOverlay: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()
            DashedFrame()
                .padding(16)
            VStack(spacing: 12) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(Color.goldText)
                Text(.dropTitle)
                    .font(.headline)
                    .foregroundStyle(.primary)
            }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.6 : 0), radius: 10)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .transition(.opacity)
    }
}

/// The dashed gold frame, its dash stretched so the pattern divides the perimeter exactly.
private struct DashedFrame: View {
    private static let radius: CGFloat = 24
    private static let lineWidth: CGFloat = 2
    private static let dash: (on: CGFloat, off: CGFloat) = (8, 6)

    var body: some View {
        GeometryReader { proxy in
            let rect = CGRect(origin: .zero, size: proxy.size).insetBy(dx: Self.lineWidth / 2, dy: Self.lineWidth / 2)
            let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
            shape
                .strokeBorder(Color.starGold, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .butt, dash: pattern(shape.path(in: rect))))
        }
    }

    private func pattern(_ path: Path) -> [CGFloat] {
        let period = Self.dash.on + Self.dash.off
        let length = Self.length(of: path)
        guard length > period else { return [Self.dash.on, Self.dash.off] }
        let stretch = length / (length / period).rounded() / period
        return [Self.dash.on * stretch, Self.dash.off * stretch]
    }

    /// The path's length, with each curve measured along 24 chords.
    static func length(of path: Path) -> CGFloat {
        var total: CGFloat = 0
        var current = CGPoint.zero, start = CGPoint.zero
        func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(b.x - a.x, b.y - a.y) }
        func sampled(_ point: (CGFloat) -> CGPoint) -> CGFloat {
            var sum: CGFloat = 0, last = point(0)
            for i in 1...24 {
                let next = point(CGFloat(i) / 24)
                sum += distance(last, next)
                last = next
            }
            return sum
        }
        path.forEach { element in
            switch element {
            case let .move(to: p):
                current = p
                start = p
            case let .line(to: p):
                total += distance(current, p)
                current = p
            case let .quadCurve(to: p, control: c):
                let p0 = current
                total += sampled { t in
                    let u = 1 - t
                    return CGPoint(x: u * u * p0.x + 2 * u * t * c.x + t * t * p.x, y: u * u * p0.y + 2 * u * t * c.y + t * t * p.y)
                }
                current = p
            case let .curve(to: p, control1: c1, control2: c2):
                let p0 = current
                total += sampled { t in
                    let u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    return CGPoint(x: a * p0.x + b * c1.x + c * c2.x + d * p.x, y: a * p0.y + b * c1.y + c * c2.y + d * p.y)
                }
                current = p
            case .closeSubpath:
                total += distance(current, start)
                current = start
            }
        }
        return total
    }
}

#if DEBUG
#Preview("Dark") {
    ZStack {
        Color.nightNavy
        DropOverlay()
    }
    .frame(width: 600, height: 400)
    .preferredColorScheme(.dark)
}

#Preview("Light") {
    ZStack {
        Color.nightNavy
        DropOverlay()
    }
    .frame(width: 600, height: 400)
    .preferredColorScheme(.light)
}
#endif
