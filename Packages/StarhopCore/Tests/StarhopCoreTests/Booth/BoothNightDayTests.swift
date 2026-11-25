import Foundation
import Testing
@testable import StarhopCore

@Suite("A Recent Nights card's day word")
struct BoothNightDayTests {
    /// A calendar of its own, so the answers don't depend on the Mac's time zone.
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    func date(day: Int, hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    func word(started start: Date, at now: Date) -> BoothNightDay {
        BoothNightDay(start: start, now: now, calendar: calendar)
    }

    @Test("Today's evening and small hours are Tonight, its daytime is Today")
    func today() {
        let now = date(day: 25, hour: 10, minute: 40)
        #expect(word(started: date(day: 25, hour: 10, minute: 40), at: now) == .today, "10:40 AM is daytime")
        #expect(word(started: date(day: 25, hour: 5), at: now) == .today, "5:00 AM is the first daytime minute")
        #expect(word(started: date(day: 25, hour: 4, minute: 58), at: now) == .tonight, "4:58 AM is still the night before's")
        #expect(word(started: date(day: 25, hour: 0, minute: 30), at: now) == .tonight)
        #expect(word(started: date(day: 25, hour: 16, minute: 59), at: date(day: 25, hour: 23)) == .today, "just before 5 PM")
        #expect(word(started: date(day: 25, hour: 17), at: date(day: 25, hour: 23)) == .tonight, "5 PM")
        #expect(word(started: date(day: 25, hour: 22, minute: 15), at: date(day: 25, hour: 23, minute: 50)) == .tonight)
    }

    @Test("Yesterday's evening and small hours are Last night, its daytime is Yesterday")
    func yesterday() {
        let now = date(day: 25, hour: 10)
        #expect(word(started: date(day: 24, hour: 23, minute: 5), at: now) == .lastNight, "11:05 PM, read the next morning")
        #expect(word(started: date(day: 24, hour: 2), at: now) == .lastNight, "a night that began at 2 AM")
        #expect(word(started: date(day: 24, hour: 17), at: now) == .lastNight)
        #expect(word(started: date(day: 24, hour: 14), at: now) == .yesterday)
        #expect(word(started: date(day: 24, hour: 5), at: now) == .yesterday)
    }

    @Test("Two days back or more is a date")
    func earlier() {
        let now = date(day: 25, hour: 10)
        #expect(word(started: date(day: 23, hour: 22), at: now) == .earlier)
        #expect(word(started: date(day: 18, hour: 11), at: now) == .earlier)
    }
}
