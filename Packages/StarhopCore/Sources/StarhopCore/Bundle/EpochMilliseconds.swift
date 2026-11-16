import Foundation

/// Dates as whole milliseconds since 1970: the web bundle's format, the native backup's and the database's.
///
/// Both directions go through these two functions so a date read from a web bundle, stored, exported and
/// read back is the same `Date` to the bit. Sub-millisecond precision is dropped on the way out.
public enum EpochMilliseconds {
    public static func date(_ milliseconds: Double) -> Date {
        Date(timeIntervalSince1970: milliseconds / 1000)
    }

    public static func date(_ milliseconds: Int64) -> Date {
        date(Double(milliseconds))
    }

    /// Rounded to the nearest millisecond. A non-finite date reads as 0, and anything past the year
    /// 200,000 or so is clamped, so the conversion never traps.
    public static func milliseconds(_ date: Date) -> Int64 {
        let value = (date.timeIntervalSince1970 * 1000).rounded()
        guard value.isFinite else { return 0 }
        let limit = 1e16
        return Int64(min(max(value, -limit), limit))
    }

    /// The date as storage keeps it: rounded to the millisecond.
    public static func normalized(_ date: Date) -> Date {
        self.date(milliseconds(date))
    }
}

/// Reads the date strings the web keeps as text: Apple's `releaseDate` ("2014-11-24T08:00:00Z" from the
/// iTunes API; "2014-11-24", or just "2014" when that's all Apple knows, from MusicKit) and a set's
/// optional `date`. A date without a time is midnight GMT on its first day, so show it in GMT.
enum WebDateText {
    private static let styles: [Date.ISO8601FormatStyle] = [
        .iso8601,
        Date.ISO8601FormatStyle(includingFractionalSeconds: true),
        Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day().dateSeparator(.dash),
    ]

    /// Nil for empty or unreadable text; the date is dropped rather than failing the import.
    static func date(_ text: String?) -> Date? {
        guard let text = text?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        for style in styles {
            if let date = try? style.parse(text) {
                return date
            }
        }
        return firstDay(of: text)
    }

    /// A four-digit year ("1997") or a year and month ("2014-11"): midnight GMT on its first day. Checked by
    /// shape, because a bare year format style also reads "97" as the year 97.
    private static func firstDay(of text: String) -> Date? {
        guard let match = text.wholeMatch(of: /([0-9]{4})(?:-([0-9]{2}))?/),
              let year = Int(match.1), let month = Int(match.2 ?? "01"), (1...12).contains(month)
        else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.date(from: DateComponents(year: year, month: month, day: 1))
    }
}
