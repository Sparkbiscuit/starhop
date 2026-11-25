import Foundation
import Testing
@testable import StarhopCore

/// The notes matcher over a 2,000-song library (`LargeLibrary`) finds what it found when it compared every
/// song's every word with the line's: the same sure match and the same near ones, in the same order. It now
/// compares each different word once (`NoteMatching.entriesByToken`).
@Suite("Notes matching over a big library: the same matches as word by word")
struct NoteMatchingScaleTests {
    static let songs = LargeLibrary.songs(2_000)
    static let matcher = NoteMatching(librarySongs: songs)

    /// Lines as they'd be typed: whole titles and artists, parts of them, misspellings, notes grammar, words
    /// no song has, and words that are only stop words.
    static var lines: [String] {
        let picked = stride(from: 3, to: songs.count, by: 331).map { songs[$0] }
        var lines: [String] = []
        for song in picked {
            let display = DisplayTitle.split(song)
            lines.append(display.title)
            lines.append("\(display.title) \(song.artist)")
            lines.append("\(display.title) - \(song.artist)")
            let first = display.title.split(separator: " ").first.map(String.init) ?? display.title
            lines.append(first)
            lines.append(String(first.dropLast()))
            lines.append(first.count > 5 ? String(first.prefix(2)) + "x" + String(first.dropFirst(3)) : first + "s")
        }
        return lines + ["lantern zoe", "harbor keeping on", "the a feat", "zzqx", "Łódź", "Kölsch", "2014", "night"]
    }

    @Test("Every line's library match is the one the word-by-word scan gave, and most lines find songs")
    func sameMatches() {
        var found = 0
        for line in Self.lines {
            guard let reference = NotesParser.parse(line).refs.first else { continue }
            let match = Self.matcher.libraryMatch(for: reference)
            let expected = Self.referenceMatch(reference)
            #expect(match.song?.id == expected.song?.id, "\(line)")
            #expect(match.candidates.map(\.id) == expected.candidates.map(\.id), "\(line)")
            if match.song != nil || !match.candidates.isEmpty { found += 1 }
        }
        // The scan finds songs at all: most lines made from a song's names match something.
        #expect(found > Self.lines.count / 2)
    }

    @Test("Library membership sorts positions, not songs: the same members as sorting the songs by ID")
    func membershipOrder() {
        // Ties on purpose: songs sharing an Apple Music ID, a name, and even an ID, in title order as the app
        // gives them.
        var songs = Array(Self.songs.prefix(1_500))
        for n in stride(from: 0, to: 300, by: 3) {
            var twin = songs[n]
            twin.id = "local:twin\(n)"
            songs.append(twin)
            var same = songs[n + 1]
            same.title += " "
            songs.append(same)
        }
        songs.sort { ($0.title, $0.artist) < ($1.title, $1.artist) }
        let membership = LibraryMembership(songs: songs)
        // Given songs already in ID order, both ways walk them in that order.
        let byID = LibraryMembership(songs: songs.sorted { $0.id < $1.id })
        for song in songs {
            for candidate in [
                CatalogCandidate(appleMusicId: song.appleMusicId ?? "", title: song.title, artist: song.artist),
                CatalogCandidate(appleMusicId: "", title: song.title, artist: song.artist),
                CatalogCandidate(appleMusicId: "", title: song.title.uppercased(), artist: song.artist),
            ] {
                #expect(membership.song(for: candidate)?.id == byID.song(for: candidate)?.id)
                #expect(membership.song(for: candidate)?.title == byID.song(for: candidate)?.title)
            }
        }
    }

    /// The live songs as the matcher saw them: each with its catalog candidate and its words.
    static let referenceEntries = songs.filter { !$0.isDeleted }.map { song in
        (
            song: song,
            candidate: CatalogCandidate(appleMusicId: song.appleMusicId ?? "", title: song.title, artist: song.artist, durationMs: song.durationMs),
            tokens: MatchText.tokens(song.title) + MatchText.tokens(song.artist)
        )
    }

    /// `NoteMatching.libraryMatch` as it was: every live song, every one of its words against every word of
    /// the line.
    static func referenceMatch(_ reference: ParsedNotes.Reference) -> NoteMatching.LibraryMatch {
        let words = MatchText.tokens(reference.query).filter { !CatalogMatcher.stopWords.contains($0) }
        guard !words.isEmpty else { return NoteMatching.LibraryMatch() }
        let hints = CatalogMatcher.Hints(reference)
        let ranked = referenceEntries
            .filter { entry in words.contains { word in entry.tokens.contains { MatchText.tokenMatch(word, $0) } } }
            .map { entry in (entry: entry, score: CatalogMatcher.score(reference.query, entry.candidate, rank: 0, hints: hints)) }
            .sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                return (a.entry.song.title, a.entry.song.id) < (b.entry.song.title, b.entry.song.id)
            }
        let scored = ranked.map { CatalogMatcher.Scored(candidate: $0.entry.candidate, score: $0.score) }
        let near = ranked.filter { $0.score >= CatalogMatcher.noMatchBelow }.map(\.entry.song)
        let limit = NoteMatching.libraryCandidateLimit
        if CatalogMatcher.confidence(of: scored) == .exact, let top = ranked.first {
            return NoteMatching.LibraryMatch(song: top.entry.song, candidates: Array(near.dropFirst().prefix(limit)))
        }
        return NoteMatching.LibraryMatch(candidates: Array(near.prefix(limit)))
    }
}
