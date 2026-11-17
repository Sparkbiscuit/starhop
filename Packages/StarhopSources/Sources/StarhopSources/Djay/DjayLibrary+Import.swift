import Foundation
import StarhopCore

// A djay library as the native values the store imports (StarhopStore's `SourceImporter`), which matches
// each song to the library by Apple Music ID, ISRC, then title and artist, and only fills gaps.

extension DjaySong {
    /// The ID the song takes when it's new to the library (docs/spec/data-model.md, Song IDs): `am:` with a
    /// catalog ID, `isrc:` with an ISRC, and otherwise a `local:` ID made from djay's title ID, which is 128
    /// bits like a UUID, so importing the same library again, or on another Mac, lands on the same song.
    public var preferredSongID: String {
        if let catalogID = appleMusicCatalogID {
            return SongID.appleMusic(catalogID)
        }
        if let isrc {
            return SongID.isrc(isrc)
        }
        return SongID.local(Self.uuid(fromTitleID: titleID))
    }

    /// The song as the library keeps it: djay's BPM and key with source `djay` (tier 1) and the import date,
    /// its length with source `djay`, and djay's title ID in `refs`.
    public func song(importedAt date: Date) -> Song {
        Song(
            id: preferredSongID,
            title: title,
            artist: artist,
            durationMs: duration.flatMap { Self.milliseconds($0) },
            durationSource: .djay,
            isrc: isrc,
            appleMusicId: appleMusicCatalogID,
            refs: SongRefs(djayTitleID: titleID),
            bpm: bpm.map { ResolvedValue(value: $0, source: Self.valueSource, confidence: Self.confidence, date: date) },
            key: key.map { ResolvedValue(value: $0, source: Self.valueSource, confidence: Self.confidence, date: date) },
            origin: SongOrigin(kind: .djay, confidence: .exact),
            addedAt: date
        )
    }

    /// A tier 1 value matches what the decks show, as rekordbox's does in a web bundle.
    static let confidence = 1.0

    /// Seconds as whole milliseconds; nil for a length no song has (the reader already drops those, and
    /// this never traps on one made by hand).
    static func milliseconds(_ seconds: TimeInterval) -> Int? {
        let value = (seconds * 1000).rounded()
        guard value.isFinite, value > 0, value <= Double(Int32.max) else { return nil }
        return Int(value)
    }

    /// The title ID's 32 hex characters as a UUID, 8-4-4-4-12. Any other text (the reader never gives one)
    /// goes through SHA-256 first, so the same title always makes the same UUID.
    static func uuid(fromTitleID titleID: String) -> UUID {
        let isHex = titleID.utf8.count == 32 && titleID.utf8.allSatisfy { Character(Unicode.Scalar($0)).isHexDigit }
        let hex = Array(isHex ? titleID : String(SHA256.hexDigest(titleID).prefix(32)))
        let groups = [0..<8, 8..<12, 12..<16, 16..<20, 20..<32].map { String(hex[$0]) }
        // 32 hex digits in those groups always parse.
        return UUID(uuidString: groups.joined(separator: "-")) ?? UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    }
}

extension DjayLibrary {
    /// Every song, ready for the store's source import.
    public func songsForImport(at date: Date) -> [Song] {
        songs.map { $0.song(importedAt: date) }
    }

    /// The suggested transitions between the songs `songsForImport` gives, by their incoming IDs. Only for
    /// the ones the user confirms: history is never saved on its own (docs/spec/sources.md, History).
    public func transitions(for suggestions: [DjaySuggestedTransition], at date: Date) -> [Transition] {
        let ids = Dictionary(songs.map { ($0.titleID, $0.preferredSongID) }, uniquingKeysWith: { first, _ in first })
        return suggestions.compactMap { suggestion in
            guard let from = ids[suggestion.fromTitleID], let to = ids[suggestion.toTitleID], from != to else { return nil }
            return suggestion.transition(from: from, to: to, at: date)
        }
    }
}

extension DjaySuggestedTransition {
    /// The transition a confirmed suggestion saves: source `djayHistory`, status `tested` (the DJ mixed it
    /// in djay; whether it was played out is theirs to say, and a status never moves back).
    public func transition(from fromID: String, to toID: String, at date: Date) -> Transition {
        Transition(from: fromID, to: toID, kind: .transition, status: .tested, source: .djayHistory, createdAt: date)
    }
}
