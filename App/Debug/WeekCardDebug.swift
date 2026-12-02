#if DEBUG
import Foundation
import StarhopCore

/// `-StarhopWeekCard <png path, or a file name in the app's tmp folder>` renders the week card the share sheet
/// sends and quits (docs/design/week-card.md, Checking it). Use `-StarhopDemoStore YES`, and:
/// - `-StarhopWeekCardNow yyyy-MM-dd`: today, the card's last day (the end of that day here; today if left out).
/// - `-StarhopWeekCardWeek typical|first|quiet|demo`: the week, a made-up spread of the demo library's dates round
///   today, never anyone's library. `typical` (the default): 12 saved, 5 tried, 8 new songs, a set and the best
///   mix at 4 points (Tidewater into Glasshouse, whose long title in the edge demo wraps). `first`: everything new.
///   `quiet`: one idea saved and nothing else. `demo`: the demo's own dates (October and November 2026), moved
///   forward by whole days, when today is past them, so its last save falls on today: its newest transition is
///   from Nov 19, so a week to Dec 1 held nothing, and the flag quit with no card (the art director's gate).
///
/// The spread is made in memory for the count only: the sky is the demo store's, as the app draws it.
@MainActor
enum WeekCardDebug {
    static var isRequested: Bool { DebugFlags.string("StarhopWeekCard") != nil }

    static func run(library: LibraryModel) async {
        guard let output = DebugFlags.string("StarhopWeekCard") else { return }
        guard DebugFlags.isDemoStore else {
            NSLog("StarhopWeekCard: use the demo store")
            exit(1)
        }
        let now = today()
        // The set observation can arrive after the song observation that the demo import waits for.
        let setlists = (try? library.database?.setlists.all()) ?? library.setlists
        let week = Spread(rawValue: DebugFlags.string("StarhopWeekCardWeek")?.lowercased() ?? "") ?? .typical
        let made = week.apply(songs: library.songs, transitions: library.transitions, setlists: setlists, now: now)
        let summary = WeekSummary(songs: made.songs, transitions: made.transitions, setlists: made.setlists, now: now)
        guard let card = WeekCard(summary, title: { library.song($0)?.display.title }) else {
            NSLog("StarhopWeekCard: nothing saved in the week to %@", now.formatted())
            exit(1)
        }
        NSLog(
            "StarhopWeekCard: %@ week to %@: %d saved, %d tried, %d songs, %d sets, best %@",
            week.rawValue, now.formatted(), card.saved, card.tried, card.songs, card.sets,
            card.best.map { "\($0.fromTitle) into \($0.toTitle) (\($0.rating))" } ?? "none"
        )
        let start = ContinuousClock.now
        let image = await WeekCardImage.render(card, in: library, locale: .current)
        CardDebug.write(image, to: output, flag: "StarhopWeekCard", since: start)
    }

    /// The end of `-StarhopWeekCardNow`'s day here, or now.
    private static func today() -> Date {
        guard let text = DebugFlags.string("StarhopWeekCardNow") else { return .now }
        let calendar = Calendar.current
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let day = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              let next = calendar.date(byAdding: .day, value: 1, to: day)
        else {
            NSLog("StarhopWeekCardNow: %@ isn't yyyy-MM-dd", text)
            exit(1)
        }
        return next.addingTimeInterval(-60)
    }

    /// A made-up week of the demo library (Tools/storeshots/demo/make_demo.py's slugs).
    enum Spread: String {
        case typical, first, quiet, demo

        struct Library {
            var songs: [Song]
            var transitions: [StarhopCore.Transition]
            var setlists: [Setlist]
        }

