import SwiftUI

/// A rating as one star (docs/design/rating-mark.md). Its points light clockwise from the top, with
/// seams that let the ground show through. The list size follows body text, and unlit points become
/// outlines when Increase Contrast or Differentiate Without Color is on.
struct RatingStarMark: View {
    static let listWidth: CGFloat = 14

    enum Reveal {
        case radial
        case fade
    }

    private let rating: Int
    private let width: CGFloat?
    private let reveal: Reveal

    @ScaledMetric(relativeTo: .body) private var scaledListWidth = RatingStarMark.listWidth
    @Environment(\.backgroundProminence) private var prominence
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    init(_ rating: Int, width: CGFloat? = nil, reveal: Reveal = .radial) {
        self.rating = min(max(rating, 0), 5)
        self.width = width
        self.reveal = reveal
    }

    var body: some View {
        let width = width ?? scaledListWidth
        RatingStarDrawing(
            rating: rating, selected: prominence == .increased,
            outlined: contrast == .increased || differentiateWithoutColor, reveal: reveal
        )
        .frame(width: width, height: width)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rating > 0 ? Text(.ratingSpoken(rating)) : Text(.transitionRatingNone))
    }
}

/// The rounded polygon and the rays that divide its points, shared by the artwork and the tap target.
struct RatingStarGeometry {
    static let sector = 2 * CGFloat.pi / 5

    let center: CGPoint
    let radius: CGFloat

    init(size: CGSize) {
        radius = Self.outerRadius(width: size.width)
        center = CGPoint(x: size.width / 2, y: size.height / 2 + Self.centerOffset(width: size.width))
    }

    static func centerOffset(width: CGFloat) -> CGFloat {
        let radius = outerRadius(width: width)
        return (radius - radius * 0.809) / 2
    }

    private static func outerRadius(width: CGFloat) -> CGFloat {
        width / 2 / 0.951
    }

    private func ray(_ angle: CGFloat, _ distance: CGFloat) -> CGPoint {
        CGPoint(x: center.x + distance * cos(angle), y: center.y + distance * sin(angle))
    }

    private func seamAngle(_ point: Int) -> CGFloat {
        -.pi / 2 + (CGFloat(point) - 0.5) * Self.sector
    }

    var outline: CGPath {
        let join = radius * 0.2
        let outer = radius - join / 2
        let inner = outer * 0.5
        let polygon = CGMutablePath()
        for vertex in 0..<10 {
            let point = ray(-.pi / 2 + CGFloat(vertex) * .pi / 5, vertex.isMultiple(of: 2) ? outer : inner)
            if vertex == 0 { polygon.move(to: point) } else { polygon.addLine(to: point) }
        }
        polygon.closeSubpath()
        return polygon.union(polygon.copy(strokingWithWidth: join, lineCap: .round, lineJoin: .round, miterLimit: 10))
    }

    func wedge(_ point: Int) -> CGPath {
        let start = seamAngle(point)
        let end = start + Self.sector
        let wedge = CGMutablePath()
        wedge.move(to: center)
        wedge.addLine(to: ray(start, 2 * radius))
        wedge.addLine(to: ray((start + end) / 2, 2 * radius))
        wedge.addLine(to: ray(end, 2 * radius))
        wedge.closeSubpath()
        return wedge
    }

    var seams: Path {
        Path { path in
            for point in 0..<5 {
                path.move(to: center)
                path.addLine(to: ray(seamAngle(point), 2 * radius))
            }
        }
    }
}

private struct RatingStarDrawing: View, Animatable {
    var animatableData: AnimatableValues<CGFloat, CGFloat, CGFloat, CGFloat, CGFloat>
    private let selected: Bool
    private let outlined: Bool
    private let reveal: RatingStarMark.Reveal

    init(rating: Int, selected: Bool, outlined: Bool, reveal: RatingStarMark.Reveal) {
        animatableData = AnimatableValues(
            rating >= 1 ? 1 : 0, rating >= 2 ? 1 : 0, rating >= 3 ? 1 : 0,
            rating >= 4 ? 1 : 0, rating >= 5 ? 1 : 0
        )
        self.selected = selected
        self.outlined = outlined
        self.reveal = reveal
    }

    var body: some View {
        let lit: Color = selected ? .white : .starGold
        let dim: Color = selected ? .white.opacity(0.35) : .ink3.opacity(0.38)
        let edge: Color = selected ? dim : .ink3
        let (top, upperRight, lowerRight, lowerLeft, upperLeft) = animatableData.value
        let brightness = [top, upperRight, lowerRight, lowerLeft, upperLeft]
        let outlined = outlined
        let reveal = reveal
        return Canvas { context, size in
            let geometry = RatingStarGeometry(size: size)
            let star = geometry.outline
            let seam = max(0.75, size.width * 0.035)
            let stroke = 2 * max(0.9, size.width * 0.045) + seam
            context.drawLayer { layer in
                layer.clip(to: Path(star))
                for (point, progress) in brightness.enumerated() {
                    let wedge = geometry.wedge(point)
                    let path = Path(wedge)
                    if progress < 1 {
                        if outlined {
                            // The extra half seam on each side is cut away with the rest of the seam.
                            let region = Path(star.intersection(wedge))
                            var inside = layer
                            inside.clip(to: region)
                            inside.stroke(region, with: .color(edge), lineWidth: stroke)
                        } else {
                            layer.fill(path, with: .color(dim))
                        }
                    }
                    if progress >= 1 {
                        layer.fill(path, with: .color(lit))
                    } else if progress > 0 {
                        switch reveal {
                        case .fade:
                            layer.fill(path, with: .color(lit.opacity(Double(progress))))
                        case .radial:
                            let radius = progress * geometry.radius * 1.05
                            let disk = CGRect(origin: geometry.center, size: .zero).insetBy(dx: -radius, dy: -radius)
                            var inside = layer
                            inside.clip(to: path)
                            inside.fill(Path(ellipseIn: disk), with: .color(lit))
                        }
                    }
                }
                layer.blendMode = .destinationOut
                layer.stroke(geometry.seams, with: .color(.white), lineWidth: seam)
            }
        }
    }
}
