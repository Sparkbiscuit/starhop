import Foundation
@testable import StarhopCore

/// A small made-up library for the export suites: three songs and two transitions in one set, with the
/// gaps real libraries have (a song with nothing but a title; one with no link, album or energy).
enum ExportFixture {
    static func utc(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    static let added = utc(2026, 11, 15, 20)

    static func resolved<Value: Codable & Sendable & Hashable>(_ value: Value, _ source: ValueSource = .web) -> ResolvedValue<Value> {
        ResolvedValue(value: value, source: source, confidence: 1, date: added)
    }

    static let aMinor = MusicalKey(tonic: 9, mode: .minor)
    static let dMajor = MusicalKey(tonic: 2, mode: .major)

    /// 3:21, 124.2 BPM, A minor (8A), energy 7, with an Apple Music link, ISRC, album and genre.
    static let nightDrive = Song(
        id: "am:101", title: "Night Drive", artist: "Glass Harbor", album: "Coastline",
        durationMs: 201_000, durationSource: .appleMusic, isrc: "USX9P2400101", appleMusicId: "101",
        url: "https://music.apple.com/us/song/101", genres: ["Dance"], releaseDate: utc(2024, 6, 1, 12),
        bpm: resolved(124.2), key: resolved(aMinor), energy: resolved(7), addedAt: added
    )

    /// 3:03.5 (3:04 on the clock), the DJ's own 126 BPM over a resolved 125.5, the DJ's own D major (10B).
    /// No album, link or energy.
    static let lowTide = Song(
        id: "am:202", title: "Low Tide", artist: "Glass Harbor", durationMs: 183_500,
        bpm: resolved(125.5), keyOverride: dMajor, addedAt: added
    ).withBPMOverride(126)

    /// Just a title: no artist, length, BPM, key or link.
    static let warehouse = Song(id: "local:abc", title: "Warehouse Edit", artist: "", addedAt: added)

    static let songs = [nightDrive, lowTide, warehouse]

    static let blend = Transition(
        from: "am:101", to: "am:202", rating: 3, technique: .blend, notes: "In G♭", createdAt: added
    )
    static let echo = Transition(
        from: "am:202", to: "local:abc", technique: .echo, createdAt: added
    )
    static let transitions = [blend, echo]

    static func setlist(
        _ name: String = "Friday", kind: Setlist.Kind = .set, date: Date? = utc(2026, 11, 20), songs: [Song] = ExportFixture.songs
    ) -> Setlist {
        Setlist(
            id: "set:fri", kind: kind, name: name, date: date,
            items: songs.enumerated().map { SetItem(itemID: "i\($0.offset)", songID: $0.element.id) },
            createdAt: added
        )
    }

    /// Friday, with the three songs and two transitions.
    static func friday(name: String = "Friday", kind: Setlist.Kind = .set, date: Date? = utc(2026, 11, 20)) -> ExportedSet {
        ExportedSet(setlist: setlist(name, kind: kind, date: date), songs: songs, transitions: transitions, untitledName: "Untitled")
    }

    /// A set of `songs` with no transitions between them.
    static func plain(_ songs: [Song], name: String = "Set", date: Date? = nil) -> ExportedSet {
        ExportedSet(setlist: setlist(name, date: date, songs: songs), songs: songs, transitions: [], untitledName: "Untitled")
    }
}

extension Song {
    func withBPMOverride(_ bpm: Double) -> Song {
        var song = self
        song.bpmOverride = bpm
        return song
    }
}
