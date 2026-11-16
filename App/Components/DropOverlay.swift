import SwiftUI

/// What the window shows while a file is dragged over it (docs/design/m0-screens.md, Import): a scrim over
/// the whole window, and over where the file lands a rounded rect (radius 24, inset 16) with a 2pt dashed
/// gold stroke [8, 6], with the gold arrow over "Drop to import" in the middle. It never takes a touch.
///
/// Departures from the spec, Nick's call: the scrim is the night at 70% in both appearances (the spec's
/// 30% black barely showed on the night map), and the arrow and words sit on a small panel of their own,
/// since the middle of the map is always the focus card and its lines. The scrim covers the bars and, on
/// iPad and the Mac, the sidebar too; the dashed rect marks the content, below the toolbar (on the Library,
/// its top edge lies along the column header's rule) and, on iPhone, above the tab bar. The dashes are stretched a hair so a whole
/// number of them goes round, with no short dash where the line meets itself.
struct DropOverlay: View {
    /// Where the dashed rect goes, in global coordinates: the tab's content between its bars on iPhone,
    /// the detail column on iPad and the Mac. Nil (before anything's measured, or in a preview) puts it
    /// round the window inside its safe area.
    var target: CGRect?

    /// The night, whatever the appearance, at this opacity.
    private static let scrim = 0.7
    /// How far the dashed rect sits inside its target.
    static let inset: CGFloat = 16
    /// The dashed stroke's width.
    static let lineWidth: CGFloat = 2

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            ZStack {
                Color.nightNavy.opacity(Self.scrim)
                    .ignoresSafeArea()
                if let target, target.width > 2 * Self.inset, target.height > 2 * Self.inset {
                    let rect = target.offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: Self.inset, dy: Self.inset)
                    DropTarget()
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                } else {
                    DropTarget()
                        .padding(Self.inset)
                }
            }
        }
        // The scrim is the night, so everything on it is drawn for the night: white words, the gold arrow.
        .environment(\.colorScheme, .dark)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .transition(.opacity)
    }

    /// How tall the detail column's header is (the Library's column header), so the dashed rect's top edge
    /// lies along its rule rather than striking through the column names or the first row.
    struct TopInsetKey: PreferenceKey {
        static let defaultValue: CGFloat = 0

        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
            value = max(value, nextValue())
        }
    }
}

/// The dashed rect, with the arrow and "Drop to import" on their panel in the middle.
private struct DropTarget: View {
    var body: some View {
        ZStack {
            DashedFrame()
            DropPanel()
        }
    }
}

/// A small, quiet panel for the arrow and the words: `surface1` with a hairline, so they read the same on
/// whatever is under the middle of the window (a card's art, a line, a row of the table).
private struct DropPanel: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "square.and.arrow.down")
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(Color.starGold)
            Text(.dropTitle)
                .font(.headline)
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 28)
        .padding(.top, 20)
        .padding(.bottom, 18)
        .background(Color.surface1, in: .rect(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.hairline, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
    }
}

/// The dashed gold frame, its dash stretched so the pattern divides the perimeter exactly.
private struct DashedFrame: View {
    private static let radius: CGFloat = 24
    private static let lineWidth = DropOverlay.lineWidth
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
