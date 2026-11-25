import Foundation

/// The day word on a Recent Nights card (docs/design/booth.md): when the night started, told the way a DJ
/// would say it. A night that started in the evening or the small hours is "Tonight", or "Last night" once it's
/// the day after; one that started in the daytime is "Today", or "Yesterday". Anything older is a date. By
/// day every card said "Tonight" (the Nick pass, 2026-11-25).
public enum BoothNightDay: Sendable, Equatable {
    case tonight
    case today
    case lastNight
    case yesterday
    /// Two days back or more: the card shows the date.
    case earlier

    /// A night starts at 5 PM, and is still one until 5 AM.
    public static let eveningStartsAt = 17
    public static let smallHoursEndAt = 5

    /// How `start` reads at `now`: the calendar day it started on, and whether it started in the night.
    public init(start: Date, now: Date, calendar: Calendar = .current) {
        let hour = calendar.component(.hour, from: start)
        let isNight = hour >= Self.eveningStartsAt || hour < Self.smallHoursEndAt
        if calendar.isDate(start, inSameDayAs: now) {
            self = isNight ? .tonight : .today
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(start, inSameDayAs: yesterday) {
            self = isNight ? .lastNight : .yesterday
        } else {
            self = .earlier
        }
    }
}
