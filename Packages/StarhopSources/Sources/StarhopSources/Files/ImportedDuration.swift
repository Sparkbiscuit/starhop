import Foundation

/// A song's length as whole milliseconds, from whatever a file wrote (a CSV cell, a tag, a collection's
/// seconds). The files are other people's: `inf`, `1e400` and a 20-digit number all parse as a `Double`, and
/// `Int(_:)` traps on any of them. A length is none unless it's finite, above zero and within `Int32.max`
/// milliseconds (about 24 days), the cap `DjaySong` and rekordbox lengths already keep.
enum ImportedDuration {
    /// The longest length kept, in milliseconds.
    static let longest = Double(Int32.max)

    /// `milliseconds`, rounded to a whole number; nil for none.
    static func fromMilliseconds(_ milliseconds: Double) -> Int? {
        let value = milliseconds.rounded()
        guard value.isFinite, value > 0, value <= longest else { return nil }
        return Int(value)
    }

    /// `seconds` as whole milliseconds; nil for none.
    static func fromSeconds(_ seconds: Double) -> Int? {
        fromMilliseconds(seconds * 1000)
    }
}
