/// Plain Double geometry for the map (docs/design/m0-screens.md, Map). StarhopCore has no CoreGraphics or
/// SwiftUI, so the layout works in these and the app turns them into `CGPoint` and `CGRect`.
public struct MapPoint: Sendable, Hashable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = MapPoint(x: 0, y: 0)

    public func scaled(_ factor: Double) -> MapPoint {
        MapPoint(x: x * factor, y: y * factor)
    }
}

public struct MapSize: Sendable, Hashable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public static let zero = MapSize(width: 0, height: 0)

    public func scaled(_ factor: Double) -> MapSize {
        MapSize(width: width * factor, height: height * factor)
    }
}

public struct MapRect: Sendable, Hashable {
    public var origin: MapPoint
    public var size: MapSize

    public init(origin: MapPoint, size: MapSize) {
        self.origin = origin
        self.size = size
    }

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.init(origin: MapPoint(x: x, y: y), size: MapSize(width: width, height: height))
    }

    /// A rect of `size` centred on `center`.
    public init(center: MapPoint, size: MapSize) {
        self.init(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }

    public var minX: Double { origin.x }
    public var minY: Double { origin.y }
    public var maxX: Double { origin.x + size.width }
    public var maxY: Double { origin.y + size.height }
    public var midX: Double { origin.x + size.width / 2 }
    public var midY: Double { origin.y + size.height / 2 }
    public var width: Double { size.width }
    public var height: Double { size.height }
    public var center: MapPoint { MapPoint(x: midX, y: midY) }

    /// The smallest rect holding both.
    public func union(_ other: MapRect) -> MapRect {
        let x0 = min(minX, other.minX), y0 = min(minY, other.minY)
        let x1 = max(maxX, other.maxX), y1 = max(maxY, other.maxY)
        return MapRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// True when the two share any area. Touching edges don't count.
    public func overlaps(_ other: MapRect) -> Bool {
        minX < other.maxX && other.minX < maxX && minY < other.maxY && other.minY < maxY
    }

    public func scaled(_ factor: Double) -> MapRect {
        MapRect(origin: origin.scaled(factor), size: size.scaled(factor))
    }
}
