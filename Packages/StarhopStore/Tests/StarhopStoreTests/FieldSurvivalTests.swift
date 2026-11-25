import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

private func date(_ seconds: Double) -> Date {
    StoreFixture.date(seconds)
}

/// Reflection over model values: which leaves hold nothing, and which fields differ. A new field on `Song` or
/// `Transition` shows up here by itself, so a fixture that doesn't fill it, or a path that drops it, fails.
enum Fields {
    /// The path to every leaf of `value` that holds nothing: nil, an empty string or collection, false, or
    /// zero. A field left empty can't show whether it survives.
    static func emptyLeaves(of value: Any, at path: String = "") -> [String] {
        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
        case .optional:
            guard let wrapped = mirror.children.first?.value else { return [path] }
            return emptyLeaves(of: wrapped, at: path)
        case .collection, .set, .dictionary:
            guard !mirror.children.isEmpty else { return [path] }
            return mirror.children.enumerated().flatMap { emptyLeaves(of: $0.element.value, at: "\(path)[\($0.offset)]") }
        case .struct, .class:
            if value is Date { return [] }
            return mirror.children.flatMap { child in
                emptyLeaves(of: child.value, at: path.isEmpty ? (child.label ?? "?") : "\(path).\(child.label ?? "?")")
            }
        default:
            switch value {
            case let text as String: return text.isEmpty ? [path] : []
            case let flag as Bool: return flag ? [] : [path]
            case let number as Int: return number == 0 ? [path] : []
            case let number as Double: return number == 0 ? [path] : []
            default: return []
            }
        }
    }

    /// The top-level fields where `a` and `b` differ, with both values.
    static func differences<T>(_ a: T, _ b: T) -> [String] {
        let left = Mirror(reflecting: a).children, right = Mirror(reflecting: b).children
        return zip(left, right).compactMap { l, r in
            let x = String(reflecting: l.value), y = String(reflecting: r.value)
            return x == y ? nil : "\(l.label ?? "?"): \(x) became \(y)"
        }
    }
}

/// Every field set, nested ones too, each to something other than its default.
enum FullValues {
    static let aMinor = MusicalKey(tonic: 9, mode: .minor)
    static let fSharp = MusicalKey(tonic: 6, mode: .major)

    static func song(_ n: Int, deleted: Bool) -> Song {
        Song(
            id: "am:\(n)", title: "Song \(n)", artist: "Artist \(n)", album: "Album", durationMs: 201_000, durationSource: .djay,
            isrc: "USX9P24001\(n)", appleMusicId: "\(n)", artworkURL: "https://example.com/\(n)/{w}x{h}bb.jpg",
            previewURL: "https://example.com/\(n).m4a", url: "https://music.apple.com/us/song/\(n)", genres: ["House", "Dance"],
            releaseDate: date(-86_400), explicit: true,
            refs: SongRefs(
                spotifyURI: "spotify:track:\(n)", soundcloudURL: "https://soundcloud.com/x/\(n)", rekordboxTrackID: "rb-\(n)",
                djayTitleID: "djay-\(n)", fileFingerprint: "fp-\(n)"
            ),
            bpm: ResolvedValue(value: 124.5, source: .djay, confidence: 0.9, candidates: [124.5, 62.25], date: date(1), analyzerVersion: 3),
            key: ResolvedValue(value: aMinor, source: .previewEstimate, confidence: 0.6, candidates: [aMinor, fSharp], date: date(2), analyzerVersion: 2),
            energy: ResolvedValue(value: 7, source: .fullTrackAnalysis, confidence: 0.4, candidates: [7, 8], date: date(3), analyzerVersion: 4),
            bpmOverride: 126, keyOverride: fSharp, energyOverride: 8, rating: Rating(4), notes: "Peak time", tags: ["closer", "vocal"],
            cues: SongCues(mixIn: 16.5, mixOut: 210.25),
            origin: SongOrigin(
                kind: .search, label: "Friday", raw: "song \(n) - artist", confidence: .check,
                alternatives: [CatalogCandidate(
                    appleMusicId: "9\(n)", title: "Song \(n) (Edit)", artist: "Artist \(n)", album: "Single", artworkURL: "https://example.com/a.jpg",
                    durationMs: 180_000, previewURL: "https://example.com/a.m4a", url: "https://music.apple.com/us/song/9", isrc: "USX9P2409999",
                    genres: ["Pop"], releaseDate: date(-100), explicit: true
                )]
            ),
            addedAt: date(4), updatedAt: date(5), deletedAt: deleted ? date(6) : nil
        )
    }

