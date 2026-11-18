import StarhopCore
import SwiftUI

/// The night so far as stars on one line (docs/design/booth.md, Carrying the sky): each played song a 6pt
/// star in its key colour, joined by the Star Map's hop lines (weight by rating, dashed where the pair was
/// untried), Now 10pt with the selection ring, and a request arrived at marked with the route glyph above
/// its star. It's drawn at rest: nothing moves unless a song is mixed in.
struct BoothConstellation: View, Animatable {
    struct Star: Hashable {
        let songID: String
        let key: MusicalKey?
        let wasRequest: Bool
    }

    struct Line: Hashable {
        let rating: Int
        let untried: Bool
    }

    let stars: [Star]
    /// One per gap between stars.
    let lines: [Line]
    /// The distance between stars.
    var spacing: CGFloat = 28
    var starSize: CGFloat = 6
    var nowSize: CGFloat = 10
    var height: CGFloat = 44
    /// How far the newest hop line has drawn, 0 to 1: a new star draws its line in over 0.3s.
    var reveal: Double = 1

    nonisolated var animatableData: Double {
        get { reveal }
        set { reveal = newValue }
    }

    /// The night's stars and lines, from the night and the library.
    static func make(night: BoothNight?, library: LibraryModel) -> (stars: [Star], lines: [Line]) {
        guard let night else { return ([], []) }
        let stars = night.played.map { played in
            Star(songID: played.songID, key: library.song(played.songID)?.effectiveKey, wasRequest: played.wasRequest)
        }
        let lines = night.hops(in: library.graph).map { hop in
            Line(rating: hop.edge?.transition.rating.value ?? 0, untried: hop.isUntried)
        }
        return (stars, lines)
    }

    var width: CGFloat {
        CGFloat(max(stars.count - 1, 0)) * spacing + nowSize + 16
    }

    var body: some View {
        Canvas { context, size in
            let y = size.height / 2 + (stars.contains(where: \.wasRequest) ? 4 : 0)
            let x0 = 8 + nowSize / 2
            func point(_ i: Int) -> CGPoint { CGPoint(x: x0 + CGFloat(i) * spacing, y: y) }
            func color(_ star: Star) -> Color { star.key.map { KeyPalette.color($0, scheme: .dark) } ?? .ink3 }

            for (i, line) in lines.enumerated() where i + 1 < stars.count {
                let a = point(i), b = point(i + 1)
                var path = Path()
                path.move(to: CGPoint(x: a.x + starSize / 2 + 2, y: a.y))
                path.addLine(to: CGPoint(x: b.x - starSize / 2 - 2, y: b.y))
                let shading = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [color(stars[i]).opacity(0.7), color(stars[i + 1]).opacity(0.7)]),
                    startPoint: a, endPoint: b
                )
                let width = 1 + 0.3 * CGFloat(line.rating)
                let style = line.untried
                    ? StrokeStyle(lineWidth: max(width, 1.2), lineCap: .butt, dash: [4, 4])
                    : StrokeStyle(lineWidth: width, lineCap: .round)
                let isNewest = i == lines.count - 1
                context.stroke(isNewest ? path.trimmedPath(from: 0, to: reveal) : path, with: shading, style: style)
            }
            for (i, star) in stars.enumerated() {
                let p = point(i)
                let isNow = i == stars.count - 1
                let d = isNow ? nowSize : starSize
                context.fill(Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)), with: .color(color(star)))
                if isNow {
                    let ring = d + 7
                    context.stroke(
                        Path(ellipseIn: CGRect(x: p.x - ring / 2, y: p.y - ring / 2, width: ring, height: ring)),
                        with: .color(.boothInk.opacity(0.8)), lineWidth: 1.25
                    )
                }
                if star.wasRequest, let mark = context.resolveSymbol(id: "mark-\(i)") {
                    context.draw(mark, at: CGPoint(x: p.x, y: p.y - 13))
                }
            }
        } symbols: {
            // One symbol per arrived request, each with its own ID across the whole block (docs/lessons.md:
            // two loops sharing plain Int IDs trapped the Star Map).
            ForEach(Array(stars.enumerated()).filter { $0.element.wasRequest }, id: \.offset) { item in
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.boothInk2)
                    .tag("mark-\(item.offset)")
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}
