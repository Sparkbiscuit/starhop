import StarhopCore
import SwiftUI

/// One connector's curve (docs/design/m0-screens.md, Connectors): a cubic from the from-song's facing edge
/// to the to-song's, in the coordinates of the box the view is laid out in. Its points animate, so a line
/// follows its cards when they glide, and it's a Shape, so it can trace on with `trim`.
struct MapEdge: Shape {
    var start: CGPoint
    var control1: CGPoint
    var control2: CGPoint
    var end: CGPoint

    var animatableData: AnimatablePair<
        AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>,
        AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>
    > {
        get {
            AnimatablePair(
                AnimatablePair(AnimatablePair(start.x, start.y), AnimatablePair(control1.x, control1.y)),
                AnimatablePair(AnimatablePair(control2.x, control2.y), AnimatablePair(end.x, end.y))
            )
        }
        set {
            start = CGPoint(x: newValue.first.first.first, y: newValue.first.first.second)
            control1 = CGPoint(x: newValue.first.second.first, y: newValue.first.second.second)
            control2 = CGPoint(x: newValue.second.first.first, y: newValue.second.first.second)
            end = CGPoint(x: newValue.second.second.first, y: newValue.second.second.second)
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: start)
        path.addCurve(to: end, control1: control1, control2: control2)
        return path
    }
}

/// The curve widened for the pointer: what hovering over a line hits.
private struct MapEdgeHitArea: Shape {
    var edge: MapEdge
    var width: CGFloat

    var animatableData: MapEdge.AnimatableData {
        get { edge.animatableData }
        set { edge.animatableData = newValue }
    }

    func path(in rect: CGRect) -> Path {
        edge.path(in: rect).strokedPath(StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

/// A connector as drawn: a gradient from the from-song's key colour to the to-song's at 90% (opaque, and
/// at least 2pt, with Increase Contrast), 1.5 + 0.6 × rating wide, dashed for an idea or a heard one,
/// dotted for a mashup, solid once tested or played, with a dot in the arriving song's key colour at its
/// end. Hovering thickens it by 1pt. It traces outward from the focus.
struct MapEdgeView: View {
    let edge: MapLayout.Edge
    let axis: MapAxis
    /// Where the layout's origin sits in the content.
    let origin: CGPoint
    let zoom: CGFloat
    let fromKey: MusicalKey?
    let toKey: MusicalKey?
    let isDrawn: Bool
    let isHovered: Bool
    let onHover: (Bool) -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    private var highContrast: Bool { contrast == .increased }

    /// The box the curve lives in, in content coordinates: from the start to the end, padded for the line
    /// and the dot.
    private var box: CGRect {
        let a = CGPoint(x: edge.start.x + origin.x, y: edge.start.y + origin.y)
        let b = CGPoint(x: edge.end.x + origin.x, y: edge.end.y + origin.y)
        let pad = 8 * zoom
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            .insetBy(dx: -pad, dy: -pad)
    }

    private func local(_ point: MapPoint) -> CGPoint {
        CGPoint(x: point.x + origin.x - box.minX, y: point.y + origin.y - box.minY)
    }

    private var shape: MapEdge {
        MapEdge(start: local(edge.start), control1: local(edge.control1), control2: local(edge.control2), end: local(edge.end))
    }

    private var lineWidth: CGFloat {
        let rating = CGFloat(edge.transition.rating.value)
        let base: CGFloat = highContrast ? 2 : 1.5
        return (base + 0.6 * rating + (isHovered ? 1 : 0)) * zoom
    }

    private var dash: [CGFloat] {
        if edge.transition.kind == .mashup { return [0.01, 6 * zoom] }
        switch edge.transition.status {
        case .idea, .heard: return [6 * zoom, 6 * zoom]
        case .tested, .played: return []
        }
    }

    private func color(_ key: MusicalKey?) -> Color {
        let opacity = highContrast ? 1 : 0.9
        guard let key else { return Color.ink2.opacity(opacity) }
        return KeyPalette.base(key).opacity(opacity)
    }

    /// Lines draw outward from the focus: an after line from its start, a before line from its end.
    private var trim: (from: CGFloat, to: CGFloat) {
        let progress: CGFloat = isDrawn ? 1 : 0
        return edge.side == .before ? (1 - progress, 1) : (0, progress)
    }

    var body: some View {
        let box = box
        let shape = shape
        let gradient = LinearGradient(
            colors: [color(fromKey), color(toKey)],
            startPoint: axis == .horizontal ? .leading : .top,
            endPoint: axis == .horizontal ? .trailing : .bottom
        )
        ZStack(alignment: .topLeading) {
            shape
                .trim(from: trim.from, to: trim.to)
                .stroke(gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round, dash: dash))
            Circle()
                .fill(toKey.map(KeyPalette.base) ?? Color.ink2)
                .frame(width: 6 * zoom, height: 6 * zoom)
                .position(shape.end)
                .opacity(isDrawn ? 1 : 0)
        }
        .frame(width: box.width, height: box.height, alignment: .topLeading)
        .contentShape(MapEdgeHitArea(edge: shape, width: max(14, lineWidth + 10)))
        .onHover(perform: onHover)
        .position(x: box.midX, y: box.midY)
        .accessibilityHidden(true)
    }
}

/// The glass pill a hovered line shows at its middle: flames and the key and tempo chips.
struct MapEdgePill: View {
    let transition: StarhopCore.Transition
    let from: Song
    let to: Song

    var body: some View {
        HStack(spacing: 6) {
            if transition.kind == .mashup {
                Image(systemName: "arrow.triangle.merge")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ink2)
            } else if transition.status == .idea {
                Image(systemName: "lightbulb")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ink2)
            } else if transition.status == .heard {
                Image(systemName: "ear")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.ink2)
            }
            RelationChips(from: from, to: to, proven: MapText.isProven(transition))
            Flames(transition.rating.value)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .glassEffect(.regular, in: .capsule)
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