    static func transition(deleted: Bool) -> Transition {
        Transition(
            from: "am:1", to: "am:2", kind: .transition, rating: Rating(4), technique: .echo, bars: 16, outAt: 170.5, inAt: 4.25,
            notes: "Loop the intro", fromKey: aMinor, toKey: fSharp, status: .played, source: .notes, starred: true,
            createdAt: date(7), updatedAt: date(8), deletedAt: deleted ? date(9) : nil
        )
    }
}

@Suite("Every song and transition field survives the record, the backup and the importer")
struct FieldSurvivalTests {
    @Test("The fixtures fill every field, nested ones too")
    func fixturesAreFull() {
        #expect(Fields.emptyLeaves(of: FullValues.song(1, deleted: true)).isEmpty)
        #expect(Fields.emptyLeaves(of: FullValues.transition(deleted: true)).isEmpty)
    }

    @Test("Through its database row, tombstone included")
    func record() throws {
        let database = try StarhopDatabase.inMemory()
        let song = FullValues.song(1, deleted: true), transition = FullValues.transition(deleted: true)
        try database.writer.write { db in
            try SongRecord(song).insert(db)
            try TransitionRecord(transition).insert(db)
        }
        let (storedSong, storedTransition) = try database.reader.read { db in
            (try SongRecord.fetchOne(db, key: song.id)?.song, try TransitionRecord.fetchOne(db, key: transition.id)?.transition)
        }
        let readSong = try #require(storedSong), readTransition = try #require(storedTransition)
        #expect(readSong == song, "\(Fields.differences(song, readSong))")
        #expect(readTransition == transition, "\(Fields.differences(transition, readTransition))")
    }

    @Test("Through a backup file's bytes, tombstone included")
    func backupFile() throws {
        let songs = [FullValues.song(1, deleted: true), FullValues.song(2, deleted: false)]
        let transition = FullValues.transition(deleted: true)
        let data = try StarhopBackup(exportedAt: date(10), songs: songs, transitions: [transition]).encoded()
        guard case let .native(backup) = try BackupFile.read(data) else {
            Issue.record("not read as a native backup")
            return
        }
        #expect(backup.songs == songs, "\(zip(songs, backup.songs).map { Fields.differences($0, $1) })")
        #expect(backup.transitions == [transition], "\(backup.transitions.map { Fields.differences(transition, $0) })")
    }

    @Test("Exported from one library and imported into an empty one, played keys included")
    func exportAndImport() throws {
        let songs = [FullValues.song(1, deleted: false), FullValues.song(2, deleted: false)]
        let transition = FullValues.transition(deleted: false)
        let source = try StarhopDatabase.inMemory()
        try source.writer.write { db in
            for song in songs { try SongRecord(song).insert(db) }
            try TransitionRecord(transition).insert(db)
        }
        let backup = try source.exporter.backup(exportedAt: date(10))
        #expect(backup.songs == songs, "\(zip(songs, backup.songs).map { Fields.differences($0, $1) })")
        #expect(backup.transitions == [transition])

        let restored = try StarhopDatabase.inMemory()
        let summary = try restored.importer.importData(try backup.encoded(), fileName: "Library.starhop.json", at: date(20))
        #expect(summary.songs.added == 2 && summary.transitions.added == 1)
        let stored = try restored.reader.read { db in try SongRecord.fetchAll(db).map(\.song).sorted { $0.id < $1.id } }
        #expect(stored == songs, "\(zip(songs, stored).map { Fields.differences($0, $1) })")
        let storedTransition = try #require(try restored.transitions.transition(id: transition.id))
        #expect(storedTransition == transition, "\(Fields.differences(transition, storedTransition))")
        #expect(storedTransition.fromKey == FullValues.aMinor && storedTransition.toKey == FullValues.fSharp)
    }

    @Test("Played keys fill a transition's gaps on a re-import and never replace the user's")
    func playedKeysOnReimport() throws {
        let database = try StarhopDatabase.inMemory()
        let songs = [FullValues.song(1, deleted: false), FullValues.song(2, deleted: false)]
        var bare = FullValues.transition(deleted: false)
        bare.fromKey = nil
        bare.toKey = MusicalKey(tonic: 1, mode: .minor)
        try database.writer.write { db in
            for song in songs { try SongRecord(song).insert(db) }
            try TransitionRecord(bare).insert(db)
        }
        let file = try StarhopBackup(exportedAt: date(10), songs: songs, transitions: [FullValues.transition(deleted: false)]).encoded()
        try database.importer.importData(file, at: date(20))
        let stored = try #require(try database.transitions.transition(id: bare.id))
        #expect(stored.fromKey == FullValues.aMinor, "a gap is filled")
        #expect(stored.toKey == MusicalKey(tonic: 1, mode: .minor), "what the library had stays")
    }
}

