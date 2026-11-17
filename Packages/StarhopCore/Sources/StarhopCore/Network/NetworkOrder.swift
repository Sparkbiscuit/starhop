import Foundation

/// The order VoiceOver reads the Network's stars in, so the chart reads like a list (docs/design/m1-network.md,
/// Accessibility): groups biggest first (`TransitionGraph.components()`); within a group, breadth first from
/// its most-linked song, so chains are heard in order; unlinked songs last, by title.
public enum NetworkOrder {
    /// The layout's star IDs in reading order. `titles` are the display titles (the tie-break and the
    /// unlinked songs' order); `graph` is the library's transitions.
    public static func reading(_ layout: NetworkLayout, graph: TransitionGraph, titles: [String: String]) -> [String] {
        func title(_ id: String) -> String { titles[id] ?? id }
        func before(_ a: String, _ b: String) -> Bool {
            let ta = title(a), tb = title(b)
            let order = ta.localizedStandardCompare(tb)
            return order == .orderedSame ? a < b : order == .orderedAscending
        }
        var order: [String] = []
        var seen: Set<String> = []
        for group in graph.components() {
            let members = group.filter { layout.index(of: $0) != nil }
            guard !members.isEmpty else { continue }
            let links = Dictionary(uniqueKeysWithValues: members.map { ($0, layout.star($0)?.links ?? 0) })
            let start = members.min { a, b in
                links[a]! != links[b]! ? links[a]! > links[b]! : before(a, b)
            }!
            var queue = [start]
            var head = 0
            seen.insert(start)
            while head < queue.count {
                let id = queue[head]
                head += 1
                order.append(id)
                // Where it goes first, best first, then what leads into it.
                for edge in graph.outEdges(id) + graph.inEdges(id) {
                    let other = edge.from == id ? edge.to : edge.from
                    guard layout.index(of: other) != nil, seen.insert(other).inserted else { continue }
                    queue.append(other)
                }
            }
        }
        let rest = layout.stars.map(\.id).filter { !seen.contains($0) }.sorted(by: before)
        return order + rest
    }
}

/// Arrow keys on the Network (docs/design/m1-network.md, Keyboard): the ring moves to the nearest star in
/// that direction, within 45° of it.
public enum NetworkNavigation {
    public enum Direction: Sendable, Hashable, CaseIterable {
        case up, down, left, right
    }

    /// The nearest star to `id` within 45° of `direction` (y grows downwards, as on screen), or nil if
    /// there's none that way. Ties go to the lower ID.
    public static func nearest(from id: String, _ direction: Direction, in layout: NetworkLayout) -> String? {
        nearest(from: id, direction, among: layout.stars)
    }

    /// The same, among `stars`.
    public static func nearest(from id: String, _ direction: Direction, among stars: [NetworkLayout.Star]) -> String? {
        guard let from = stars.first(where: { $0.id == id }) else { return nil }
        var best: (id: String, distance: Double)?
        for star in stars where star.id != id {
            let dx = star.position.x - from.position.x, dy = star.position.y - from.position.y
            let (along, across): (Double, Double) = switch direction {
            case .up: (-dy, abs(dx))
            case .down: (dy, abs(dx))
            case .left: (-dx, abs(dy))
            case .right: (dx, abs(dy))
            }
            // Within 45°: at least as far along the direction as across it.
            guard along > 0, across <= along else { continue }
            let distance = (dx * dx + dy * dy).squareRoot()
            if let current = best, current.distance < distance || (current.distance == distance && current.id < star.id) {
                continue
            }
            best = (star.id, distance)
        }
        return best?.id
    }
}
