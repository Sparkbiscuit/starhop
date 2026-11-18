import SwiftUI

/// The brand mark, the icon's heart: the hop (desk 2026-11-17-whole-app, item 1). Three eight-point gold
/// stars on a rising painted line, from `Tools/icon/hop.svg` (drawn by `Tools/icon/hop.py` from the icon's
/// own geometry, in a 240 by 240 box). Each star has four long arms, four diagonals at 0.71 and waists at
/// 0.44 of its radius; a `nightNavy` keyline separates each from the line, as lead does in the icon.
///
/// No bloom, no glow, no twinkle. Animated, the line draws on over 0.6s and the stars land in order, 80ms
/// apart; then nothing moves. With Reduce Motion it's simply there. Decorative, so VoiceOver skips it.
///
/// `lit: false` is the unlit hop for empty places: a 1.5pt `ink3` outline with no fill, "nothing charted
/// here yet" (item 9).
struct StarhopMark: View {
    var animated: Bool
    var size: CGFloat
    var lit: Bool

    init(animated: Bool, size: CGFloat = 132, lit: Bool = true) {
        self.animated = animated
        self.size = size
        self.lit = lit
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    @State private var landed = 0

    private var scale: CGFloat { size / HopGeometry.box }

    var body: some View {
        let still = !animated || reduceMotion
        ZStack {
            if lit {
                litMark(still: still)
            } else {
                unlitMark
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .task {
            guard lit, !still, drawn == 0 else { return }
            try? await Task.sleep(for: .milliseconds(200))
            withAnimation(.easeInOut(duration: 0.6)) { drawn = 1 }
            // Each star lands as the line reaches it: the first at once, then 80ms apart after the line.
            for index in 1...3 {
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) { landed = index }
                try? await Task.sleep(for: .milliseconds(index == 1 ? 520 : 80))
            }
        }
    }

    @ViewBuilder
    private func litMark(still: Bool) -> some View {
        HopMarkLine()
            .trim(from: 0, to: still ? 1 : drawn)
            .stroke(
                LinearGradient(
                    colors: [Color(red: 0xC9 / 255, green: 0x8A / 255, blue: 0x1E / 255), .starGold],
                    startPoint: .bottomLeading, endPoint: .topTrailing
                ),
                style: StrokeStyle(lineWidth: 9 * scale, lineCap: .round)
            )
        ForEach(HopGeometry.stars.indices, id: \.self) { index in
            let isIn = still || index < landed
            ZStack {
                HopMarkStar(index: index)
                    .stroke(Color.nightNavy, style: StrokeStyle(lineWidth: 7 * scale, lineJoin: .round))
                HopMarkStar(index: index)
                    .fill(RadialGradient(
                        stops: [
                            .init(color: Color(red: 1, green: 0xF0 / 255, blue: 0xBE / 255), location: 0),
                            .init(color: Color(red: 0xF6 / 255, green: 0xBE / 255, blue: 0x45 / 255), location: 0.45),
                            .init(color: Color(red: 0xC4 / 255, green: 0x7A / 255, blue: 0x10 / 255), location: 1),
                        ],
                        center: HopGeometry.lightCentre(index),
                        startRadius: 0,
                        endRadius: HopGeometry.stars[index].r * 2 * 0.62 * scale
                    ))
            }
            .opacity(isIn ? 1 : 0)
            .scaleEffect(isIn ? 1 : 0.6, anchor: HopGeometry.anchor(index))
        }
    }

    private var unlitMark: some View {
        ZStack {
            HopMarkLine()
                .stroke(Color.ink3, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            ForEach(HopGeometry.stars.indices, id: \.self) { index in
                HopMarkStar(index: index)
                    .fill(Color.nightNavy)
                HopMarkStar(index: index)
                    .stroke(Color.ink3, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }
        }
    }
}

/// `Tools/icon/hop.svg`'s geometry, in its 240-point box.
enum HopGeometry {
    static let box: CGFloat = 240
    /// Centre and radius of each star, low left to high right.
    static let stars: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [(46, 196, 31.2), (108, 124, 37.7), (178, 60, 44.3)]

    /// Each star's gradient centre, lit from the upper left (the SVG's 0.42, 0.4 of the star's box).
    static func lightCentre(_ index: Int) -> UnitPoint {
        let star = stars[index]
        return UnitPoint(x: (star.x - star.r + 0.42 * 2 * star.r) / box, y: (star.y - star.r + 0.4 * 2 * star.r) / box)
    }

    /// Where a star grows from as it lands: its own centre.
    static func anchor(_ index: Int) -> UnitPoint {
        UnitPoint(x: stars[index].x / box, y: stars[index].y / box)
    }

    static func point(_ x: CGFloat, _ y: CGFloat, in rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + x / box * rect.width, y: rect.minY + y / box * rect.height)
    }
}

/// The painted line: two quadratics through the stars' centres (hop.svg's path).
struct HopMarkLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let p = { (x: CGFloat, y: CGFloat) in HopGeometry.point(x, y, in: rect) }
        path.move(to: p(46, 196))
        path.addQuadCurve(to: p(108, 124), control: p(56, 144))
        path.addQuadCurve(to: p(178, 60), control: p(130, 72))
        return path
    }
}

/// One eight-point star: sixteen vertices every 22.5°, long arms at 1.0, diagonals at 0.71, waists at 0.44.
struct HopMarkStar: Shape {
    let index: Int

    func path(in rect: CGRect) -> Path {
        let star = HopGeometry.stars[index]
        let ratios: [CGFloat] = [1, 0.44, 0.71, 0.44]
        var path = Path()
        for vertex in 0..<16 {
            let angle = CGFloat(vertex) * .pi / 8 - .pi / 2
            let radius = star.r * ratios[vertex % 4]
            let point = HopGeometry.point(star.x + cos(angle) * radius, star.y + sin(angle) * radius, in: rect)
            if vertex == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

#if DEBUG
#Preview("The hop") {
    VStack(spacing: 40) {
        StarhopMark(animated: true)
        StarhopMark(animated: false, size: 56, lit: false)
    }
    .padding(40)
    .background(Color.nightNavy)
}
#endif