/// The editor's field steps (`EditStep.transitionFields`, `.songFields`) put back only the fields listed in
/// `TransitionField.all` and `SongField.all`. Every model field has to be named here, as an edit or not, so a
/// new field's undo is a decision rather than an accident.
@Suite("Every field is an edit the undo puts back, or named as not one")
struct EditableFieldTests {
    /// Applies `fields` from `a` to `b` onto `a`. Each field in `edits` must come out as `b`'s and each in
    /// `fixed` stay `a`'s, the two values differing in each so it shows; `same` names fields the two share by
    /// design (a transition's identity). Together they must name every field.
    func check<T>(_ fields: [Field<T>], _ a: T, _ b: T, edits: Set<String>, fixed: Set<String>, same: Set<String> = []) {
        let applied = Field.applying(fields, from: a, to: b, onto: a)
        let labels = Mirror(reflecting: a).children.compactMap(\.label)
        #expect(Set(labels) == edits.union(fixed).union(same), "unnamed: \(Set(labels).subtracting(edits.union(fixed).union(same)).sorted())")
        func text(_ value: T, _ label: String) -> String {
            String(reflecting: Mirror(reflecting: value).descendant(label) as Any)
        }
        for label in labels {
            if !same.contains(label) {
                #expect(text(a, label) != text(b, label), "\(label): the fixtures must differ here to show anything")
            }
            let expected = edits.contains(label) ? b : a
            #expect(text(applied, label) == text(expected, label), "\(label)")
        }
    }

    @Test("Transition fields: rating, technique, bars, cue points, notes, played keys, status and star are edits")
    func transitionFields() {
        let a = FullValues.transition(deleted: true)
        let b = Transition(
            from: "am:1", to: "am:2", kind: .transition, rating: Rating(2), technique: .cut, bars: 8, outAt: 100, inAt: 2,
            notes: "Other", fromKey: MusicalKey(tonic: 1, mode: .major), toKey: MusicalKey(tonic: 3, mode: .minor), status: .tested,
            source: .manual, starred: false, createdAt: date(70), updatedAt: date(80), deletedAt: nil
        )
        check(
            TransitionField.all, a, b,
            edits: ["rating", "technique", "bars", "outAt", "inAt", "notes", "fromKey", "toKey", "status", "starred"],
            fixed: ["source", "createdAt", "updatedAt", "deletedAt"],
            same: ["id", "from", "to", "kind"]
        )
    }

    @Test("Song fields: only the corrections are edits")
    func songFields() {
        let a = FullValues.song(1, deleted: true)
        var b = FullValues.song(3, deleted: false)
        b.bpm = ResolvedValue(value: 100, source: .rekordbox, confidence: 1, date: date(30))
        b.key = ResolvedValue(value: MusicalKey(tonic: 4, mode: .major), source: .djay, confidence: 1, date: date(30))
        b.energy = ResolvedValue(value: 3, source: .previewEstimate, confidence: 0, date: date(30))
        b.bpmOverride = 90
        b.keyOverride = MusicalKey(tonic: 5, mode: .minor)
        b.energyOverride = 2
        b.rating = Rating(1)
        b.notes = "Other"
        b.tags = ["opener"]
        b.cues = SongCues(mixIn: 1, mixOut: 2)
        b.origin = SongOrigin(kind: .notes)
        b.album = "Other album"
        b.durationMs = 1_000
        b.durationSource = .appleMusic
        b.explicit = false
        b.genres = ["Pop"]
        b.releaseDate = date(-5)
        b.addedAt = date(40)
        b.updatedAt = date(41)
        check(
            SongField.all, a, b,
            edits: ["bpmOverride", "keyOverride", "energyOverride"],
            fixed: [
                "id", "title", "artist", "album", "durationMs", "durationSource", "isrc", "appleMusicId", "artworkURL", "previewURL",
                "url", "genres", "releaseDate", "explicit", "refs", "bpm", "key", "energy", "rating", "notes", "tags", "cues",
                "origin", "addedAt", "updatedAt", "deletedAt",
            ]
        )
    }
}
