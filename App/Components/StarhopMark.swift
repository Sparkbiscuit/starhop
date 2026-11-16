import SwiftUI

/// The brand mark: three gold stars climbing left to right, joined by an arcing hop line, as the app icon
/// draws them (Tools/icon/make-icon.py, same geometry). Animated, the hop line draws on once from the first
/// star and the next two stars arrive as it reaches them; with Reduce Motion it's simply there. Decorative,
/// so VoiceOver skips it.
struct StarhopMark: View {
    var animated: Bool
    var size: CGFloat = 132

    init(animated: Bool, size: CGFloat = 132) {
        self.animated = animated
        self.size = size
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    @State private var arrived = 1

    var body: some View {
        let still = !animated || reduceMotion
        ZStack {
            HopLine()
                .trim(from: 0, to: still ? 1 : drawn)
                .stroke(
                    LinearGradient(colors: [Color.starGold.opacity(0.5), Color.starGold], startPoint: .bottomLeading, endPoint: .topTrailing),
                    style: StrokeStyle(lineWidth: max(1.5, size * 0.024), lineCap: .round)
                )
            ForEach(0..<3, id: \.self) { index in
                Sparkle(index: index)
                    .fill(RadialGradient(
                        colors: [Color(red: 1, green: 0.945, blue: 0.788), .starGold, Color(red: 0.898, green: 0.604, blue: 0.11)],
                        center: .center, startRadius: 0, endRadius: size * 0.16
                    ))
                    .opacity(still || index < arrived ? 1 : 0)
                    .scaleEffect(still || index < arrived ? 1 : 0.6, anchor: Sparkle.anchor(index))
            }
        }
        .frame(width: size, height: size * MarkGeometry.frame.height / MarkGeometry.frame.width)
        .accessibilityHidden(true)
        .task {
            guard !still, drawn == 0 else { return }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeInOut(duration: 1.1)) { drawn = 1 }
            try? await Task.sleep(for: .milliseconds(480))
            withAnimation(.spring(duration: 0.4, bounce: 0.3)) { arrived = 2 }
            try? await Task.sleep(for: .milliseconds(560))
            withAnimation(.spring(duration: 0.45, bounce: 0.3)) { arrived = 3 }
        }
    }
}

/// The icon's geometry, in its 1024-point space.
private enum MarkGeometry {
    /// The three stars: centre and outer radius.
    static let stars: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [
        (250, 716, 84), (488, 534, 104), (752, 350, 146),
    ]
    /// The part of that space the mark shows: the stars with a little room.
    static let frame = CGRect(x: 150, y: 190, width: 760, height: 640)
}

/// Maps the icon's 1024-point space into a rect.
private func place(_ point: CGPoint, in rect: CGRect) -> CGPoint {
    let frame = MarkGeometry.frame
    return CGPoint(
        x: rect.minX + (point.x - frame.minX) / frame.width * rect.width,
        y: rect.minY + (point.y - frame.minY) / frame.height * rect.height
    )
}

/// The two hop arcs, each a quadratic bowing up and to the left (the icon's `hop_arc`).
private struct HopLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let stars = MarkGeometry.stars
        for (a, b) in zip(stars, stars.dropFirst()) {
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            let dx = b.x - a.x, dy = b.y - a.y
            let length = (dx * dx + dy * dy).squareRoot()
            var normal = CGPoint(x: dy / length, y: -dx / length)
            if normal.y > 0 { normal = CGPoint(x: -normal.x, y: -normal.y) }
            let control = CGPoint(x: mid.x + normal.x * length * 0.42, y: mid.y + normal.y * length * 0.42)
            if a.x == stars[0].x { path.move(to: place(CGPoint(x: a.x, y: a.y), in: rect)) }
            path.addQuadCurve(to: place(CGPoint(x: b.x, y: b.y), in: rect), control: place(control, in: rect))
        }
        return path
    }
}

/// A four-pointed star with concave sides (the icon's `sparkle_path`).
private struct Sparkle: Shape {
    let index: Int

    static func anchor(_ index: Int) -> UnitPoint {
        let star = MarkGeometry.stars[index], frame = MarkGeometry.frame
        return UnitPoint(x: (star.x - frame.minX) / frame.width, y: (star.y - frame.minY) / frame.height)
    }

    func path(in rect: CGRect) -> Path {
        let star = MarkGeometry.stars[index]
        let r = star.r, k = star.r * 0.2
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { place(CGPoint(x: star.x + x, y: star.y + y), in: rect) }
        var path = Path()
        path.move(to: p(0, -r))
        path.addQuadCurve(to: p(r, 0), control: p(k, -k))
        path.addQuadCurve(to: p(0, r), control: p(k, k))
        path.addQuadCurve(to: p(-r, 0), control: p(-k, k))
        path.addQuadCurve(to: p(0, -r), control: p(-k, -k))
        path.closeSubpath()
        return path
    }
}

#if DEBUG
#Preview("Dark") {
    VStack(spacing: 24) {
        StarhopMark(animated: true)
        StarhopMark(animated: false, size: 64)
    }
    .padding(24)
    .background(Color.nightNavy)
    .preferredColorScheme(.dark)
}

#Preview("Light") {
    StarhopMark(animated: false)
        .padding(24)
        .background(Color.nightNavy)
        .preferredColorScheme(.light)
}
#endif
