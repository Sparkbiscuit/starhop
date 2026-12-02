import Foundation

/// What the Try Next widget shows (docs/design/widgets.md, Afternoon rulings, b): up to seven untried pairs
/// from the library, as plain words and colours, or why there are none. The app works them out and writes
/// them into the App Group with each song's art (`TryNextWriter`); the widget only reads. The app and the
/// widget extension both compile this file.
struct TryNextSnapshot: Codable, Hashable, Sendable {
    enum State: String, Codable, Sendable {
        case pairs
        /// No library yet (fewer than two songs): the widget asks for songs and opens Add Songs.
        case noLibrary
        /// Songs, but fewer than two have a key and a BPM yet (the previews are still being read): the widget
        /// says so and opens the Star Map, where the reading shows. Not "all tried", which would be false.
        case reading
        /// Two or more songs can be compared, and every pair that fits is already a transition: the widget
        /// opens Jot.
        case allTried
    }

    /// A colour as sRGB, 0 to 1.
    struct RGB: Codable, Hashable, Sendable {
        var red: Double
        var green: Double
        var blue: Double

        init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        init(hex: UInt32) {
            red = Double((hex >> 16) & 0xFF) / 255
            green = Double((hex >> 8) & 0xFF) / 255
            blue = Double(hex & 0xFF) / 255
        }
    }

    struct Song: Codable, Hashable, Sendable {
        var id: String
        var title: String
        var artist: String
        /// The Camelot code, "2B"; nil when the key isn't known.
        var key: String?
        /// The key's colour on night navy (the dark appearance's), which the badge's text, fill and stroke and
        /// the hop line are drawn from.
        var keyColor: RGB?
        /// The whole BPM, "115"; nil when the tempo isn't known.
        var bpm: String?
        /// The art's file name in the group's Try Next folder; nil when the song has none.
        var art: String?
    }

    enum Band: String, Codable, Sendable {
        case shouldWork
        case needsTrick
        case worthATry
    }

    struct Pair: Codable, Hashable, Sendable {
        var from: Song
        var into: Song
        var band: Band
        /// The band's words, with the trick: "Should work", "Needs a trick: pitch".
        var bandWord: String
        /// Mix check's reason line, what set the band first: "115 to 130 BPM (+13%), 2B to 2A".
        var reason: String
        /// The reason in display order. Older snapshots have just the full line.
        var reasonClauses: [String]?

        var link: StarhopLink { .jotPair(from: from.id, into: into.id) }
    }

    var state: State
    var pairs: [Pair]

    /// The pair for the day `date` falls in, a day running from 6am to 6am local: the pairs in turn, one a
    /// day. Nil when there are none.
    func pair(on date: Date, calendar: Calendar = .current) -> Pair? {
        guard state == .pairs, !pairs.isEmpty else { return nil }
        return pairs[Self.index(on: date, count: pairs.count, calendar: calendar)]
    }

    /// Which of `count` pairs shows on `date`'s day, counting days from a fixed one so the turn doesn't
    /// restart when the app writes again.
    static func index(on date: Date, count: Int, calendar: Calendar = .current) -> Int {
        guard count > 0 else { return 0 }
        let day = calendar.startOfDay(for: date.addingTimeInterval(-Double(rolloverHour) * 3600))
        let days = calendar.dateComponents([.day], from: Self.firstDay(calendar), to: day).day ?? 0
        return ((days % count) + count) % count
    }

    /// The hour a new pair arrives.
    static let rolloverHour = 6

    /// The next time a new pair arrives after `date`: 6am today or tomorrow.
    static func nextRollover(after date: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.date(bySettingHour: rolloverHour, minute: 0, second: 0, of: date) ?? date
        return today > date ? today : calendar.date(byAdding: .day, value: 1, to: today) ?? date.addingTimeInterval(86_400)
    }

    private static func firstDay(_ calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? .distantPast
    }

    /// The gallery's picture: Ritual into Saving Up from the demo library, never the person's own songs.
    static let placeholder: TryNextSnapshot = {
        let clauses = [
            String(format: String(localized: "mixcheck.reason.tempo"), "115", "130", "+13%"),
            String(format: String(localized: "mixcheck.reason.keys"), "2B", "2A"),
        ]
        return TryNextSnapshot(state: .pairs, pairs: [Pair(
            from: Song(id: "", title: "Ritual", artist: "Tiësto", key: "2B", keyColor: RGB(hex: 0x9DE29F), bpm: "115"),
            into: Song(id: "", title: "Saving Up", artist: "Dom Dolla", key: "2A", keyColor: RGB(hex: 0x68C36D), bpm: "130"),
            band: .shouldWork,
            bandWord: String(localized: "mixcheck.band.shouldWork"),
            reason: clauses.joined(separator: ", "),
            reasonClauses: clauses
        )])
    }()
}

/// Where the snapshot and its art live: the App Group's Try Next folder.
enum TryNextStore {
    static let group = "group.com.christoforakis.starhop"
    /// The widget's kind, for reloading its timeline.
    static let kind = "com.christoforakis.starhop.tryNext"

    static var folder: URL? {
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
            return container.appending(path: "TryNext", directoryHint: .isDirectory)
        }
        #if targetEnvironment(simulator)
        // The UI tests' builds aren't signed (Tools/uitests/run.sh), so they carry no App Group. The simulator
        // doesn't sandbox, so there the app and the widget share a folder in the simulator's own data.
        if let shared = ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"] {
            return URL(filePath: shared, directoryHint: .isDirectory).appending(path: "StarhopTryNext", directoryHint: .isDirectory)
        }
        #endif
        return nil
    }

    static var snapshotURL: URL? {
        folder?.appending(path: "snapshot.json", directoryHint: .notDirectory)
    }

    static func artURL(_ name: String) -> URL? {
        folder?.appending(path: name, directoryHint: .notDirectory)
    }

    /// What the app last wrote, or nil before it first writes (or without the App Group).
    static func read() -> TryNextSnapshot? {
        guard let url = snapshotURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(TryNextSnapshot.self, from: data)
    }
}
