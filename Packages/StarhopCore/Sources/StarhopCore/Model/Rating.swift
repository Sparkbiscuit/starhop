/// Flames, 0 to 5, as in the web app. Used for transitions, and kept on songs from web imports.
///
/// The value is always clamped into range, from code and from decoded data alike. It encodes as a bare
/// number, so `"rating": 4` reads the same as the web's. Comparable, because a sync merge keeps the higher.
public struct Rating: Codable, Sendable, Hashable, Comparable, ExpressibleByIntegerLiteral {
    public static let range = 0...5
    public static let unrated: Rating = 0

    public let value: Int

    public init(_ value: Int) {
        self.value = min(max(value, Self.range.lowerBound), Self.range.upperBound)
    }

    public init(integerLiteral value: Int) {
        self.init(value)
    }

    /// Reads whole numbers, and rounds a fractional one rather than failing the whole record.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let whole = try? container.decode(Int.self) {
            self.init(whole)
        } else {
            let number = try container.decode(Double.self)
            // Clamp before converting: Int(_:) traps on a value outside Int's range.
            let lower = Double(Self.range.lowerBound), upper = Double(Self.range.upperBound)
            self.init(number.isFinite ? Int(min(max(number.rounded(), lower), upper)) : 0)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }

    public static func < (lhs: Rating, rhs: Rating) -> Bool {
        lhs.value < rhs.value
    }
}