        /// Tried this week: the best at 4 points, then four at 3.
        private static let tried = [
            ("tidewater", "glasshouse"), ("low-orbit", "last-tram-home"), ("paper-lanterns", "night-ferry"),
            ("undertow", "copper-sun"), ("ferris-wheel", "satellite-hearts"),
        ]
        /// Saved as ideas this week, unrated.
        private static let ideas = [
            ("tidewater", "paper-lanterns"), ("saltwater-radio", "blue-hour-drive"), ("copper-sun", "mare-alta"),
            ("blue-hour-drive", "firelight"), ("dovetail", "saltwater-radio"), ("mare-alta", "kalimba-rain"),
            ("kalimba-rain", "calor-de-abril"),
        ]
        /// Added this week: the songs the ideas reach for.
        private static let added = [
            "paper-lanterns", "saltwater-radio", "blue-hour-drive", "mare-alta", "kalimba-rain", "calor-de-abril",
            "firelight", "satellite-hearts",
        ]

        func apply(songs: [Song], transitions: [StarhopCore.Transition], setlists: [Setlist], now: Date) -> Library {
            var made = Library(songs: songs, transitions: transitions, setlists: setlists)
            let hour: TimeInterval = 3600
            // In the week: the k-th thing on the evening k days back (19:00 to 23:00), so the week reads as one.
            func inWeek(_ k: Int) -> Date { now.addingTimeInterval(-Double(k % 7) * 24 * hour - Double(1 + k % 5) * hour) }
            // Before it: two weeks and more back.
            func before(_ k: Int) -> Date { now.addingTimeInterval(-Double(14 + k) * 24 * hour) }
            func id(_ slug: String) -> String { "demo:" + slug }
            switch self {
            case .first:
                for k in made.songs.indices { made.songs[k].addedAt = inWeek(k) }
                for k in made.transitions.indices { made.transitions[k].createdAt = inWeek(k) }
                for k in made.setlists.indices { made.setlists[k].createdAt = inWeek(k) }
            case .typical, .quiet:
                let tried = self == .typical ? Self.tried : []
                let ideas = self == .typical ? Self.ideas : Array(Self.ideas.prefix(1))
                let added = Set((self == .typical ? Self.added : []).map(id))
                for k in made.songs.indices {
                    made.songs[k].addedAt = added.contains(made.songs[k].id) ? inWeek(k) : before(k)
                }
                for k in made.transitions.indices {
                    let pair = (made.transitions[k].from, made.transitions[k].to)
                    if let n = tried.firstIndex(where: { id($0.0) == pair.0 && id($0.1) == pair.1 }) {
                        made.transitions[k].createdAt = inWeek(k)
                        made.transitions[k].status = n == 0 ? .played : .tested
                        made.transitions[k].rating = n == 0 ? 4 : 3
                    } else if ideas.contains(where: { id($0.0) == pair.0 && id($0.1) == pair.1 }) {
                        made.transitions[k].createdAt = inWeek(k)
                        made.transitions[k].status = .idea
                        made.transitions[k].rating = .unrated
                    } else {
                        made.transitions[k].createdAt = before(k)
                    }
                }
                // One set made this week in a typical one: the demo's Friday at Kiln.
                let set = self == .typical ? made.setlists.firstIndex { $0.kind == .set } : nil
                for k in made.setlists.indices {
                    made.setlists[k].createdAt = k == set ? inWeek(2) : before(k)
                }
            case .demo:
                // The demo's own spacing, its last save on today's day when today is past it.
                guard let last = made.transitions.map(\.createdAt).max() else { break }
                let calendar = Calendar.current
                let days = calendar.dateComponents(
                    [.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: now)
                ).day ?? 0
                guard days > 0 else { break }
                func moved(_ date: Date) -> Date { calendar.date(byAdding: .day, value: days, to: date) ?? date }
                for k in made.songs.indices { made.songs[k].addedAt = moved(made.songs[k].addedAt) }
                for k in made.transitions.indices { made.transitions[k].createdAt = moved(made.transitions[k].createdAt) }
                for k in made.setlists.indices { made.setlists[k].createdAt = moved(made.setlists[k].createdAt) }
            }
            return made
        }
    }
}
#endif
